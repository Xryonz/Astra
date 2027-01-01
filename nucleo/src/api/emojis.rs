use reqwest::Method;
use serde::Deserialize;

use crate::acesso::{autenticada, identificador_valido, ler_dados, pedido};
use crate::api::anexos::endereco_da_imagem;
use crate::api::sessao::ErroDeAcesso;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Emoji {
    pub nome: String,
    pub imagem: String,
}

#[derive(Deserialize)]
struct EmojiRemoto {
    name: String,
    url: String,
}

impl EmojiRemoto {
    fn pronto(self) -> Option<Emoji> {
        Some(Emoji {
            imagem: endereco_da_imagem(Some(self.url))?,
            nome: self.name,
        })
    }
}

pub async fn listar_emojis(constelacao: String) -> Result<Vec<Emoji>, ErroDeAcesso> {
    if !identificador_valido(&constelacao) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("/api/servers/{constelacao}/emojis");
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let remotos: Vec<EmojiRemoto> = ler_dados(resposta).await?;
    Ok(remotos
        .into_iter()
        .filter_map(EmojiRemoto::pronto)
        .collect())
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const EMOJIS: &str = r#"{"data":[
        {"id":"e1","serverId":"s1","name":"aceno","url":"/uploads/aceno.webp","uploaderId":"u"},
        {"id":"e2","serverId":"s1","name":"cafe","url":"https://cdn.exemplo/cafe.webp"},
        {"id":"e3","serverId":"s1","name":"torta","url":"//cdn.exemplo/torta.webp"}
    ]}"#;

    fn api_de_emojis(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", "/api/servers/s1/emojis", Some("velho")) => Resposta::com(200, EMOJIS),
            ("GET", "/api/servers/alheia/emojis", Some("velho")) => {
                Resposta::com(403, r#"{"error":"Acesso negado"}"#)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn a_lista_resolve_o_endereco_e_descarta_o_que_nao_e_do_servidor_nem_http() {
        let (_serie, servidor) = preparar(api_de_emojis).await;
        let emojis = listar_emojis("s1".into()).await.expect("lista");
        assert_eq!(
            emojis,
            [
                Emoji {
                    nome: "aceno".into(),
                    imagem: format!("{}/uploads/aceno.webp", servidor.endereco),
                },
                Emoji {
                    nome: "cafe".into(),
                    imagem: "https://cdn.exemplo/cafe.webp".into(),
                },
            ]
        );
    }

    #[tokio::test]
    async fn recusa_do_servidor_e_identificador_torto_viram_erro() {
        let (_serie, _servidor) = preparar(api_de_emojis).await;
        assert_eq!(
            listar_emojis("alheia".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(
            listar_emojis("s1/../x".into()).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
    }
}
