use reqwest::{Method, StatusCode};
use serde::Deserialize;
use serde_json::Value;

use crate::acesso::{autenticada, erro_do_status, identificador_valido, ler_dados, pedido};
use crate::api::ao_vivo::{MensagemAoVivo, TipoDeAviso};
use crate::api::mensagens::{Mensagem, MensagemRemota};
use crate::api::sessao::ErroDeAcesso;

pub(super) const EVENTO: &str = "message_pinned";

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct FixacaoRemota {
    channel_id: String,
    message_id: String,
    pinned: bool,
}

pub(super) fn aviso(dados: Value) -> Option<MensagemAoVivo> {
    let remota = serde_json::from_value::<FixacaoRemota>(dados).ok()?;
    Some(MensagemAoVivo {
        canal: remota.channel_id,
        tipo: TipoDeAviso::Fixacao,
        mensagem: Mensagem {
            id: remota.message_id,
            fixada: remota.pinned,
            ..Mensagem::default()
        },
    })
}

fn erro_da_fixacao(status: StatusCode) -> ErroDeAcesso {
    match status {
        StatusCode::FORBIDDEN => ErroDeAcesso::Recusado,
        outro => erro_do_status(outro),
    }
}

async fn alterar_fixacao(
    metodo: Method,
    canal: String,
    mensagem: String,
) -> Result<(), ErroDeAcesso> {
    if !identificador_valido(&canal) || !identificador_valido(&mensagem) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("/api/channels/{canal}/messages/{mensagem}/pin");
    let resposta =
        autenticada(|acesso| pedido(metodo.clone(), &caminho).bearer_auth(acesso)).await?;
    match resposta.status() {
        status if status.is_success() => Ok(()),
        status => Err(erro_da_fixacao(status)),
    }
}

pub async fn fixar_mensagem(canal: String, mensagem: String) -> Result<(), ErroDeAcesso> {
    alterar_fixacao(Method::POST, canal, mensagem).await
}

pub async fn desafixar_mensagem(canal: String, mensagem: String) -> Result<(), ErroDeAcesso> {
    alterar_fixacao(Method::DELETE, canal, mensagem).await
}

pub async fn listar_fixadas(canal: String) -> Result<Vec<Mensagem>, ErroDeAcesso> {
    if !identificador_valido(&canal) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("/api/channels/{canal}/messages/pinned");
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let fixadas: Vec<MensagemRemota> = ler_dados(resposta).await?;
    Ok(fixadas.into_iter().map(Mensagem::from).collect())
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const FIXADAS: &str = r#"{"data":[
        {"id":"m2","content":"regra da casa","authorId":"u1","channelId":"c1","pinned":true,
         "edited":true,"createdAt":"2026-12-20T10:00:00.000Z","mentions":[],
         "author":{"id":"u1","username":"ana","displayName":"Ana Souza","avatarUrl":"/uploads/ana.webp","displayFont":null}},
        {"id":"m1","content":"bem-vindos","authorId":"u2","channelId":"c1","pinned":true,
         "createdAt":"2026-12-19T09:30:00.000Z","mentions":[],
         "author":{"id":"u2","username":"beto","displayName":null,"avatarUrl":null,"displayFont":null}}
    ]}"#;

    fn api_de_fixadas(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", "/api/channels/c1/messages/pinned", Some("velho")) => {
                Resposta::com(200, FIXADAS)
            }
            ("GET", "/api/channels/vazio/messages/pinned", Some("velho")) => {
                Resposta::com(200, r#"{"data":[]}"#)
            }
            ("GET", "/api/channels/torto/messages/pinned", Some("velho")) => {
                Resposta::com(200, r#"{"data":{"items":[]}}"#)
            }
            ("POST", "/api/channels/c1/messages/m1/pin", Some("velho")) => {
                Resposta::com(200, r#"{"data":{"messageId":"m1","pinned":true}}"#)
            }
            ("DELETE", "/api/channels/c1/messages/m1/pin", Some("velho")) => {
                Resposta::com(200, r#"{"data":{"messageId":"m1","pinned":false}}"#)
            }
            ("POST" | "DELETE", "/api/channels/c1/messages/sem-permissao/pin", Some("velho")) => {
                Resposta::com(403, r#"{"error":"Sem permissão"}"#)
            }
            ("POST" | "DELETE", "/api/channels/c1/messages/sumiu/pin", Some("velho")) => {
                Resposta::com(404, r#"{"error":"Mensagem não encontrada"}"#)
            }
            ("POST", "/api/channels/c1/messages/limite/pin", Some("velho")) => {
                Resposta::com(429, r#"{"error":"x"}"#)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn as_fixadas_chegam_na_ordem_do_servidor_com_nome_foto_e_marca_de_fixada() {
        let (_serie, servidor) = preparar(api_de_fixadas).await;
        let fixadas = listar_fixadas("c1".into()).await.expect("fixadas");
        let resumo: Vec<_> = fixadas
            .iter()
            .map(|m| (m.id.as_str(), m.autor.as_str(), m.fixada, m.editada))
            .collect();
        assert_eq!(
            resumo,
            [("m2", "Ana Souza", true, true), ("m1", "beto", true, false)]
        );
        assert_eq!(
            fixadas[0].avatar,
            Some(format!("{}/uploads/ana.webp", servidor.endereco))
        );
        assert_eq!(fixadas[1].avatar, None);
    }

    #[tokio::test]
    async fn canal_sem_fixadas_devolve_lista_vazia() {
        let (_serie, _servidor) = preparar(api_de_fixadas).await;
        assert_eq!(listar_fixadas("vazio".into()).await, Ok(vec![]));
    }

    #[tokio::test]
    async fn resposta_fora_do_formato_vira_erro_do_servidor() {
        let (_serie, _servidor) = preparar(api_de_fixadas).await;
        assert_eq!(
            listar_fixadas("torto".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[tokio::test]
    async fn fixar_e_desafixar_usam_o_metodo_certo_no_mesmo_caminho() {
        let (_serie, servidor) = preparar(api_de_fixadas).await;
        assert_eq!(fixar_mensagem("c1".into(), "m1".into()).await, Ok(()));
        assert_eq!(desafixar_mensagem("c1".into(), "m1".into()).await, Ok(()));
        let pedidos: Vec<_> = servidor
            .recebidos()
            .into_iter()
            .map(|r| (r.metodo, r.caminho))
            .collect();
        assert_eq!(
            pedidos,
            [
                ("POST".into(), "/api/channels/c1/messages/m1/pin".into()),
                ("DELETE".into(), "/api/channels/c1/messages/m1/pin".into()),
            ]
        );
    }

    #[tokio::test]
    async fn sem_permissao_vira_recusado_nas_duas_direcoes() {
        let (_serie, _servidor) = preparar(api_de_fixadas).await;
        assert_eq!(
            fixar_mensagem("c1".into(), "sem-permissao".into()).await,
            Err(ErroDeAcesso::Recusado)
        );
        assert_eq!(
            desafixar_mensagem("c1".into(), "sem-permissao".into()).await,
            Err(ErroDeAcesso::Recusado)
        );
    }

    #[tokio::test]
    async fn mensagem_que_sumiu_e_excesso_de_pedidos_seguem_o_mapeamento_comum() {
        let (_serie, _servidor) = preparar(api_de_fixadas).await;
        assert_eq!(
            fixar_mensagem("c1".into(), "sumiu".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(
            fixar_mensagem("c1".into(), "limite".into()).await,
            Err(ErroDeAcesso::MuitasTentativas)
        );
    }

    #[tokio::test]
    async fn identificador_torto_e_recusado_antes_de_ir_a_rede() {
        let (_serie, servidor) = preparar(api_de_fixadas).await;
        for (canal, mensagem) in [("", "m1"), ("c1", ""), ("c1/../x", "m1"), ("c1", "m1?x=1")] {
            assert_eq!(
                fixar_mensagem(canal.into(), mensagem.into()).await,
                Err(ErroDeAcesso::DadosInvalidos)
            );
            assert_eq!(
                desafixar_mensagem(canal.into(), mensagem.into()).await,
                Err(ErroDeAcesso::DadosInvalidos)
            );
        }
        assert_eq!(
            listar_fixadas("c1/../x".into()).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert!(servidor.recebidos().is_empty());
    }
}
