use reqwest::Method;
use serde::Deserialize;
use serde_json::{json, Map, Value};

use crate::acesso::{autenticada, ler_dados, pedido, sessao};
use crate::api::anexos::endereco_da_imagem;
use crate::api::perfil::obter_perfil;
use crate::api::sessao::{nome_para_exibir, ErroDeAcesso};

const LIMITE_DO_NOME: usize = 64;
const LIMITE_DOS_PRONOMES: usize = 32;
const LIMITE_DO_SOBRE_MIM: usize = 300;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PerfilEditavel {
    pub nome: String,
    pub pronomes: String,
    pub sobre_mim: String,
    pub avatar: Option<String>,
}

impl PerfilEditavel {
    fn aparado(self) -> Self {
        Self {
            nome: self.nome.trim().to_owned(),
            pronomes: self.pronomes.trim().to_owned(),
            sobre_mim: self.sobre_mim.trim().to_owned(),
            avatar: self.avatar,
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
    avatar_url: Option<String>,
}

#[derive(Deserialize)]
struct RespostaDoSalvamento {
    user: UsuarioSalvo,
}

impl From<UsuarioSalvo> for PerfilEditavel {
    fn from(salvo: UsuarioSalvo) -> Self {
        Self {
            nome: nome_para_exibir(salvo.display_name, &salvo.username),
            pronomes: salvo.pronouns.unwrap_or_default(),
            sobre_mim: salvo.bio.unwrap_or_default(),
            avatar: endereco_da_imagem(salvo.avatar_url),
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
    Ok(corpo)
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
        avatar: perfil.avatar,
    })
}

pub async fn salvar_perfil_editavel(
    original: PerfilEditavel,
    novo: PerfilEditavel,
) -> Result<PerfilEditavel, ErroDeAcesso> {
    let (original, novo) = (original.aparado(), novo.aparado());
    let corpo = alteracoes(&original, &novo)?;
    if corpo.is_empty() {
        return Ok(novo);
    }
    let corpo = Value::Object(corpo);
    let resposta = autenticada(|acesso| {
        pedido(Method::PATCH, "/api/profile")
            .bearer_auth(acesso)
            .json(&corpo)
    })
    .await?;
    let salvo: RespostaDoSalvamento = ler_dados(resposta).await?;
    let salvo = PerfilEditavel::from(salvo.user);
    if let Some(aberta) = sessao().as_mut() {
        aberta.usuario.nome_de_exibicao.clone_from(&salvo.nome);
    }
    Ok(salvo)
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
            avatar: None,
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
}
