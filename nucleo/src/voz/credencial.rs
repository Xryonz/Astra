use reqwest::Method;
use serde::Deserialize;
use serde_json::json;

use super::chamada::{Busca, Credenciais};
use crate::acesso::{autenticada, ler_dados, pedido};
use crate::api::sessao::ErroDeAcesso;

#[derive(Clone, Debug, PartialEq)]
pub(crate) struct Credencial {
    pub url: String,
    pub token: String,
}

#[derive(Deserialize)]
struct CredencialRemota {
    url: String,
    token: String,
}

pub(crate) async fn obter_credencial(canal: String) -> Result<Credencial, ErroDeAcesso> {
    let corpo = json!({ "roomKind": "channel", "roomId": canal });
    let resposta = autenticada(|acesso| {
        pedido(Method::POST, "/api/voice/token")
            .bearer_auth(acesso)
            .json(&corpo)
    })
    .await?;
    let remota: CredencialRemota = ler_dados(resposta).await?;
    Ok(Credencial {
        url: remota.url,
        token: remota.token,
    })
}

pub(crate) struct CredenciaisDaApi;

impl Credenciais for CredenciaisDaApi {
    fn obter(&self, canal: &str) -> Busca {
        Box::pin(obter_credencial(canal.to_owned()))
    }
}

#[cfg(test)]
mod testes {
    use serde_json::Value;

    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const EMITIDA: &str = r#"{"data":{"token":"jwt-da-sala","url":"wss://sala.exemplo.test",
        "roomName":"channel:v1","identity":"u"}}"#;
    const SEM_URL: &str = r#"{"data":{"token":"jwt-da-sala","roomName":"channel:v1"}}"#;

    fn api_da_voz(corpo: &'static str) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("POST", "/api/voice/token", Some("velho")) => Resposta::com(200, corpo),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn credencial_emitida_traz_o_endereco_e_o_token_da_sala() {
        let (_serie, servidor) = preparar(api_da_voz(EMITIDA)).await;
        assert_eq!(
            obter_credencial("v1".into()).await,
            Ok(Credencial {
                url: "wss://sala.exemplo.test".into(),
                token: "jwt-da-sala".into()
            })
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        let corpo: Value = serde_json::from_str(&recebidos[0].corpo).unwrap();
        assert_eq!(corpo, json!({ "roomKind": "channel", "roomId": "v1" }));
    }

    #[tokio::test]
    async fn resposta_sem_o_endereco_da_sala_e_erro_do_servidor() {
        let (_serie, _servidor) = preparar(api_da_voz(SEM_URL)).await;
        assert_eq!(
            obter_credencial("v1".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[tokio::test]
    async fn canal_recusado_pelo_servidor_vira_erro() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(400, RECUSADO)).await;
        assert_eq!(
            obter_credencial("v1".into()).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
    }
}
