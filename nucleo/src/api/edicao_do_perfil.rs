use reqwest::Method;
use serde::Deserialize;
use serde_json::{json, Map, Value};

use crate::acesso::{autenticada, ler_dados, pedido, sessao};
use crate::api::anexos::endereco_da_imagem;
use crate::api::banner_do_perfil::{banner_da_api, BannerDoPerfil};
use crate::api::foto_de_perfil::{trocar_a_foto, ErroDaFoto, TrocaDeFoto};
use crate::api::perfil::{cor_em_hex, obter_perfil};
use crate::api::sessao::{nome_para_exibir, ErroDeAcesso};

pub const LIMITE_DO_NOME: usize = 64;
pub const LIMITE_DOS_PRONOMES: usize = 32;
pub const LIMITE_DO_SOBRE_MIM: usize = 300;
const LIMITE_DO_RECADO: usize = 100;
const LIMITE_DO_EMOJI: usize = 8;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PerfilEditavel {
    pub nome: String,
    pub pronomes: String,
    pub sobre_mim: String,
    pub recado: Option<String>,
    pub emoji_do_recado: Option<String>,
    pub cor: Option<String>,
    pub avatar: Option<String>,
    pub banner: Option<BannerDoPerfil>,
}

fn aparar_opcional(texto: Option<String>) -> Option<String> {
    texto
        .map(|valor| valor.trim().to_owned())
        .filter(|valor| !valor.is_empty())
}

fn aparar_cor(texto: Option<String>) -> Option<String> {
    aparar_opcional(texto).map(|valor| cor_em_hex(&valor).unwrap_or(valor))
}

impl PerfilEditavel {
    fn aparado(self) -> Self {
        Self {
            nome: self.nome.trim().to_owned(),
            pronomes: self.pronomes.trim().to_owned(),
            sobre_mim: self.sobre_mim.trim().to_owned(),
            recado: aparar_opcional(self.recado),
            emoji_do_recado: aparar_opcional(self.emoji_do_recado),
            cor: aparar_cor(self.cor),
            avatar: self.avatar,
            banner: self.banner,
        }
    }
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct UsuarioSalvo {
    username: String,
    display_name: Option<String>,
    pronouns: Option<String>,
    bio: Option<String>,
    status_emoji: Option<String>,
    banner_color: Option<String>,
    avatar_url: Option<String>,
    banner_url: Option<String>,
    banner_position_y: Option<i64>,
    banner_scale: Option<i64>,
}

#[derive(Deserialize)]
struct RespostaDoSalvamento {
    user: UsuarioSalvo,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct RecadoSalvo {
    custom_status: Option<String>,
}

impl UsuarioSalvo {
    fn com_recado(self, recado: Option<String>) -> PerfilEditavel {
        PerfilEditavel {
            nome: nome_para_exibir(self.display_name, &self.username),
            pronomes: self.pronouns.unwrap_or_default(),
            sobre_mim: self.bio.unwrap_or_default(),
            recado,
            emoji_do_recado: aparar_opcional(self.status_emoji),
            cor: self.banner_color.as_deref().and_then(cor_em_hex),
            avatar: endereco_da_imagem(self.avatar_url),
            banner: banner_da_api(self.banner_url, self.banner_position_y, self.banner_scale),
        }
    }
}

fn cabe(texto: &str, limite: usize) -> bool {
    texto.encode_utf16().count() <= limite
}

fn texto_ou_nulo(texto: &str, limite: usize) -> Result<Value, ErroDeAcesso> {
    if !cabe(texto, limite) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    Ok(if texto.is_empty() {
        Value::Null
    } else {
        json!(texto)
    })
}

fn alteracoes(
    original: &PerfilEditavel,
    novo: &PerfilEditavel,
) -> Result<Map<String, Value>, ErroDeAcesso> {
    let mut corpo = Map::new();
    if novo.nome != original.nome {
        if novo.nome.is_empty() || !cabe(&novo.nome, LIMITE_DO_NOME) {
            return Err(ErroDeAcesso::DadosInvalidos);
        }
        corpo.insert("displayName".into(), json!(novo.nome));
    }
    if novo.pronomes != original.pronomes {
        corpo.insert(
            "pronouns".into(),
            texto_ou_nulo(&novo.pronomes, LIMITE_DOS_PRONOMES)?,
        );
    }
    if novo.sobre_mim != original.sobre_mim {
        corpo.insert(
            "bio".into(),
            texto_ou_nulo(&novo.sobre_mim, LIMITE_DO_SOBRE_MIM)?,
        );
    }
    if novo.emoji_do_recado != original.emoji_do_recado {
        corpo.insert(
            "statusEmoji".into(),
            match &novo.emoji_do_recado {
                Some(emoji) if cabe(emoji, LIMITE_DO_EMOJI) => json!(emoji),
                Some(_) => return Err(ErroDeAcesso::DadosInvalidos),
                None => Value::Null,
            },
        );
    }
    if novo.cor != original.cor {
        match novo.cor.as_deref().map(cor_em_hex) {
            Some(Some(cor)) => {
                corpo.insert("bannerColor".into(), json!(cor));
                corpo.insert("profileTheme".into(), json!(cor));
            }
            Some(None) => return Err(ErroDeAcesso::DadosInvalidos),
            None => {
                corpo.insert("bannerColor".into(), Value::Null);
                corpo.insert("profileTheme".into(), Value::Null);
            }
        }
    }
    Ok(corpo)
}

fn recado_a_enviar(
    original: &PerfilEditavel,
    novo: &PerfilEditavel,
) -> Result<Option<Value>, ErroDeAcesso> {
    if novo.recado == original.recado {
        return Ok(None);
    }
    match &novo.recado {
        Some(recado) if cabe(recado, LIMITE_DO_RECADO) => Ok(Some(json!(recado))),
        Some(_) => Err(ErroDeAcesso::DadosInvalidos),
        None => Ok(Some(Value::Null)),
    }
}

pub async fn obter_perfil_editavel() -> Result<PerfilEditavel, ErroDeAcesso> {
    let minha_id = sessao()
        .as_ref()
        .map(|aberta| aberta.usuario.id.clone())
        .ok_or(ErroDeAcesso::Credenciais)?;
    let perfil = obter_perfil(minha_id).await?;
    Ok(PerfilEditavel {
        nome: perfil.nome,
        pronomes: perfil.pronomes.unwrap_or_default(),
        sobre_mim: perfil.bio.unwrap_or_default(),
        recado: perfil.recado,
        emoji_do_recado: perfil.emoji_do_recado,
        cor: perfil.cor,
        avatar: perfil.avatar,
        banner: perfil.banner,
    })
}

async fn enviar_perfil(corpo: Map<String, Value>) -> Result<UsuarioSalvo, ErroDeAcesso> {
    let corpo = Value::Object(corpo);
    let resposta = autenticada(|acesso| {
        pedido(Method::PATCH, "/api/profile")
            .bearer_auth(acesso)
            .json(&corpo)
    })
    .await?;
    let salvo: RespostaDoSalvamento = ler_dados(resposta).await?;
    Ok(salvo.user)
}

async fn enviar_recado(recado: Value) -> Result<Option<String>, ErroDeAcesso> {
    let corpo = json!({ "customStatus": recado });
    let resposta = autenticada(|acesso| {
        pedido(Method::PATCH, "/api/friends/custom-status")
            .bearer_auth(acesso)
            .json(&corpo)
    })
    .await?;
    let salvo: RecadoSalvo = ler_dados(resposta).await?;
    Ok(aparar_opcional(salvo.custom_status))
}

pub async fn salvar_perfil_editavel(
    original: PerfilEditavel,
    novo: PerfilEditavel,
) -> Result<PerfilEditavel, ErroDeAcesso> {
    let (original, novo) = (original.aparado(), novo.aparado());
    let corpo = alteracoes(&original, &novo)?;
    let recado = recado_a_enviar(&original, &novo)?;
    let mut salvo = if corpo.is_empty() {
        novo.clone()
    } else {
        let usuario = enviar_perfil(corpo).await?.com_recado(novo.recado.clone());
        if let Some(aberta) = sessao().as_mut() {
            aberta.usuario.nome_de_exibicao.clone_from(&usuario.nome);
        }
        usuario
    };
    if let Some(recado) = recado {
        salvo.recado = enviar_recado(recado).await?;
    }
    Ok(salvo)
}

#[derive(Debug)]
pub struct Gravacao {
    pub no_servidor: PerfilEditavel,
    pub falha_na_foto: Option<ErroDaFoto>,
    pub falha_no_texto: Option<ErroDeAcesso>,
}

pub async fn gravar_perfil(
    mut original: PerfilEditavel,
    mut novo: PerfilEditavel,
    troca: Option<TrocaDeFoto>,
) -> Gravacao {
    let mut falha_na_foto = None;
    if let Some(troca) = troca {
        match trocar_a_foto(troca).await {
            Ok(avatar) => {
                original.avatar.clone_from(&avatar);
                novo.avatar = avatar;
            }
            Err(erro) => falha_na_foto = Some(erro),
        }
    }
    let (no_servidor, falha_no_texto) = match salvar_perfil_editavel(original.clone(), novo).await {
        Ok(salvo) => (salvo, None),
        Err(erro) => (original, Some(erro)),
    };
    Gravacao {
        no_servidor,
        falha_na_foto,
        falha_no_texto,
    }
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const MEU_PERFIL: &str = r#"{"data":{"user":{"id":"u","username":"pessoa","displayName":"Pessoa Souza",
        "bio":"Gosto de café.","pronouns":"ela/dela","statusEmoji":null,"customStatus":null,
        "effectiveStatus":"ONLINE","createdAt":"2026-03-15T12:00:00.000Z"}}}"#;

    const SALVO_COM_NOME: &str = r#"{"data":{"user":{"id":"u","username":"pessoa",
        "displayName":"Ana Souza","bio":"Gosto de café.","pronouns":"ela/dela"}}}"#;

    const SALVO_SEM_NADA: &str = r#"{"data":{"user":{"id":"u","username":"pessoa","displayName":null,"bio":null,"pronouns":null}}}"#;

    fn perfil(nome: &str, pronomes: &str, sobre_mim: &str) -> PerfilEditavel {
        PerfilEditavel {
            nome: nome.into(),
            pronomes: pronomes.into(),
            sobre_mim: sobre_mim.into(),
            recado: None,
            emoji_do_recado: None,
            cor: None,
            avatar: None,
            banner: None,
        }
    }

    fn com_cor(cor: Option<&str>) -> PerfilEditavel {
        PerfilEditavel {
            cor: cor.map(Into::into),
            ..base()
        }
    }

    fn com_recado(recado: Option<&str>, emoji: Option<&str>) -> PerfilEditavel {
        PerfilEditavel {
            recado: recado.map(Into::into),
            emoji_do_recado: emoji.map(Into::into),
            ..base()
        }
    }

    fn base() -> PerfilEditavel {
        perfil("Pessoa Souza", "ela/dela", "Gosto de café.")
    }

    fn api_do_perfil(salvo: &'static str) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", "/api/profile/u", Some("velho")) => Resposta::com(200, MEU_PERFIL),
            ("PATCH", "/api/profile", Some("velho")) => Resposta::com(200, salvo),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn corpo_enviado(recebido: &Recebido) -> Value {
        serde_json::from_str(&recebido.corpo).unwrap()
    }

    #[tokio::test]
    async fn ler_o_perfil_proprio_traz_nome_pronomes_e_sobre_mim() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        assert_eq!(obter_perfil_editavel().await, Ok(base()));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(recebidos[0].caminho, "/api/profile/u");
    }

    const MEU_PERFIL_COM_FOTO: &str = r#"{"data":{"user":{"id":"u","username":"pessoa","displayName":"Pessoa Souza",
        "avatarUrl":"/uploads/eu.webp","bio":"Gosto de café.","pronouns":"ela/dela","statusEmoji":null,
        "customStatus":null,"effectiveStatus":"ONLINE","createdAt":"2026-03-15T12:00:00.000Z"}}}"#;

    const SALVO_COM_FOTO: &str = r#"{"data":{"user":{"id":"u","username":"pessoa",
        "displayName":"Ana Souza","bio":"Gosto de café.","pronouns":"ela/dela","avatarUrl":"/uploads/eu.webp"}}}"#;

    #[tokio::test]
    async fn ler_o_perfil_proprio_traz_a_foto_com_endereco_completo() {
        let (_serie, servidor) = preparar(|recebido| match recebido.portador() {
            Some("velho") => Resposta::com(200, MEU_PERFIL_COM_FOTO),
            _ => Resposta::com(401, RECUSADO),
        })
        .await;
        assert_eq!(
            obter_perfil_editavel().await.map(|perfil| perfil.avatar),
            Ok(Some(format!("{}/uploads/eu.webp", servidor.endereco)))
        );
    }

    #[tokio::test]
    async fn salvar_devolve_a_foto_que_o_servidor_guardou_com_endereco_completo() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_FOTO)).await;
        let novo = perfil("Ana Souza", "ela/dela", "Gosto de café.");
        assert_eq!(
            salvar_perfil_editavel(base(), novo)
                .await
                .map(|salvo| salvo.avatar),
            Ok(Some(format!("{}/uploads/eu.webp", servidor.endereco)))
        );
    }

    #[tokio::test]
    async fn salvar_sem_foto_no_retorno_do_servidor_deixa_a_foto_vazia() {
        let (_serie, _servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        let novo = perfil("Ana Souza", "ela/dela", "Gosto de café.");
        assert_eq!(
            salvar_perfil_editavel(base(), novo)
                .await
                .map(|salvo| salvo.avatar),
            Ok(None)
        );
    }

    #[tokio::test]
    async fn so_a_foto_diferente_nao_conta_como_mudanca_de_texto() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        let com_foto = PerfilEditavel {
            avatar: Some("http://x/eu.webp".into()),
            ..base()
        };
        assert_eq!(
            salvar_perfil_editavel(base(), com_foto.clone()).await,
            Ok(com_foto)
        );
        assert!(servidor.recebidos().is_empty());
    }

    const MEU_PERFIL_COM_BANNER: &str = r#"{"data":{"user":{"id":"u","username":"pessoa","displayName":"Pessoa Souza",
        "bannerUrl":"/uploads/banner.webp","bannerPositionY":20,"bannerScale":150,"bio":"Gosto de café.",
        "pronouns":"ela/dela","statusEmoji":null,"customStatus":null,"effectiveStatus":"ONLINE",
        "createdAt":"2026-03-15T12:00:00.000Z"}}}"#;

    const SALVO_COM_BANNER: &str = r#"{"data":{"user":{"id":"u","username":"pessoa",
        "displayName":"Ana Souza","bio":"Gosto de café.","pronouns":"ela/dela",
        "bannerUrl":"/uploads/banner.webp","bannerPositionY":20,"bannerScale":150}}}"#;

    fn banner_de_teste(endereco: &str) -> BannerDoPerfil {
        BannerDoPerfil {
            url: format!("{endereco}/uploads/banner.webp"),
            posicao_y: 20,
            escala: 150,
        }
    }

    #[tokio::test]
    async fn ler_o_perfil_proprio_traz_o_banner_com_endereco_completo_zoom_e_posicao() {
        let (_serie, servidor) = preparar(|recebido| match recebido.portador() {
            Some("velho") => Resposta::com(200, MEU_PERFIL_COM_BANNER),
            _ => Resposta::com(401, RECUSADO),
        })
        .await;
        assert_eq!(
            obter_perfil_editavel().await.map(|perfil| perfil.banner),
            Ok(Some(banner_de_teste(&servidor.endereco)))
        );
    }

    #[tokio::test]
    async fn ler_o_perfil_proprio_sem_banner_deixa_o_banner_vazio() {
        let (_serie, _servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        assert_eq!(
            obter_perfil_editavel().await.map(|perfil| perfil.banner),
            Ok(None)
        );
    }

    #[tokio::test]
    async fn salvar_devolve_o_banner_que_o_servidor_guardou() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_BANNER)).await;
        let novo = perfil("Ana Souza", "ela/dela", "Gosto de café.");
        assert_eq!(
            salvar_perfil_editavel(base(), novo)
                .await
                .map(|salvo| salvo.banner),
            Ok(Some(banner_de_teste(&servidor.endereco)))
        );
    }

    #[tokio::test]
    async fn so_o_banner_diferente_nao_conta_como_mudanca_de_texto() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        let com_banner = PerfilEditavel {
            banner: Some(banner_de_teste("http://x")),
            ..base()
        };
        assert_eq!(
            salvar_perfil_editavel(base(), com_banner.clone()).await,
            Ok(com_banner)
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn sem_sessao_aberta_ler_o_perfil_recusa_sem_chamar_o_servidor() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        sessao().take();
        assert_eq!(
            obter_perfil_editavel().await,
            Err(ErroDeAcesso::Credenciais)
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn salvar_so_o_nome_manda_so_o_nome_e_devolve_o_que_o_servidor_guardou() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        let novo = perfil("Ana Souza", "ela/dela", "Gosto de café.");
        assert_eq!(
            salvar_perfil_editavel(base(), novo).await,
            Ok(perfil("Ana Souza", "ela/dela", "Gosto de café."))
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            corpo_enviado(&recebidos[0]),
            json!({"displayName": "Ana Souza"})
        );
    }

    fn nome_na_sessao() -> String {
        sessao()
            .as_ref()
            .map(|aberta| aberta.usuario.nome_de_exibicao.clone())
            .unwrap_or_default()
    }

    #[tokio::test]
    async fn salvar_o_nome_atualiza_o_nome_da_sessao_aberta() {
        let (_serie, _servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        assert_eq!(nome_na_sessao(), "Pessoa");
        let novo = perfil("Ana Souza", "ela/dela", "Gosto de café.");
        assert!(salvar_perfil_editavel(base(), novo).await.is_ok());
        assert_eq!(nome_na_sessao(), "Ana Souza");
    }

    #[tokio::test]
    async fn salvar_que_falha_deixa_o_nome_da_sessao_como_estava() {
        let (_serie, _servidor) = preparar(|recebido| match recebido.metodo.as_str() {
            "PATCH" => Resposta::com(500, r#"{"error":"x"}"#),
            _ => Resposta::com(401, RECUSADO),
        })
        .await;
        let novo = perfil("Ana Souza", "ela/dela", "Gosto de café.");
        assert!(salvar_perfil_editavel(base(), novo).await.is_err());
        assert_eq!(nome_na_sessao(), "Pessoa");
    }

    #[tokio::test]
    async fn salvar_sem_mudar_nada_nem_chama_o_servidor() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        assert_eq!(salvar_perfil_editavel(base(), base()).await, Ok(base()));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn espacos_nas_pontas_nao_contam_como_mudanca() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        let com_espacos = perfil("  Pessoa Souza ", " ela/dela", "Gosto de café.\n");
        assert_eq!(
            salvar_perfil_editavel(base(), com_espacos).await,
            Ok(base())
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn esvaziar_pronomes_e_sobre_mim_manda_nulo() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_SEM_NADA)).await;
        let resultado = salvar_perfil_editavel(base(), perfil("Pessoa Souza", "  ", "")).await;
        assert_eq!(resultado, Ok(perfil("pessoa", "", "")));
        assert_eq!(
            corpo_enviado(&servidor.recebidos()[0]),
            json!({"pronouns": null, "bio": null})
        );
    }

    #[tokio::test]
    async fn mudar_os_tres_campos_manda_os_tres() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        let novo = perfil("Ana Souza", "ela", "Outra vida.");
        assert!(salvar_perfil_editavel(base(), novo).await.is_ok());
        assert_eq!(
            corpo_enviado(&servidor.recebidos()[0]),
            json!({"displayName": "Ana Souza", "pronouns": "ela", "bio": "Outra vida."})
        );
    }

    #[tokio::test]
    async fn nome_vazio_e_recusado_sem_chamar_o_servidor() {
        let (_serie, servidor) = preparar(api_do_perfil(SALVO_COM_NOME)).await;
        let resultado =
            salvar_perfil_editavel(base(), perfil("   ", "ela/dela", "Gosto de café.")).await;
        assert_eq!(resultado, Err(ErroDeAcesso::DadosInvalidos));
        assert!(servidor.recebidos().is_empty());
    }

    #[test]
    fn limites_sao_contados_em_unidades_utf16_como_o_servidor() {
        let emoji = "😀";
        assert_eq!(emoji.encode_utf16().count(), 2);
        let casos = [
            (perfil(&"a".repeat(64), "", ""), true),
            (perfil(&"a".repeat(65), "", ""), false),
            (perfil(&emoji.repeat(32), "", ""), true),
            (perfil(&emoji.repeat(33), "", ""), false),
            (perfil("a", &"p".repeat(32), ""), true),
            (perfil("a", &"p".repeat(33), ""), false),
            (perfil("a", "", &"s".repeat(300)), true),
            (perfil("a", "", &"s".repeat(301)), false),
            (perfil("a", "", &emoji.repeat(151)), false),
        ];
        let vazio = perfil("b", "", "");
        for (novo, cabe) in casos {
            assert_eq!(alteracoes(&vazio, &novo).is_ok(), cabe, "{novo:?}");
        }
    }

    #[tokio::test]
    async fn falha_do_servidor_vira_erro_de_servidor() {
        let (_serie, _servidor) = preparar(|recebido| match recebido.metodo.as_str() {
            "PATCH" => Resposta::com(500, r#"{"error":"x"}"#),
            _ => Resposta::com(401, RECUSADO),
        })
        .await;
        let novo = perfil("Ana Souza", "ela/dela", "Gosto de café.");
        assert_eq!(
            salvar_perfil_editavel(base(), novo).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    const MEU_PERFIL_COM_RECADO: &str = r#"{"data":{"user":{"id":"u","username":"pessoa","displayName":"Pessoa Souza",
        "bio":"Gosto de café.","pronouns":"ela/dela","statusEmoji":"☕","customStatus":"em foco",
        "effectiveStatus":"ONLINE","createdAt":"2026-03-15T12:00:00.000Z"}}}"#;

    const SALVO_COM_EMOJI: &str = r#"{"data":{"user":{"id":"u","username":"pessoa",
        "displayName":"Pessoa Souza","bio":"Gosto de café.","pronouns":"ela/dela","statusEmoji":"☕"}}}"#;

    const SALVO_SEM_EMOJI: &str = r#"{"data":{"user":{"id":"u","username":"pessoa",
        "displayName":"Pessoa Souza","bio":"Gosto de café.","pronouns":"ela/dela","statusEmoji":null}}}"#;

    const RECADO_SALVO: &str = r#"{"data":{"customStatus":"em foco"}}"#;
    const RECADO_LIMPO: &str = r#"{"data":{"customStatus":null}}"#;

    fn api_com_recado(
        salvo: &'static str,
        recado: &'static str,
        perfil_proprio: &'static str,
    ) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", "/api/profile/u", Some("velho")) => Resposta::com(200, perfil_proprio),
            ("PATCH", "/api/profile", Some("velho")) => Resposta::com(200, salvo),
            ("PATCH", "/api/friends/custom-status", Some("velho")) => Resposta::com(200, recado),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn caminhos(servidor: &crate::servidor_falso::ServidorFalso) -> Vec<String> {
        servidor
            .recebidos()
            .iter()
            .map(|recebido| recebido.caminho.clone())
            .collect()
    }

    #[tokio::test]
    async fn ler_o_perfil_proprio_traz_o_recado_e_o_emoji() {
        let (_serie, _servidor) = preparar(api_com_recado(
            SALVO_COM_NOME,
            RECADO_SALVO,
            MEU_PERFIL_COM_RECADO,
        ))
        .await;
        assert_eq!(
            obter_perfil_editavel().await,
            Ok(com_recado(Some("em foco"), Some("☕")))
        );
    }

    #[tokio::test]
    async fn salvar_so_o_recado_chama_so_a_rota_do_recado() {
        let (_serie, servidor) =
            preparar(api_com_recado(SALVO_COM_NOME, RECADO_SALVO, MEU_PERFIL)).await;
        let resultado = salvar_perfil_editavel(base(), com_recado(Some("  em foco "), None)).await;
        assert_eq!(resultado, Ok(com_recado(Some("em foco"), None)));
        let recebidos = servidor.recebidos();
        assert_eq!(caminhos(&servidor), ["/api/friends/custom-status"]);
        assert_eq!(
            corpo_enviado(&recebidos[0]),
            json!({"customStatus": "em foco"})
        );
    }

    #[tokio::test]
    async fn salvar_so_o_emoji_chama_so_a_rota_do_perfil_com_status_emoji() {
        let (_serie, servidor) =
            preparar(api_com_recado(SALVO_COM_EMOJI, RECADO_SALVO, MEU_PERFIL)).await;
        let resultado = salvar_perfil_editavel(base(), com_recado(None, Some("☕"))).await;
        assert_eq!(resultado, Ok(com_recado(None, Some("☕"))));
        let recebidos = servidor.recebidos();
        assert_eq!(caminhos(&servidor), ["/api/profile"]);
        assert_eq!(corpo_enviado(&recebidos[0]), json!({"statusEmoji": "☕"}));
    }

    #[tokio::test]
    async fn tirar_o_emoji_e_o_recado_manda_nulo_nas_duas_rotas() {
        let (_serie, servidor) = preparar(api_com_recado(
            SALVO_SEM_EMOJI,
            RECADO_LIMPO,
            MEU_PERFIL_COM_RECADO,
        ))
        .await;
        let resultado =
            salvar_perfil_editavel(com_recado(Some("em foco"), Some("☕")), base()).await;
        assert_eq!(resultado, Ok(base()));
        let recebidos = servidor.recebidos();
        assert_eq!(corpo_enviado(&recebidos[0]), json!({"statusEmoji": null}));
        assert_eq!(corpo_enviado(&recebidos[1]), json!({"customStatus": null}));
    }

    #[tokio::test]
    async fn recado_so_de_espacos_conta_como_vazio_e_nao_chama_o_servidor() {
        let (_serie, servidor) =
            preparar(api_com_recado(SALVO_COM_NOME, RECADO_SALVO, MEU_PERFIL)).await;
        let resultado = salvar_perfil_editavel(base(), com_recado(Some("   "), Some(" "))).await;
        assert_eq!(resultado, Ok(base()));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn mudar_o_nome_e_o_recado_manda_o_perfil_primeiro_e_o_recado_depois() {
        let (_serie, servidor) =
            preparar(api_com_recado(SALVO_COM_NOME, RECADO_SALVO, MEU_PERFIL)).await;
        let novo = PerfilEditavel {
            nome: "Ana Souza".into(),
            ..com_recado(Some("em foco"), None)
        };
        let resultado = salvar_perfil_editavel(base(), novo).await;
        assert_eq!(
            resultado,
            Ok(PerfilEditavel {
                nome: "Ana Souza".into(),
                ..com_recado(Some("em foco"), None)
            })
        );
        assert_eq!(
            caminhos(&servidor),
            ["/api/profile", "/api/friends/custom-status"]
        );
        assert_eq!(nome_na_sessao(), "Ana Souza");
    }

    const MEU_PERFIL_COM_COR: &str = r##"{"data":{"user":{"id":"u","username":"pessoa","displayName":"Pessoa Souza",
        "bio":"Gosto de café.","pronouns":"ela/dela","bannerColor":"#3A7BD5","profileTheme":"#3A7BD5",
        "effectiveStatus":"ONLINE","createdAt":"2026-03-15T12:00:00.000Z"}}}"##;

    const SALVO_COM_COR: &str = r##"{"data":{"user":{"id":"u","username":"pessoa",
        "displayName":"Pessoa Souza","bio":"Gosto de café.","pronouns":"ela/dela","bannerColor":"#3A7BD5"}}}"##;

    const SALVO_SEM_COR: &str = r##"{"data":{"user":{"id":"u","username":"pessoa",
        "displayName":"Pessoa Souza","bio":"Gosto de café.","pronouns":"ela/dela","bannerColor":null}}}"##;

    #[tokio::test]
    async fn ler_o_perfil_proprio_traz_a_cor_em_minusculo() {
        let (_serie, _servidor) = preparar(api_com_recado(
            SALVO_COM_NOME,
            RECADO_SALVO,
            MEU_PERFIL_COM_COR,
        ))
        .await;
        assert_eq!(obter_perfil_editavel().await, Ok(com_cor(Some("#3a7bd5"))));
    }

    #[tokio::test]
    async fn salvar_so_a_cor_manda_a_cor_do_banner_e_do_tema_normalizadas() {
        let (_serie, servidor) =
            preparar(api_com_recado(SALVO_COM_COR, RECADO_SALVO, MEU_PERFIL)).await;
        let resultado = salvar_perfil_editavel(base(), com_cor(Some(" 3A7BD5 "))).await;
        assert_eq!(resultado, Ok(com_cor(Some("#3a7bd5"))));
        let recebidos = servidor.recebidos();
        assert_eq!(caminhos(&servidor), ["/api/profile"]);
        assert_eq!(
            corpo_enviado(&recebidos[0]),
            json!({"bannerColor": "#3a7bd5", "profileTheme": "#3a7bd5"})
        );
    }

    #[tokio::test]
    async fn tirar_a_cor_manda_nulo_no_banner_e_no_tema() {
        let (_serie, servidor) = preparar(api_com_recado(
            SALVO_SEM_COR,
            RECADO_SALVO,
            MEU_PERFIL_COM_COR,
        ))
        .await;
        let resultado = salvar_perfil_editavel(com_cor(Some("#3a7bd5")), base()).await;
        assert_eq!(resultado, Ok(base()));
        assert_eq!(
            corpo_enviado(&servidor.recebidos()[0]),
            json!({"bannerColor": null, "profileTheme": null})
        );
    }

    #[tokio::test]
    async fn a_mesma_cor_escrita_de_outro_jeito_nao_conta_como_mudanca() {
        let (_serie, servidor) = preparar(api_com_recado(
            SALVO_COM_COR,
            RECADO_SALVO,
            MEU_PERFIL_COM_COR,
        ))
        .await;
        let resultado =
            salvar_perfil_editavel(com_cor(Some("#3a7bd5")), com_cor(Some("  #3A7BD5"))).await;
        assert_eq!(resultado, Ok(com_cor(Some("#3a7bd5"))));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn cor_invalida_e_recusada_sem_mandar_nem_o_nome_novo() {
        let (_serie, servidor) =
            preparar(api_com_recado(SALVO_COM_COR, RECADO_SALVO, MEU_PERFIL)).await;
        for cor in [
            "#fff",
            "azul",
            "#3a7bdg",
            "linear-gradient(135deg,#ff6b9d,#ffd6a5)",
        ] {
            let novo = PerfilEditavel {
                nome: "Ana Souza".into(),
                ..com_cor(Some(cor))
            };
            assert_eq!(
                salvar_perfil_editavel(base(), novo).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{cor}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn cor_so_de_espacos_conta_como_sem_cor_e_nao_chama_o_servidor() {
        let (_serie, servidor) =
            preparar(api_com_recado(SALVO_COM_COR, RECADO_SALVO, MEU_PERFIL)).await;
        let resultado = salvar_perfil_editavel(base(), com_cor(Some("   "))).await;
        assert_eq!(resultado, Ok(base()));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn salvar_o_recado_devolve_o_que_o_servidor_guardou() {
        let (_serie, _servidor) =
            preparar(api_com_recado(SALVO_COM_NOME, RECADO_SALVO, MEU_PERFIL)).await;
        let resultado = salvar_perfil_editavel(base(), com_recado(Some("outro texto"), None)).await;
        assert_eq!(resultado, Ok(com_recado(Some("em foco"), None)));
    }

    #[tokio::test]
    async fn mudar_so_o_nome_com_recado_ja_salvo_mantem_o_recado_no_resultado() {
        let (_serie, servidor) = preparar(api_com_recado(
            SALVO_COM_NOME,
            RECADO_SALVO,
            MEU_PERFIL_COM_RECADO,
        ))
        .await;
        let original = com_recado(Some("em foco"), Some("☕"));
        let novo = PerfilEditavel {
            nome: "Ana Souza".into(),
            ..original.clone()
        };
        let resultado = salvar_perfil_editavel(original, novo).await;
        assert_eq!(
            resultado.map(|salvo| salvo.recado),
            Ok(Some("em foco".into()))
        );
        assert_eq!(caminhos(&servidor), ["/api/profile"]);
    }

    #[tokio::test]
    async fn perfil_que_falha_nao_envia_o_recado() {
        let (_serie, servidor) = preparar(|recebido| match recebido.caminho.as_str() {
            "/api/profile" => Resposta::com(500, r#"{"error":"x"}"#),
            _ => Resposta::com(200, RECADO_SALVO),
        })
        .await;
        let novo = PerfilEditavel {
            nome: "Ana Souza".into(),
            ..com_recado(Some("em foco"), None)
        };
        assert_eq!(
            salvar_perfil_editavel(base(), novo).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(caminhos(&servidor), ["/api/profile"]);
    }

    #[tokio::test]
    async fn recado_que_falha_depois_do_perfil_salvo_devolve_o_erro_e_mantem_o_nome_novo() {
        let (_serie, _servidor) = preparar(|recebido| match recebido.caminho.as_str() {
            "/api/profile" => Resposta::com(200, SALVO_COM_NOME),
            _ => Resposta::com(500, r#"{"error":"x"}"#),
        })
        .await;
        let novo = PerfilEditavel {
            nome: "Ana Souza".into(),
            ..com_recado(Some("em foco"), None)
        };
        assert_eq!(
            salvar_perfil_editavel(base(), novo).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(nome_na_sessao(), "Ana Souza");
    }

    #[tokio::test]
    async fn recado_invalido_nao_deixa_o_nome_novo_sair_sozinho() {
        let (_serie, servidor) =
            preparar(api_com_recado(SALVO_COM_NOME, RECADO_SALVO, MEU_PERFIL)).await;
        let novo = PerfilEditavel {
            nome: "Ana Souza".into(),
            ..com_recado(Some(&"r".repeat(101)), None)
        };
        assert_eq!(
            salvar_perfil_editavel(base(), novo).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[test]
    fn limites_do_recado_e_do_emoji_sao_contados_em_unidades_utf16() {
        let emoji = "😀";
        let casos = [
            (com_recado(Some(&"r".repeat(100)), None), true),
            (com_recado(Some(&"r".repeat(101)), None), false),
            (com_recado(Some(&emoji.repeat(50)), None), true),
            (com_recado(Some(&emoji.repeat(51)), None), false),
            (com_recado(None, Some(&emoji.repeat(4))), true),
            (
                com_recado(None, Some(&format!("{}a", emoji.repeat(4)))),
                false,
            ),
        ];
        for (novo, cabe) in casos {
            let aceito =
                alteracoes(&base(), &novo).is_ok() && recado_a_enviar(&base(), &novo).is_ok();
            assert_eq!(aceito, cabe, "{novo:?}");
        }
    }

    const FOTO_ENVIADA: &str = r#"{"data":{"url":"/uploads/novo.webp"}}"#;
    const NOME_COM_A_FOTO_VELHA: &str = r#"{"data":{"user":{"id":"u","username":"pessoa",
        "displayName":"Ana Souza","bio":"Gosto de café.","pronouns":"ela/dela","avatarUrl":"/uploads/eu.webp"}}}"#;
    const NOME_COM_A_FOTO_NOVA: &str = r#"{"data":{"user":{"id":"u","username":"pessoa",
        "displayName":"Ana Souza","bio":"Gosto de café.","pronouns":"ela/dela","avatarUrl":"/uploads/novo.webp"}}}"#;

    struct FotoNoDisco(std::path::PathBuf);

    impl FotoNoDisco {
        fn nova() -> Self {
            let caminho =
                std::env::temp_dir().join(format!("astra-perfil-{}.png", uuid::Uuid::new_v4()));
            std::fs::write(&caminho, [0x89, b'P', b'N', b'G', 0x0d, 0x0a, 0x1a, 0x0a]).unwrap();
            Self(caminho)
        }

        fn troca(&self) -> TrocaDeFoto {
            TrocaDeFoto::Nova {
                caminho: self.0.to_string_lossy().into_owned(),
                vista: crate::api::foto_de_perfil::RecorteNaVista {
                    largura: 10,
                    altura: 10,
                    x: 0,
                    y: 0,
                    lado: 10,
                },
            }
        }
    }

    impl Drop for FotoNoDisco {
        fn drop(&mut self) {
            std::fs::remove_file(&self.0).ok();
        }
    }

    fn api_de_gravacao(
        envio_da_foto: u16,
        gravacao_do_texto: u16,
    ) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| {
            let troca_de_avatar = recebido.corpo.contains("avatarUrl");
            match (recebido.metodo.as_str(), recebido.caminho.as_str()) {
                ("POST", "/api/profile/foto") => Resposta::com(envio_da_foto, FOTO_ENVIADA),
                ("PATCH", "/api/profile") if troca_de_avatar => {
                    Resposta::com(200, NOME_COM_A_FOTO_NOVA)
                }
                ("PATCH", "/api/profile") if envio_da_foto == 200 => {
                    Resposta::com(gravacao_do_texto, NOME_COM_A_FOTO_NOVA)
                }
                ("PATCH", "/api/profile") => {
                    Resposta::com(gravacao_do_texto, NOME_COM_A_FOTO_VELHA)
                }
                _ => Resposta::com(401, RECUSADO),
            }
        }
    }

    fn com_foto_velha(nome: &str) -> PerfilEditavel {
        PerfilEditavel {
            nome: nome.into(),
            avatar: Some("http://x/uploads/eu.webp".into()),
            ..base()
        }
    }

    fn pedidos(recebidos: &[Recebido]) -> Vec<(String, Value)> {
        recebidos
            .iter()
            .map(|recebido| (recebido.metodo.clone(), corpo_enviado(recebido)))
            .collect()
    }

    #[tokio::test]
    async fn salvar_manda_a_foto_e_depois_o_texto() {
        let (_serie, servidor) = preparar(api_de_gravacao(200, 200)).await;
        let foto = FotoNoDisco::nova();
        let gravacao = gravar_perfil(
            com_foto_velha("Pessoa Souza"),
            com_foto_velha("Ana Souza"),
            Some(foto.troca()),
        )
        .await;
        assert_eq!(
            (gravacao.falha_na_foto, gravacao.falha_no_texto),
            (None, None)
        );
        assert_eq!(gravacao.no_servidor.nome, "Ana Souza");
        assert_eq!(
            gravacao.no_servidor.avatar,
            Some(format!("{}/uploads/novo.webp", servidor.endereco))
        );
        let pedidos = pedidos(&servidor.recebidos());
        assert_eq!(pedidos.len(), 3);
        assert_eq!(pedidos[0].0, "POST");
        assert_eq!(
            pedidos[1],
            ("PATCH".into(), json!({"avatarUrl": "/uploads/novo.webp"}))
        );
        assert_eq!(
            pedidos[2],
            ("PATCH".into(), json!({"displayName": "Ana Souza"}))
        );
    }

    #[tokio::test]
    async fn foto_recusada_nao_segura_o_texto_nem_troca_o_avatar() {
        let (_serie, servidor) = preparar(api_de_gravacao(422, 200)).await;
        let foto = FotoNoDisco::nova();
        let gravacao = gravar_perfil(
            com_foto_velha("Pessoa Souza"),
            com_foto_velha("Ana Souza"),
            Some(foto.troca()),
        )
        .await;
        assert_eq!(
            (gravacao.falha_na_foto, gravacao.falha_no_texto),
            (Some(ErroDaFoto::ImagemRecusada), None)
        );
        assert_eq!(gravacao.no_servidor.nome, "Ana Souza");
        assert_eq!(servidor.quantos("PATCH", "/api/profile"), 1);
        assert_eq!(
            pedidos(&servidor.recebidos())[1].1,
            json!({"displayName": "Ana Souza"})
        );
    }

    #[tokio::test]
    async fn texto_recusado_nao_esquece_a_foto_que_ja_subiu() {
        let (_serie, servidor) = preparar(api_de_gravacao(200, 500)).await;
        let foto = FotoNoDisco::nova();
        let gravacao = gravar_perfil(
            com_foto_velha("Pessoa Souza"),
            com_foto_velha("Ana Souza"),
            Some(foto.troca()),
        )
        .await;
        assert_eq!(
            (gravacao.falha_na_foto, gravacao.falha_no_texto),
            (None, Some(ErroDeAcesso::Servidor))
        );
        assert_eq!(gravacao.no_servidor.nome, "Pessoa Souza");
        assert_eq!(
            gravacao.no_servidor.avatar,
            Some(format!("{}/uploads/novo.webp", servidor.endereco))
        );
    }

    #[tokio::test]
    async fn remover_so_a_foto_manda_um_pedido_com_avatar_nulo() {
        let (_serie, servidor) = preparar(api_de_gravacao(200, 200)).await;
        let gravacao = gravar_perfil(
            com_foto_velha("Pessoa Souza"),
            com_foto_velha("Pessoa Souza"),
            Some(TrocaDeFoto::Remover),
        )
        .await;
        assert_eq!(gravacao.no_servidor.avatar, None);
        assert_eq!(
            pedidos(&servidor.recebidos()),
            vec![("PATCH".to_owned(), json!({"avatarUrl": null}))]
        );
    }
}
