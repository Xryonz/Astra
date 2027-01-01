use reqwest::{Method, Url};
use serde::Deserialize;

use crate::acesso::{autenticada, ler_dados, pedido};
use crate::api::anexos::endereco_da_imagem;
use crate::api::mensagens::{listar_mensagens, PaginaDeMensagens};
use crate::api::sessao::{nome_para_exibir, ErroDeAcesso};

const MINIMO_DE_UNIDADES: usize = 2;
const MAXIMO_DE_UNIDADES: usize = 100;
const BASE_PARA_CODIFICAR: &str = "http://busca.invalida/api/search";
pub const PAGINAS_NO_MAXIMO: usize = 20;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Alcance {
    Tudo,
    Pessoas,
    Mensagens,
}

impl Alcance {
    fn no_servidor(self) -> &'static str {
        match self {
            Self::Tudo => "all",
            Self::Pessoas => "users",
            Self::Mensagens => "messages",
        }
    }
}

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

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PessoaAchada {
    pub id: String,
    pub nome: String,
    pub usuario: String,
    pub avatar: Option<String>,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Achados {
    pub pessoas: Vec<PessoaAchada>,
    pub mensagens: Vec<ResultadoDeBusca>,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Procura {
    Achada(PaginaDeMensagens),
    Sumiu,
    Longe,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PessoaRemota {
    id: String,
    username: String,
    display_name: Option<String>,
    avatar_url: Option<String>,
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
    users: Vec<PessoaRemota>,
}

impl From<PessoaRemota> for PessoaAchada {
    fn from(pessoa: PessoaRemota) -> Self {
        Self {
            id: pessoa.id,
            nome: nome_para_exibir(pessoa.display_name, &pessoa.username),
            usuario: pessoa.username,
            avatar: endereco_da_imagem(pessoa.avatar_url),
        }
    }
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

fn caminho_da_busca(termo: &str, alcance: Alcance) -> Result<String, ErroDeAcesso> {
    let endereco = Url::parse_with_params(
        BASE_PARA_CODIFICAR,
        [("q", termo), ("scope", alcance.no_servidor())],
    )
    .map_err(|_| ErroDeAcesso::DadosInvalidos)?;
    Ok(format!(
        "{}?{}",
        endereco.path(),
        endereco.query().unwrap_or_default()
    ))
}

pub async fn buscar(termo: String, alcance: Alcance) -> Result<Achados, ErroDeAcesso> {
    let termo = termo.trim();
    let unidades = termo.encode_utf16().count();
    if unidades < MINIMO_DE_UNIDADES {
        return Ok(Achados::default());
    }
    if unidades > MAXIMO_DE_UNIDADES {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = caminho_da_busca(termo, alcance)?;
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let busca: BuscaRemota = ler_dados(resposta).await?;
    Ok(Achados {
        pessoas: busca.users.into_iter().map(PessoaAchada::from).collect(),
        mensagens: busca
            .messages
            .into_iter()
            .map(ResultadoDeBusca::from)
            .collect(),
    })
}

pub async fn procurar_no_historico(
    canal: String,
    alvo: String,
    criada_em: String,
) -> Result<Procura, ErroDeAcesso> {
    let mut lidas = Vec::new();
    let mut antes = None;
    for _ in 0..PAGINAS_NO_MAXIMO {
        let mut pagina = listar_mensagens(canal.clone(), antes).await?;
        let achou = pagina.mensagens.iter().any(|mensagem| mensagem.id == alvo);
        let passou = pagina
            .mensagens
            .first()
            .is_some_and(|mensagem| mensagem.criada_em < criada_em);
        pagina.mensagens.append(&mut lidas);
        if achou {
            return Ok(Procura::Achada(pagina));
        }
        if passou || pagina.proxima.is_none() {
            return Ok(Procura::Sumiu);
        }
        lidas = pagina.mensagens;
        antes = pagina.proxima;
    }
    Ok(Procura::Longe)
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
    "users":[{"id":"u2","username":"ana","displayName":"Ana Souza","avatarUrl":"/uploads/ana.webp"},
             {"id":"u4","username":"cafeina","displayName":null,"avatarUrl":null}],"servers":[]}}"#;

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

    async fn mensagens_achadas(termo: String) -> Result<Vec<ResultadoDeBusca>, ErroDeAcesso> {
        buscar(termo, Alcance::Mensagens)
            .await
            .map(|achados| achados.mensagens)
    }

    #[tokio::test]
    async fn os_achados_viram_resultados_na_ordem_da_api_com_nome_e_foto_das_listas() {
        let (_serie, servidor) = preparar(api_de_busca).await;
        assert_eq!(
            mensagens_achadas("café".into()).await,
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
        mensagens_achadas("café".into()).await.unwrap();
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
            mensagens_achadas("  sem achado ".into()).await,
            Ok(Vec::new())
        );
        assert_eq!(
            mensagens_achadas("100%_&=x".into())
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
        assert_eq!(mensagens_achadas(" a ".into()).await, Ok(Vec::new()));
        assert_eq!(mensagens_achadas("   ".into()).await, Ok(Vec::new()));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn um_emoji_vale_duas_unidades_como_no_servidor() {
        let (_serie, servidor) = preparar(api_de_busca).await;
        assert_eq!(mensagens_achadas("🎉".into()).await, Ok(Vec::new()));
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn termo_grande_demais_e_recusado_sem_ir_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_busca).await;
        assert_eq!(
            mensagens_achadas("a".repeat(101)).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert!(servidor.recebidos().is_empty());
        assert_eq!(mensagens_achadas("a".repeat(100)).await, Ok(Vec::new()));
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn cada_alcance_pede_o_escopo_dele_e_as_pessoas_vem_com_nome_para_exibir() {
        let (_serie, servidor) = preparar(api_de_busca).await;
        for alcance in [Alcance::Tudo, Alcance::Pessoas] {
            buscar("café".into(), alcance).await.unwrap();
        }
        let caminhos: Vec<String> = servidor
            .recebidos()
            .into_iter()
            .map(|recebido| recebido.caminho)
            .collect();
        assert_eq!(
            caminhos,
            [
                "/api/search?q=caf%C3%A9&scope=all",
                "/api/search?q=caf%C3%A9&scope=users"
            ]
        );
        let pessoas = buscar("café".into(), Alcance::Mensagens)
            .await
            .unwrap()
            .pessoas;
        let nomes: Vec<(&str, &str)> = pessoas
            .iter()
            .map(|pessoa| (pessoa.nome.as_str(), pessoa.usuario.as_str()))
            .collect();
        assert_eq!(nomes, [("Ana Souza", "ana"), ("cafeina", "cafeina")]);
    }

    fn pagina(ids_e_horas: &[(&str, u8)], cursor: Option<&str>) -> Resposta {
        let itens: Vec<String> = ids_e_horas
            .iter()
            .map(|(id, hora)| {
                format!(
                    r#"{{"id":"{id}","content":"x","createdAt":"2026-12-01T{hora:02}:00:00.000Z",
                    "author":{{"id":"u1","username":"ana","displayName":null,"avatarUrl":null}}}}"#
                )
            })
            .collect();
        let proximo = cursor.map_or("null".into(), |cursor| format!(r#""{cursor}""#));
        Resposta::com(
            200,
            &format!(
                r#"{{"data":{{"items":[{}],"nextCursor":{proximo}}}}}"#,
                itens.join(",")
            ),
        )
    }

    fn historico(recebido: &Recebido) -> Resposta {
        match recebido.caminho.as_str() {
            "/api/channels/ch1/messages?limit=50" => pagina(&[("m3", 10), ("m4", 11)], Some("a")),
            "/api/channels/ch1/messages?limit=50&cursor=a" => {
                pagina(&[("m1", 8), ("m2", 9)], Some("b"))
            }
            "/api/channels/ch1/messages?limit=50&cursor=b" => pagina(&[("m0", 7)], None),
            "/api/channels/sem-fim/messages?limit=50" => pagina(&[("n1", 12)], Some("a")),
            caminho if caminho.starts_with("/api/channels/sem-fim/") => {
                pagina(&[("n1", 12)], Some("a"))
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    async fn procurar(canal: &str, alvo: &str, hora: u8) -> Procura {
        procurar_no_historico(
            canal.into(),
            alvo.into(),
            format!("2026-12-01T{hora:02}:00:00.000Z"),
        )
        .await
        .unwrap()
    }

    #[tokio::test]
    async fn a_procura_volta_paginas_ate_achar_e_entrega_tudo_em_ordem() {
        let (_serie, servidor) = preparar(historico).await;
        let Procura::Achada(achada) = procurar("ch1", "m2", 9).await else {
            panic!("devia achar");
        };
        let ids: Vec<&str> = achada.mensagens.iter().map(|m| m.id.as_str()).collect();
        assert_eq!(ids, ["m1", "m2", "m3", "m4"]);
        assert_eq!(achada.proxima.as_deref(), Some("b"));
        assert_eq!(servidor.recebidos().len(), 2);
    }

    #[tokio::test]
    async fn mensagem_apagada_para_a_procura_ao_passar_da_data_dela() {
        let (_serie, servidor) = preparar(historico).await;
        assert_eq!(procurar("ch1", "apagada", 9).await, Procura::Sumiu);
        assert_eq!(servidor.recebidos().len(), 2);
        assert_eq!(procurar("ch1", "apagada", 1).await, Procura::Sumiu);
        assert_eq!(servidor.recebidos().len(), 5);
    }

    #[tokio::test]
    async fn a_procura_desiste_no_teto_de_paginas() {
        let (_serie, servidor) = preparar(historico).await;
        assert_eq!(procurar("sem-fim", "velha", 1).await, Procura::Longe);
        assert_eq!(servidor.recebidos().len(), PAGINAS_NO_MAXIMO);
    }

    #[tokio::test]
    async fn falha_do_servidor_e_resposta_torta_viram_erro_de_servidor() {
        let (_serie, _servidor) = preparar(api_de_busca).await;
        assert_eq!(
            mensagens_achadas("quebrou".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(
            mensagens_achadas("torto".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }
}
