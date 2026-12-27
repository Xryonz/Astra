use reqwest::Method;
use serde::Deserialize;

use crate::acesso::{autenticada, identificador_valido, ler_dados, pedido, sessao};
use crate::api::anexos::endereco_da_imagem;
use crate::api::membros::PRESENCA_OFFLINE;
use crate::api::sessao::{nome_para_exibir, ErroDeAcesso};

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum EstadoDePresenca {
    Online,
    Ausente,
    NaoPerturbe,
    Offline,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PerfilDaPessoa {
    pub avatar: Option<String>,
    pub nome: String,
    pub usuario: String,
    pub pronomes: Option<String>,
    pub emoji_do_recado: Option<String>,
    pub recado: Option<String>,
    pub bio: Option<String>,
    pub cor: Option<String>,
    pub banner: Option<String>,
    pub banner_posicao_y: u32,
    pub banner_escala: u32,
    pub estado: EstadoDePresenca,
    pub criado_em: String,
    pub amigos_em_comum: u32,
    pub constelacoes_em_comum: u32,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct UsuarioDePerfilRemoto {
    username: String,
    display_name: Option<String>,
    avatar_url: Option<String>,
    pronouns: Option<String>,
    status_emoji: Option<String>,
    custom_status: Option<String>,
    bio: Option<String>,
    banner_color: Option<String>,
    banner_url: Option<String>,
    banner_position_y: Option<i64>,
    banner_scale: Option<i64>,
    effective_status: Option<String>,
    created_at: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ConstelacaoEmComumRemota {
    #[serde(default)]
    is_group: bool,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PerfilRemoto {
    user: UsuarioDePerfilRemoto,
    #[serde(default)]
    mutual_servers: Vec<ConstelacaoEmComumRemota>,
    #[serde(default)]
    mutual_friends: u32,
}

const POSICAO_Y_DO_BANNER: (u32, u32, u32) = (0, 100, 50);
const ESCALA_DO_BANNER: (u32, u32, u32) = (50, 300, 100);

fn dentro_do_intervalo(valor: Option<i64>, (minimo, maximo, padrao): (u32, u32, u32)) -> u32 {
    valor
        .and_then(|numero| u32::try_from(numero.clamp(i64::from(minimo), i64::from(maximo))).ok())
        .unwrap_or(padrao)
}

fn nao_vazio(texto: Option<String>) -> Option<String> {
    texto.filter(|valor| !valor.trim().is_empty())
}

pub(crate) fn cor_em_hex(texto: &str) -> Option<String> {
    let texto = texto.trim();
    let digitos = texto.strip_prefix('#').unwrap_or(texto);
    (digitos.len() == 6 && digitos.chars().all(|digito| digito.is_ascii_hexdigit()))
        .then(|| format!("#{}", digitos.to_ascii_lowercase()))
}

fn estado_de_presenca(efetivo: Option<&str>, propria_pessoa: bool) -> EstadoDePresenca {
    match efetivo {
        Some("ONLINE") => EstadoDePresenca::Online,
        Some("IDLE") => EstadoDePresenca::Ausente,
        Some("DND") => EstadoDePresenca::NaoPerturbe,
        Some(PRESENCA_OFFLINE) | None if propria_pessoa => EstadoDePresenca::Online,
        _ => EstadoDePresenca::Offline,
    }
}

fn perfil_da_api(remoto: PerfilRemoto, propria_pessoa: bool) -> PerfilDaPessoa {
    let usuario = remoto.user;
    PerfilDaPessoa {
        avatar: endereco_da_imagem(usuario.avatar_url),
        nome: nome_para_exibir(usuario.display_name, &usuario.username),
        pronomes: nao_vazio(usuario.pronouns),
        emoji_do_recado: nao_vazio(usuario.status_emoji),
        recado: nao_vazio(usuario.custom_status),
        bio: nao_vazio(usuario.bio),
        cor: usuario.banner_color.as_deref().and_then(cor_em_hex),
        banner: endereco_da_imagem(usuario.banner_url),
        banner_posicao_y: dentro_do_intervalo(usuario.banner_position_y, POSICAO_Y_DO_BANNER),
        banner_escala: dentro_do_intervalo(usuario.banner_scale, ESCALA_DO_BANNER),
        estado: estado_de_presenca(usuario.effective_status.as_deref(), propria_pessoa),
        criado_em: usuario.created_at,
        amigos_em_comum: remoto.mutual_friends,
        constelacoes_em_comum: remoto
            .mutual_servers
            .iter()
            .filter(|constelacao| !constelacao.is_group)
            .count() as u32,
        usuario: usuario.username,
    }
}

pub async fn obter_perfil(pessoa: String) -> Result<PerfilDaPessoa, ErroDeAcesso> {
    if !identificador_valido(&pessoa) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("/api/profile/{pessoa}");
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let remoto: PerfilRemoto = ler_dados(resposta).await?;
    let propria_pessoa = sessao()
        .as_ref()
        .is_some_and(|aberta| aberta.usuario.id == pessoa);
    Ok(perfil_da_api(remoto, propria_pessoa))
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const PERFIL_DE_OUTRA_PESSOA: &str = r##"{"data":{
        "user":{"id":"u2","username":"ana","displayName":"Ana Souza","avatarUrl":"/uploads/ana.webp","bio":"Gosto de café.",
                "bannerUrl":"/uploads/banner-ana.webp","bannerPositionY":20,"bannerScale":150,
                "bannerColor":"#3A7BD5","pronouns":"ela/dela","statusEmoji":"☕","customStatus":"em foco",
                "displayFont":null,"isBot":false,"status":"IDLE","effectiveStatus":"IDLE",
                "createdAt":"2026-03-15T12:00:00.000Z"},
        "mutualServers":[
            {"id":"c1","name":"Órbita","iconUrl":null,"isGroup":false,"role":"MEMBER"},
            {"id":"c2","name":"Cais","iconUrl":null,"isGroup":false,"role":"MEMBER"},
            {"id":"g1","name":"Grupo","iconUrl":null,"isGroup":true,"role":"MEMBER"}],
        "mutualFriends":4,"mutualFriendsList":[]}}"##;

    fn api_de_perfil(corpo: &'static str) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/profile/u2", Some("velho")) => Resposta::com(200, corpo),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn perfil_da_api_vira_perfil_com_estado_recado_e_contagens() {
        let (_serie, servidor) = preparar(api_de_perfil(PERFIL_DE_OUTRA_PESSOA)).await;
        let esperado = PerfilDaPessoa {
            avatar: Some(format!("{}/uploads/ana.webp", servidor.endereco)),
            nome: "Ana Souza".into(),
            usuario: "ana".into(),
            pronomes: Some("ela/dela".into()),
            emoji_do_recado: Some("☕".into()),
            recado: Some("em foco".into()),
            bio: Some("Gosto de café.".into()),
            cor: Some("#3a7bd5".into()),
            banner: Some(format!("{}/uploads/banner-ana.webp", servidor.endereco)),
            banner_posicao_y: 20,
            banner_escala: 150,
            estado: EstadoDePresenca::Ausente,
            criado_em: "2026-03-15T12:00:00.000Z".into(),
            amigos_em_comum: 4,
            constelacoes_em_comum: 2,
        };
        assert_eq!(obter_perfil("u2".into()).await, Ok(esperado));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("GET", "/api/profile/u2")
        );
    }

    #[tokio::test]
    async fn perfil_sem_nome_de_exibicao_nem_campos_opcionais_usa_o_usuario_e_deixa_o_resto_vazio()
    {
        let corpo = r#"{"data":{"user":{"id":"u2","username":"ana","displayName":null,"bio":"  ",
            "pronouns":"","statusEmoji":null,"customStatus":" ","effectiveStatus":"OFFLINE",
            "createdAt":"2026-03-15T12:00:00.000Z"}}}"#;
        let (_serie, _servidor) = preparar(api_de_perfil(corpo)).await;
        let esperado = PerfilDaPessoa {
            avatar: None,
            nome: "ana".into(),
            usuario: "ana".into(),
            pronomes: None,
            emoji_do_recado: None,
            recado: None,
            bio: None,
            cor: None,
            banner: None,
            banner_posicao_y: 50,
            banner_escala: 100,
            estado: EstadoDePresenca::Offline,
            criado_em: "2026-03-15T12:00:00.000Z".into(),
            amigos_em_comum: 0,
            constelacoes_em_comum: 0,
        };
        assert_eq!(obter_perfil("u2".into()).await, Ok(esperado));
    }

    #[tokio::test]
    async fn cor_em_degrade_guardada_por_outro_app_vira_sem_cor() {
        let corpo = r#"{"data":{"user":{"id":"u2","username":"ana","displayName":"Ana",
            "bannerColor":"linear-gradient(135deg,#ff6b9d,#ffd6a5)","effectiveStatus":"OFFLINE",
            "createdAt":"2026-03-15T12:00:00.000Z"}}}"#;
        let (_serie, _servidor) = preparar(api_de_perfil(corpo)).await;
        assert_eq!(
            obter_perfil("u2".into()).await.map(|perfil| perfil.cor),
            Ok(None)
        );
    }

    #[tokio::test]
    async fn banner_fora_dos_limites_ou_sem_numero_fica_no_limite_ou_no_padrao() {
        let casos = [
            (r#""bannerPositionY":-30,"bannerScale":10"#, 0, 50),
            (r#""bannerPositionY":180,"bannerScale":900"#, 100, 300),
            (r#""bannerPositionY":null,"bannerScale":null"#, 50, 100),
            (r#""bannerPositionY":100,"bannerScale":300"#, 100, 300),
        ];
        for (campos, posicao_esperada, escala_esperada) in casos {
            let corpo: &'static str = Box::leak(
                format!(
                    r#"{{"data":{{"user":{{"id":"u2","username":"ana","displayName":"Ana",
                    {campos},"effectiveStatus":"OFFLINE","createdAt":"2026-03-15T12:00:00.000Z"}}}}}}"#
                )
                .into_boxed_str(),
            );
            let (_serie, _servidor) = preparar(api_de_perfil(corpo)).await;
            assert_eq!(
                obter_perfil("u2".into())
                    .await
                    .map(|perfil| (perfil.banner_posicao_y, perfil.banner_escala)),
                Ok((posicao_esperada, escala_esperada)),
                "{campos}"
            );
        }
    }

    #[tokio::test]
    async fn banner_de_endereco_sem_servidor_conhecido_vira_sem_banner() {
        let casos = [
            (r#""bannerUrl":"//outro.test/b.webp""#, None),
            (r#""bannerUrl":"uploads/b.webp""#, None),
            (
                r#""bannerUrl":"https://cdn.exemplo.test/b.webp""#,
                Some("https://cdn.exemplo.test/b.webp"),
            ),
        ];
        for (campo, esperado) in casos {
            let corpo: &'static str = Box::leak(
                format!(
                    r#"{{"data":{{"user":{{"id":"u2","username":"ana","displayName":"Ana",
                    {campo},"effectiveStatus":"OFFLINE","createdAt":"2026-03-15T12:00:00.000Z"}}}}}}"#
                )
                .into_boxed_str(),
            );
            let (_serie, _servidor) = preparar(api_de_perfil(corpo)).await;
            assert_eq!(
                obter_perfil("u2".into()).await.map(|perfil| perfil.banner),
                Ok(esperado.map(str::to_owned)),
                "{campo}"
            );
        }
    }

    #[test]
    fn cor_em_hex_aceita_seis_digitos_com_ou_sem_jogo_da_velha_e_devolve_minusculo() {
        let casos = [
            ("#3A7BD5", Some("#3a7bd5")),
            ("3a7bd5", Some("#3a7bd5")),
            ("  #3a7bd5 ", Some("#3a7bd5")),
            ("#000000", Some("#000000")),
            ("#fff", None),
            ("#3a7bd5ff", None),
            ("#3a7bdg", None),
            ("##3a7bd5", None),
            ("", None),
            ("#", None),
            ("#ééé", None),
            ("linear-gradient(135deg,#ff6b9d,#ffd6a5)", None),
        ];
        for (texto, esperado) in casos {
            assert_eq!(cor_em_hex(texto).as_deref(), esperado, "{texto:?}");
        }
    }

    #[test]
    fn cada_estado_efetivo_da_api_vira_o_estado_do_perfil() {
        let casos = [
            (Some("ONLINE"), EstadoDePresenca::Online),
            (Some("IDLE"), EstadoDePresenca::Ausente),
            (Some("DND"), EstadoDePresenca::NaoPerturbe),
            (Some("INVISIBLE"), EstadoDePresenca::Offline),
            (Some("OFFLINE"), EstadoDePresenca::Offline),
            (Some("OUTRO"), EstadoDePresenca::Offline),
            (None, EstadoDePresenca::Offline),
        ];
        for (efetivo, esperado) in casos {
            assert_eq!(estado_de_presenca(efetivo, false), esperado, "{efetivo:?}");
        }
    }

    #[test]
    fn a_propria_pessoa_sem_presenca_conta_como_online_mas_invisivel_segue_offline() {
        assert_eq!(
            estado_de_presenca(Some("OFFLINE"), true),
            EstadoDePresenca::Online
        );
        assert_eq!(estado_de_presenca(None, true), EstadoDePresenca::Online);
        assert_eq!(
            estado_de_presenca(Some("INVISIBLE"), true),
            EstadoDePresenca::Offline
        );
        assert_eq!(
            estado_de_presenca(Some("DND"), true),
            EstadoDePresenca::NaoPerturbe
        );
    }

    #[tokio::test]
    async fn identificador_invalido_no_perfil_nem_chega_a_pedir() {
        let (_serie, servidor) = preparar(api_de_perfil(PERFIL_DE_OUTRA_PESSOA)).await;
        for invalido in ["", "../u2", "u2?x=1", "u 2"] {
            assert_eq!(
                obter_perfil(invalido.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{invalido:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn perfil_que_o_servidor_nao_acha_vira_erro_do_servidor() {
        let (_serie, _servidor) =
            preparar(|_| Resposta::com(404, r#"{"error":"Usuário não encontrado"}"#)).await;
        assert_eq!(obter_perfil("u2".into()).await, Err(ErroDeAcesso::Servidor));
    }

    #[tokio::test]
    async fn perfil_com_acesso_vencido_renova_e_repete_o_pedido() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/profile/u2", Some("novo")) => Resposta::com(200, PERFIL_DE_OUTRA_PESSOA),
                    ("/api/auth/refresh", Some("renovacao-velha")) => Resposta::com(200, RENOVADOS),
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        assert_eq!(
            obter_perfil("u2".into()).await.map(|perfil| perfil.nome),
            Ok("Ana Souza".to_string())
        );
        assert_eq!(servidor.quantos("GET", "/api/profile/u2"), 2);
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn resposta_de_perfil_sem_o_usuario_vira_erro_do_servidor() {
        let (_serie, _servidor) = preparar(api_de_perfil(r#"{"data":{"mutualFriends":1}}"#)).await;
        assert_eq!(obter_perfil("u2".into()).await, Err(ErroDeAcesso::Servidor));
    }
}
