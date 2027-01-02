use reqwest::{Method, Response, StatusCode};
use serde::de::DeserializeOwned;
use serde::Deserialize;
use serde_json::json;

use crate::acesso::{autenticada, endereco, enviar, identificador_valido, ler_dados, pedido};
use crate::api::anexos::endereco_da_imagem;
use crate::api::notificacao::limpo;
use crate::api::sessao::{motivo, ErroDeAcesso};

const MENOR_CODIGO: usize = 8;
const MAIOR_CODIGO: usize = 64;
const MAIOR_NOME: usize = 100;

#[derive(Debug, PartialEq)]
pub enum ErroDeConvite {
    Inexistente,
    JaParticipa,
    Recusado(String),
    Acesso(ErroDeAcesso),
}

impl From<ErroDeAcesso> for ErroDeConvite {
    fn from(erro: ErroDeAcesso) -> Self {
        Self::Acesso(erro)
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct Previa {
    pub id: String,
    pub codigo: String,
    pub nome: String,
    pub icone: Option<String>,
    pub membros: u32,
    pub privada: bool,
}

#[derive(Deserialize)]
struct ContagemDeMembros {
    members: u32,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PreviaRemota {
    id: String,
    name: String,
    icon_url: Option<String>,
    is_group: bool,
    #[serde(rename = "_count")]
    contagem: ContagemDeMembros,
}

#[derive(Deserialize)]
struct ConstelacaoCriada {
    id: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CodigoNovo {
    invite_code: String,
}

fn codigo_valido(codigo: &str) -> bool {
    (MENOR_CODIGO..=MAIOR_CODIGO).contains(&codigo.len()) && identificador_valido(codigo)
}

pub fn codigo_do_convite(colado: &str) -> Option<String> {
    let sem_consulta = colado.trim().split(['?', '#']).next().unwrap_or_default();
    let codigo = sem_consulta
        .trim_end_matches('/')
        .rsplit('/')
        .next()
        .unwrap_or_default();
    codigo_valido(codigo).then(|| codigo.to_owned())
}

pub fn link_do_convite(codigo: &str) -> String {
    endereco(&format!("/i/{codigo}"))
}

pub async fn ver_convite(codigo: String) -> Result<Previa, ErroDeConvite> {
    if !codigo_valido(&codigo) {
        return Err(ErroDeConvite::Inexistente);
    }
    let resposta = enviar(pedido(Method::GET, &format!("/api/invites/{codigo}"))).await?;
    let remota: PreviaRemota = aceitar(resposta).await?;
    Ok(Previa {
        id: remota.id,
        codigo,
        nome: limpo(&remota.name, MAIOR_NOME),
        icone: endereco_da_imagem(remota.icon_url),
        membros: remota.contagem.members,
        privada: remota.is_group,
    })
}

pub async fn entrar_por_convite(codigo: String) -> Result<String, ErroDeConvite> {
    if !codigo_valido(&codigo) {
        return Err(ErroDeConvite::Inexistente);
    }
    let caminho = format!("/api/invites/{codigo}/join");
    let resposta = autenticada(|acesso| pedido(Method::POST, &caminho).bearer_auth(acesso)).await?;
    let entrada: ConstelacaoCriada = aceitar(resposta).await?;
    Ok(entrada.id)
}

pub async fn criar_constelacao(nome: String) -> Result<String, ErroDeConvite> {
    let nome = nome.trim();
    if nome.is_empty() || nome.chars().count() > MAIOR_NOME {
        return Err(ErroDeAcesso::DadosInvalidos.into());
    }
    let corpo = json!({ "name": nome });
    let resposta = autenticada(|acesso| {
        pedido(Method::POST, "/api/servers")
            .bearer_auth(acesso)
            .json(&corpo)
    })
    .await?;
    let criada: ConstelacaoCriada = aceitar(resposta).await?;
    Ok(criada.id)
}

pub async fn gerar_novo_convite(constelacao: String) -> Result<String, ErroDeConvite> {
    if !identificador_valido(&constelacao) {
        return Err(ErroDeAcesso::DadosInvalidos.into());
    }
    let caminho = format!("/api/servers/{constelacao}/regenerate-invite");
    let resposta = autenticada(|acesso| pedido(Method::POST, &caminho).bearer_auth(acesso)).await?;
    let novo: CodigoNovo = aceitar(resposta).await?;
    Ok(novo.invite_code)
}

async fn aceitar<T: DeserializeOwned>(resposta: Response) -> Result<T, ErroDeConvite> {
    match resposta.status() {
        StatusCode::FORBIDDEN => Err(ErroDeConvite::Recusado(motivo(resposta).await)),
        StatusCode::NOT_FOUND => Err(ErroDeConvite::Inexistente),
        StatusCode::CONFLICT => Err(ErroDeConvite::JaParticipa),
        _ => Ok(ler_dados(resposta).await?),
    }
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const PREVIA: &str = r#"{"data":{"id":"s1","name":"Ór\u202Ebita","iconUrl":"data:image/png;base64,AAA",
        "bannerUrl":null,"isGroup":false,"inviteCode":"codigo-bom-1","_count":{"members":12}}}"#;

    fn api(recebido: &Recebido) -> Resposta {
        match (recebido.metodo.as_str(), recebido.caminho.as_str()) {
            ("GET", "/api/invites/codigo-bom-1") => Resposta::com(200, PREVIA),
            ("POST", "/api/invites/codigo-bom-1/join") => {
                Resposta::com(200, r#"{"data":{"id":"s1","channels":[]}}"#)
            }
            ("POST", "/api/invites/codigo-repetido/join") => {
                Resposta::com(409, r#"{"error":"Você já é membro deste servidor"}"#)
            }
            ("POST", "/api/invites/codigo-banido/join") => {
                Resposta::com(403, r#"{"error":"Você está banido deste servidor"}"#)
            }
            ("POST", "/api/servers") => Resposta::com(201, r#"{"data":{"id":"nova"}}"#),
            ("POST", "/api/servers/s1/regenerate-invite") => {
                Resposta::com(200, r#"{"data":{"inviteCode":"codigo-novo-2"}}"#)
            }
            _ => Resposta::com(404, r#"{"error":"Convite inválido ou expirado"}"#),
        }
    }

    #[test]
    fn o_codigo_sai_do_link_colado_e_o_resto_e_recusado() {
        for colado in [
            "abc12345xyz",
            "  https://astra.exemplo/i/abc12345xyz/  ",
            "https://astra.exemplo/i/abc12345xyz?de=alguem#topo",
            "astra://convite/abc12345xyz",
        ] {
            assert_eq!(
                codigo_do_convite(colado).as_deref(),
                Some("abc12345xyz"),
                "{colado}"
            );
        }
        for colado in [
            "",
            "curto",
            "https://astra.exemplo/i/..",
            "https://astra.exemplo/i/com espaço no meio",
            &"a".repeat(65),
        ] {
            assert_eq!(codigo_do_convite(colado), None, "{colado}");
        }
    }

    #[tokio::test]
    async fn a_previa_mostra_a_constelacao_sem_caracteres_que_invertem_o_texto() {
        let (_serie, _servidor) = preparar(api).await;
        let previa = ver_convite("codigo-bom-1".into()).await;
        assert_eq!(
            previa,
            Ok(Previa {
                id: "s1".into(),
                codigo: "codigo-bom-1".into(),
                nome: "Órbita".into(),
                icone: None,
                membros: 12,
                privada: false,
            })
        );
        assert_eq!(
            ver_convite("codigo-sumido".into()).await,
            Err(ErroDeConvite::Inexistente)
        );
    }

    #[tokio::test]
    async fn entrar_manda_o_pedido_com_a_credencial_e_explica_a_recusa() {
        let (_serie, servidor) = preparar(api).await;
        assert_eq!(
            entrar_por_convite("codigo-bom-1".into()).await,
            Ok("s1".into())
        );
        assert!(servidor.recebidos()[0].portador().is_some());
        assert_eq!(
            entrar_por_convite("codigo-repetido".into()).await,
            Err(ErroDeConvite::JaParticipa)
        );
        assert_eq!(
            entrar_por_convite("codigo-banido".into()).await,
            Err(ErroDeConvite::Recusado(
                "Você está banido deste servidor".into()
            ))
        );
        let antes = servidor.recebidos().len();
        assert_eq!(
            entrar_por_convite("../servers".into()).await,
            Err(ErroDeConvite::Inexistente)
        );
        assert_eq!(servidor.recebidos().len(), antes);
    }

    #[tokio::test]
    async fn criar_manda_so_o_nome_aparado_e_nome_vazio_nem_sai() {
        let (_serie, servidor) = preparar(api).await;
        assert_eq!(
            criar_constelacao("  Órbita  ".into()).await,
            Ok("nova".into())
        );
        assert_eq!(servidor.recebidos()[0].corpo, r#"{"name":"Órbita"}"#);
        for nome in ["   ".to_owned(), "a".repeat(101)] {
            assert_eq!(
                criar_constelacao(nome).await,
                Err(ErroDeConvite::Acesso(ErroDeAcesso::DadosInvalidos))
            );
        }
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn gerar_novo_convite_devolve_o_codigo_que_passa_a_valer() {
        let (_serie, servidor) = preparar(api).await;
        assert_eq!(
            gerar_novo_convite("s1".into()).await,
            Ok("codigo-novo-2".into())
        );
        assert_eq!(
            gerar_novo_convite("s1/../x".into()).await,
            Err(ErroDeConvite::Acesso(ErroDeAcesso::DadosInvalidos))
        );
        assert_eq!(servidor.recebidos().len(), 1);
    }
}
