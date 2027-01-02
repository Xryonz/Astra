use std::collections::HashMap;

use reqwest::Method;
use serde::Deserialize;
use serde_json::Value;

use crate::acesso::{autenticada, erro_do_status, ler_dados, pedido};
use crate::api::ao_vivo::{MensagemAoVivo, TipoDeAviso};
use crate::api::mensagens::{base_do_canal, Mensagem};
use crate::api::sessao::ErroDeAcesso;
use crate::api::sussurros::base_da_conversa;

pub(super) const EVENTO: &str = "channel_activity";

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct AtividadeRemota {
    channel_id: String,
    author_name: Option<String>,
    preview: Option<String>,
}

#[derive(Deserialize)]
struct LeituraRemota {
    mine: Option<String>,
}

pub(super) fn aviso(dados: Value) -> Option<MensagemAoVivo> {
    let remota = serde_json::from_value::<AtividadeRemota>(dados).ok()?;
    Some(MensagemAoVivo {
        canal: remota.channel_id,
        tipo: TipoDeAviso::Atividade,
        mensagem: Mensagem {
            autor: remota.author_name.unwrap_or_default(),
            conteudo: remota.preview.unwrap_or_default(),
            ..Mensagem::default()
        },
    })
}

pub async fn nao_lidas_dos_canais() -> Result<HashMap<String, u32>, ErroDeAcesso> {
    let resposta =
        autenticada(|acesso| pedido(Method::GET, "/api/reads/channels/counts").bearer_auth(acesso))
            .await?;
    ler_dados(resposta).await
}

pub(super) async fn lidas_dos_sussurros() -> Result<HashMap<String, String>, ErroDeAcesso> {
    let resposta =
        autenticada(|acesso| pedido(Method::GET, "/api/reads/dm").bearer_auth(acesso)).await?;
    let leituras: HashMap<String, LeituraRemota> = ler_dados(resposta).await?;
    Ok(leituras
        .into_iter()
        .filter_map(|(conversa, leitura)| Some((conversa, leitura.mine?)))
        .collect())
}

async fn marcar_como_lido(base: String) -> Result<(), ErroDeAcesso> {
    let caminho = format!("{base}/read");
    let resposta = autenticada(|acesso| pedido(Method::POST, &caminho).bearer_auth(acesso)).await?;
    match resposta.status() {
        status if status.is_success() => Ok(()),
        status => Err(erro_do_status(status)),
    }
}

pub async fn marcar_canal_lido(canal: String) -> Result<(), ErroDeAcesso> {
    marcar_como_lido(base_do_canal(&canal)?).await
}

pub async fn marcar_sussurro_lido(conversa: String) -> Result<(), ErroDeAcesso> {
    marcar_como_lido(base_da_conversa(&conversa)?).await
}

#[cfg(test)]
mod testes {
    use serde_json::json;

    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    fn api_de_leituras(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", "/api/reads/channels/counts", Some("velho")) => {
                Resposta::com(200, r#"{"data":{"c1":3,"c2":120}}"#)
            }
            ("GET", "/api/reads/dm", Some("velho")) => Resposta::com(
                200,
                r#"{"data":{"d1":{"mine":"2026-12-14T09:00:00.000Z","other":null},
                    "d2":{"mine":null,"other":"2026-12-14T09:00:00.000Z"}}}"#,
            ),
            ("POST", "/api/channels/c1/read", Some("velho"))
            | ("POST", "/api/dm/d1/read", Some("velho")) => Resposta::com(200, r#"{"data":{}}"#),
            ("POST", "/api/channels/fora/read", Some("velho")) => {
                Resposta::com(403, r#"{"error":"Acesso negado"}"#)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[test]
    fn a_atividade_de_outro_canal_leva_o_canal_o_autor_e_o_trecho() {
        let aviso_lido = aviso(json!({ "channelId": "c7", "authorName": "Lia", "preview": "oi" }));
        assert_eq!(
            aviso_lido,
            Some(MensagemAoVivo {
                canal: "c7".into(),
                tipo: TipoDeAviso::Atividade,
                mensagem: Mensagem {
                    autor: "Lia".into(),
                    conteudo: "oi".into(),
                    ..Mensagem::default()
                },
            })
        );
        assert_eq!(aviso(json!({ "preview": "sem canal" })), None);
    }

    #[tokio::test]
    async fn contagens_dos_canais_e_so_as_leituras_minhas_das_diretas() {
        let (_serie, _servidor) = preparar(api_de_leituras).await;
        assert_eq!(
            nao_lidas_dos_canais().await,
            Ok(HashMap::from([("c1".into(), 3), ("c2".into(), 120)]))
        );
        assert_eq!(
            lidas_dos_sussurros().await,
            Ok(HashMap::from([(
                "d1".into(),
                "2026-12-14T09:00:00.000Z".into()
            )]))
        );
    }

    #[tokio::test]
    async fn marcar_como_lido_vai_em_post_na_rota_do_canal_e_na_da_conversa() {
        let (_serie, servidor) = preparar(api_de_leituras).await;
        assert_eq!(marcar_canal_lido("c1".into()).await, Ok(()));
        assert_eq!(marcar_sussurro_lido("d1".into()).await, Ok(()));
        assert_eq!(servidor.quantos("POST", "/api/channels/c1/read"), 1);
        assert_eq!(servidor.quantos("POST", "/api/dm/d1/read"), 1);
        assert_eq!(
            marcar_canal_lido("fora".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[tokio::test]
    async fn identificador_invalido_nunca_marca_nada() {
        let (_serie, servidor) = preparar(api_de_leituras).await;
        for id in ["", "c1/../x", "c 1", "c1?x=1"] {
            assert_eq!(
                marcar_canal_lido(id.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{id:?}"
            );
            assert_eq!(
                marcar_sussurro_lido(id.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{id:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }
}
