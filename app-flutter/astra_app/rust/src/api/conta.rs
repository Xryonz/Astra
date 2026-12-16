use reqwest::Method;
use serde::Deserialize;

use crate::acesso::{autenticada, ler_dados, pedido};
use crate::api::sessao::ErroDeAcesso;

#[derive(Clone, Debug, PartialEq)]
pub struct DadosDaConta {
    pub usuario: String,
    pub email: String,
    pub email_verificado: bool,
    pub criado_em: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ContaRemota {
    username: String,
    email: String,
    email_verified_at: Option<String>,
    created_at: String,
}

#[derive(Deserialize)]
struct RespostaDaConta {
    user: ContaRemota,
}

impl From<ContaRemota> for DadosDaConta {
    fn from(remota: ContaRemota) -> Self {
        Self {
            usuario: remota.username,
            email: remota.email,
            email_verificado: remota.email_verified_at.is_some(),
            criado_em: remota.created_at,
        }
    }
}

pub async fn obter_conta() -> Result<DadosDaConta, ErroDeAcesso> {
    let resposta =
        autenticada(|acesso| pedido(Method::GET, "/api/auth/me").bearer_auth(acesso)).await?;
    let conta: RespostaDaConta = ler_dados(resposta).await?;
    Ok(conta.user.into())
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const CONTA_CONFERIDA: &str = r#"{"data":{"user":{"id":"u","email":"ana@exemplo.test",
        "username":"ana","displayName":"Ana Souza","emailVerifiedAt":"2026-04-02T10:00:00.000Z",
        "createdAt":"2026-03-15T12:00:00.000Z","hasPassword":true,"effectiveStatus":"ONLINE"}}}"#;

    const CONTA_NAO_CONFERIDA: &str = r#"{"data":{"user":{"id":"u","email":"ana@exemplo.test",
        "username":"ana","emailVerifiedAt":null,"createdAt":"2026-03-15T12:00:00.000Z",
        "hasPassword":false}}}"#;

    fn api_da_conta(corpo: &'static str) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/auth/me", Some("velho")) => Resposta::com(200, corpo),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn conta_conferida_traz_usuario_email_e_data_de_criacao() {
        let (_serie, servidor) = preparar(api_da_conta(CONTA_CONFERIDA)).await;
        let esperada = DadosDaConta {
            usuario: "ana".into(),
            email: "ana@exemplo.test".into(),
            email_verificado: true,
            criado_em: "2026-03-15T12:00:00.000Z".into(),
        };
        assert_eq!(obter_conta().await, Ok(esperada));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("GET", "/api/auth/me")
        );
    }

    #[tokio::test]
    async fn email_sem_conferencia_vira_nao_verificado() {
        let (_serie, _servidor) = preparar(api_da_conta(CONTA_NAO_CONFERIDA)).await;
        let conta = obter_conta().await.expect("a conta deveria carregar");
        assert!(!conta.email_verificado);
    }

    #[tokio::test]
    async fn acesso_vencido_renova_e_repete_o_pedido() {
        let (_serie, servidor) = preparar(|recebido| {
            match (
                recebido.metodo.as_str(),
                recebido.caminho.as_str(),
                recebido.portador(),
            ) {
                ("GET", "/api/auth/me", Some("novo")) => Resposta::com(200, CONTA_CONFERIDA),
                ("POST", "/api/auth/refresh", Some("renovacao-velha")) => {
                    Resposta::com(200, RENOVADOS)
                }
                _ => Resposta::com(401, RECUSADO),
            }
        })
        .await;
        assert!(obter_conta().await.is_ok());
        assert_eq!(servidor.recebidos().len(), 3);
    }

    #[tokio::test]
    async fn resposta_sem_o_email_vira_erro_do_servidor() {
        let sem_email = r#"{"data":{"user":{"id":"u","username":"ana",
            "createdAt":"2026-03-15T12:00:00.000Z"}}}"#;
        let (_serie, _servidor) = preparar(api_da_conta(sem_email)).await;
        assert_eq!(obter_conta().await, Err(ErroDeAcesso::Servidor));
    }

    #[tokio::test]
    async fn falha_do_servidor_chega_como_erro_do_servidor() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(500, r#"{"error":"falhou"}"#)).await;
        assert_eq!(obter_conta().await, Err(ErroDeAcesso::Servidor));
    }
}
