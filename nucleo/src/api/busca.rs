use reqwest::{Method, Url};
use serde::Deserialize;

use crate::acesso::{autenticada, ler_dados, pedido};
use crate::api::anexos::endereco_da_imagem;
use crate::api::sessao::{nome_para_exibir, ErroDeAcesso};

const MINIMO_DE_UNIDADES: usize = 2;
const MAXIMO_DE_UNIDADES: usize = 100;
const BASE_PARA_CODIFICAR: &str = "http://busca.invalida/api/search";

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ResultadoDeBusca {
    pub mensagem: String,
    pub canal: String,
    pub nome_do_canal: String,
    pub constelacao: String,
    pub nome_da_constelacao: String,
    pub autor: String,
    pub avatar: Option<String>,
    pub conteudo: String,
    pub criada_em: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct AutorDoAcerto {
    username: String,
    display_name: Option<String>,
    avatar_url: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct AcertoRemoto {
    id: String,
    content: String,
    channel_id: String,
    created_at: String,
    channel_name: String,
    server_id: String,
    server_name: String,
    author: AutorDoAcerto,
}

#[derive(Deserialize)]
struct BuscaRemota {
    messages: Vec<AcertoRemoto>,
}

impl From<AcertoRemoto> for ResultadoDeBusca {
    fn from(acerto: AcertoRemoto) -> Self {
        Self {
            mensagem: acerto.id,
            canal: acerto.channel_id,
            nome_do_canal: acerto.channel_name,
            constelacao: acerto.server_id,
            nome_da_constelacao: acerto.server_name,
            autor: nome_para_exibir(acerto.author.display_name, &acerto.author.username),
            avatar: endereco_da_imagem(acerto.author.avatar_url),
            conteudo: acerto.content,
            criada_em: acerto.created_at,
        }
    }
}

fn caminho_da_busca(termo: &str) -> Result<String, ErroDeAcesso> {
    let endereco =
        Url::parse_with_params(BASE_PARA_CODIFICAR, [("q", termo), ("scope", "messages")])
            .map_err(|_| ErroDeAcesso::DadosInvalidos)?;
    Ok(format!(
        "{}?{}",
        endereco.path(),
        endereco.query().unwrap_or_default()
    ))
}

pub async fn buscar_mensagens(termo: String) -> Result<Vec<ResultadoDeBusca>, ErroDeAcesso> {
    let termo = termo.trim();
    let unidades = termo.encode_utf16().count();
    if unidades < MINIMO_DE_UNIDADES {
        return Ok(Vec::new());
    }
    if unidades > MAXIMO_DE_UNIDADES {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = caminho_da_busca(termo)?;
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let busca: BuscaRemota = ler_dados(resposta).await?;
    Ok(busca
        .messages
        .into_iter()
        .map(ResultadoDeBusca::from)
        .collect())
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const ACHADOS: &str = r#"{"data":{"messages":[
        {"id":"m1","content":"tomar um café agora","channelId":"c1","createdAt":"2026-12-20T10:00:00.000Z",
         "channelName":"geral","serverId":"s1","serverName":"Órbita","serverIcon":null,
         "author":{"id":"u2","username":"ana","displayName":"Ana Souza","avatarUrl":"/uploads/ana.webp"}},
        {"id":"m2","content":"o café acabou","channelId":"c2","createdAt":"2026-12-19T09:30:00.000Z",
         "channelName":"prosa","serverId":"s2","serverName":"Sala","serverIcon":null,
         "author":{"id":"u3","username":"beto","displayName":null,"avatarUrl":null}}
    ],"channels":[{"id":"c9","name":"café","type":"text","serverId":"s1","serverName":"Órbita"}],
    "users":[],"servers":[]}}"#;

    fn api_de_busca(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", "/api/search?q=caf%C3%A9&scope=messages", Some("velho")) => {
                Resposta::com(200, ACHADOS)
            }
            ("GET", "/api/search?q=sem+achado&scope=messages", Some("velho")) => Resposta::com(
                200,
                r#"{"data":{"messages":[],"channels":[],"users":[],"servers":[]}}"#,
            ),
            ("GET", "/api/search?q=100%25_%26%3Dx&scope=messages", Some("velho")) => {
                Resposta::com(200, ACHADOS)
            }
            ("GET", "/api/search?q=quebrou&scope=messages", Some("velho")) => {
                Resposta::com(500, r#"{"error":"x"}"#)
            }
            ("GET", "/api/search?q=torto&scope=messages", Some("velho")) => {
                Resposta::com(200, r#"{"data":{"channels":[]}}"#)
            }
            ("GET", caminho, Some("velho")) if caminho.starts_with("/api/search?") => {
                Resposta::com(
                    200,
                    r#"{"data":{"messages":[],"channels":[],"users":[],"servers":[]}}"#,
                )
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn os_achados_viram_resultados_na_ordem_da_api_com_nome_e_foto_das_listas() {
        let (_serie, servidor) = preparar(api_de_busca).await;
        assert_eq!(
            buscar_mensagens("café".into()).await,
            Ok(vec![
                ResultadoDeBusca {
                    mensagem: "m1".into(),
                    canal: "c1".into(),
                    nome_do_canal: "geral".into(),
                    constelacao: "s1".into(),
                    nome_da_constelacao: "Órbita".into(),
                    autor: "Ana Souza".into(),
                    avatar: Some(format!("{}/uploads/ana.webp", servidor.endereco)),
                    conteudo: "tomar um café agora".into(),
                    criada_em: "2026-12-20T10:00:00.000Z".into(),
                },
                ResultadoDeBusca {
                    mensagem: "m2".into(),
                    canal: "c2".into(),
                    nome_do_canal: "prosa".into(),
                    constelacao: "s2".into(),
                    nome_da_constelacao: "Sala".into(),
                    autor: "beto".into(),
                    avatar: None,
                    conteudo: "o café acabou".into(),
                    criada_em: "2026-12-19T09:30:00.000Z".into(),
                },
            ])
        );
    }

    #[tokio::test]
    async fn so_pede_mensagens_e_vai_com_o_acesso() {
        let (_serie, servidor) = preparar(api_de_busca).await;
        buscar_mensagens("café".into()).await.unwrap();
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].portador()),
            ("GET", Some("velho"))
        );
    }

    #[tokio::test]
    async fn o_termo_vai_codificado_e_sem_os_espacos_das_pontas() {
        let (_serie, servidor) = preparar(api_de_busca).await;
        assert_eq!(
            buscar_mensagens("  sem achado ".into()).await,
            Ok(Vec::new())
        );
        assert_eq!(
            buscar_mensagens("100%_&=x".into())
                .await
                .map(|achados| achados.len()),
            Ok(2)
        );
        let caminhos: Vec<String> = servidor
            .recebidos()
            .into_iter()
            .map(|recebido| recebido.caminho)
            .collect();
        assert_eq!(
            caminhos,
            [
                "/api/search?q=sem+achado&scope=messages",
                "/api/search?q=100%25_%26%3Dx&scope=messages"
            ]
        );
    }

    #[tokio::test]
    async fn termo_curto_demais_nao_vai_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_busca).await;
        assert_eq!(buscar_mensagens(" a ".into()).await, Ok(Vec::new()));
        assert_eq!(buscar_mensagens("   ".into()).await, Ok(Vec::new()));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn um_emoji_vale_duas_unidades_como_no_servidor() {
        let (_serie, servidor) = preparar(api_de_busca).await;
        assert_eq!(buscar_mensagens("🎉".into()).await, Ok(Vec::new()));
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn termo_grande_demais_e_recusado_sem_ir_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_busca).await;
        assert_eq!(
            buscar_mensagens("a".repeat(101)).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert!(servidor.recebidos().is_empty());
        assert_eq!(buscar_mensagens("a".repeat(100)).await, Ok(Vec::new()));
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn falha_do_servidor_e_resposta_torta_viram_erro_de_servidor() {
        let (_serie, _servidor) = preparar(api_de_busca).await;
        assert_eq!(
            buscar_mensagens("quebrou".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(
            buscar_mensagens("torto".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }
}
