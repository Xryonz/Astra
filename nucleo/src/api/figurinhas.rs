use reqwest::Method;
use serde::Deserialize;
use serde_json::{json, Value};

use crate::acesso::{autenticada, erro_do_status, identificador_valido, pedido};
use crate::api::anexos::endereco_da_imagem;
use crate::api::mensagens::{base_do_canal, enviar_so_o_anexo, Mensagem};
use crate::api::sessao::ErroDeAcesso;

const EXTENSAO_PADRAO: &str = "png";

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Figurinha {
    pub id: String,
    pub nome: String,
    pub url: String,
    pub imagem: String,
    pub largura: Option<u32>,
    pub altura: Option<u32>,
}

#[derive(Deserialize)]
struct FigurinhaRemota {
    id: String,
    name: String,
    url: String,
    width: Option<u32>,
    height: Option<u32>,
}

#[derive(Deserialize)]
struct FigurinhasRemotas {
    stickers: Vec<FigurinhaRemota>,
}

impl FigurinhaRemota {
    fn pronta(self) -> Option<Figurinha> {
        let imagem = endereco_da_imagem(Some(self.url.clone()))?;
        Some(Figurinha {
            id: self.id,
            nome: self.name,
            url: self.url,
            imagem,
            largura: self.width.filter(|medida| *medida > 0),
            altura: self.height.filter(|medida| *medida > 0),
        })
    }
}

fn extensao_da_imagem(url: &str) -> String {
    let extensao = url
        .rsplit_once('.')
        .and_then(|(_, resto)| resto.split('?').next())
        .map(str::to_ascii_lowercase)
        .filter(|extensao| {
            (2..=4).contains(&extensao.len())
                && extensao.bytes().all(|byte| byte.is_ascii_alphanumeric())
        });
    extensao.unwrap_or_else(|| EXTENSAO_PADRAO.to_owned())
}

pub async fn listar_figurinhas(constelacao: String) -> Result<Vec<Figurinha>, ErroDeAcesso> {
    if !identificador_valido(&constelacao) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("/api/stickers/{constelacao}");
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    if !resposta.status().is_success() {
        return Err(erro_do_status(resposta.status()));
    }
    let remotas: FigurinhasRemotas = resposta.json().await.map_err(|_| ErroDeAcesso::Servidor)?;
    Ok(remotas
        .stickers
        .into_iter()
        .filter_map(FigurinhaRemota::pronta)
        .collect())
}

fn anexo_da_figurinha(figurinha: &Figurinha) -> Value {
    let mut anexo = json!({
        "url": figurinha.url,
        "type": format!("image/{}", extensao_da_imagem(&figurinha.url)),
        "name": figurinha.nome,
        "size": 0,
        "sticker": true,
    });
    if let Some(largura) = figurinha.largura {
        anexo["width"] = json!(largura);
    }
    if let Some(altura) = figurinha.altura {
        anexo["height"] = json!(altura);
    }
    anexo
}

pub async fn enviar_figurinha(
    canal: String,
    figurinha: Figurinha,
    responde_a: Option<String>,
) -> Result<Mensagem, ErroDeAcesso> {
    enviar_so_o_anexo(
        base_do_canal(&canal),
        responde_a,
        anexo_da_figurinha(&figurinha),
    )
    .await
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const FIGURINHAS: &str = r#"{"stickers":[
        {"id":"f1","serverId":"s1","name":"aceno","url":"/uploads/aceno.WEBP","width":128,"height":96,"createdBy":"u"},
        {"id":"f2","serverId":"s1","name":"cafe","url":"https://cdn.exemplo/cafe.png?v=2","width":0,"height":0},
        {"id":"f3","serverId":"s1","name":"torta","url":"//cdn.exemplo/torta.png","width":10,"height":10}
    ]}"#;
    const ENVIADA: &str = r#"{"data":{"id":"m7","content":"","authorId":"u","channelId":"c1",
        "createdAt":"2026-12-23T10:00:00.000Z","mentions":[],
        "attachments":[{"url":"/uploads/aceno.WEBP","type":"image/webp","name":"aceno","size":0,"sticker":true}],
        "author":{"id":"u","username":"pessoa","displayName":null,"avatarUrl":null}}}"#;

    fn api_de_figurinhas(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", "/api/stickers/s1", Some("velho")) => Resposta::com(200, FIGURINHAS),
            ("GET", "/api/stickers/vazia", Some("velho")) => {
                Resposta::com(200, r#"{"stickers":[]}"#)
            }
            ("GET", "/api/stickers/torta", Some("velho")) => Resposta::com(200, r#"{"data":[]}"#),
            ("GET", "/api/stickers/alheia", Some("velho")) => {
                Resposta::com(403, r#"{"error":"Você não é membro"}"#)
            }
            ("GET", "/api/stickers/limite", Some("velho")) => {
                Resposta::com(429, r#"{"error":"calma"}"#)
            }
            ("POST", "/api/channels/c1/messages", Some("velho")) => Resposta::com(201, ENVIADA),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn aceno() -> Figurinha {
        Figurinha {
            id: "f1".into(),
            nome: "aceno".into(),
            url: "/uploads/aceno.WEBP".into(),
            imagem: String::new(),
            largura: Some(128),
            altura: Some(96),
        }
    }

    #[tokio::test]
    async fn a_lista_resolve_o_endereco_da_imagem_e_guarda_o_original_para_o_envio() {
        let (_serie, servidor) = preparar(api_de_figurinhas).await;
        let figurinhas = listar_figurinhas("s1".into()).await.expect("lista");
        let resumo: Vec<_> = figurinhas
            .iter()
            .map(|f| (f.nome.as_str(), f.url.as_str(), f.largura, f.altura))
            .collect();
        assert_eq!(
            resumo,
            [
                ("aceno", "/uploads/aceno.WEBP", Some(128), Some(96)),
                ("cafe", "https://cdn.exemplo/cafe.png?v=2", None, None),
            ]
        );
        assert_eq!(
            figurinhas[0].imagem,
            format!("{}/uploads/aceno.WEBP", servidor.endereco)
        );
        assert_eq!(figurinhas[1].imagem, "https://cdn.exemplo/cafe.png?v=2");
    }

    #[tokio::test]
    async fn constelacao_sem_figurinhas_devolve_lista_vazia() {
        let (_serie, _servidor) = preparar(api_de_figurinhas).await;
        assert_eq!(listar_figurinhas("vazia".into()).await, Ok(vec![]));
    }

    #[tokio::test]
    async fn resposta_fora_do_formato_e_recusa_do_servidor_viram_erro_do_servidor() {
        let (_serie, _servidor) = preparar(api_de_figurinhas).await;
        assert_eq!(
            listar_figurinhas("torta".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(
            listar_figurinhas("alheia".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[tokio::test]
    async fn o_status_do_servidor_decide_o_erro_antes_de_ler_o_corpo() {
        let (_serie, _servidor) = preparar(api_de_figurinhas).await;
        assert_eq!(
            listar_figurinhas("limite".into()).await,
            Err(ErroDeAcesso::MuitasTentativas)
        );
    }

    #[tokio::test]
    async fn identificador_torto_e_recusado_antes_de_ir_a_rede() {
        let (_serie, servidor) = preparar(api_de_figurinhas).await;
        for constelacao in ["", "s1/../x", "s1?x=1"] {
            assert_eq!(
                listar_figurinhas(constelacao.into()).await,
                Err(ErroDeAcesso::DadosInvalidos)
            );
        }
        assert_eq!(
            enviar_figurinha("c1/../x".into(), aceno(), None).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn a_figurinha_vai_com_o_endereco_original_a_marca_e_o_tipo_pela_extensao() {
        let (_serie, servidor) = preparar(api_de_figurinhas).await;
        let enviada = enviar_figurinha("c1".into(), aceno(), Some("m0".into()))
            .await
            .expect("enviada");
        assert_eq!(enviada.id, "m7");
        let corpo: Value = serde_json::from_str(&servidor.recebidos()[0].corpo).expect("json");
        assert_eq!(
            corpo,
            json!({
                "content": "",
                "replyToId": "m0",
                "attachments": [{
                    "url": "/uploads/aceno.WEBP",
                    "type": "image/webp",
                    "name": "aceno",
                    "size": 0,
                    "sticker": true,
                    "width": 128,
                    "height": 96,
                }],
            })
        );
    }

    #[test]
    fn a_extensao_ignora_a_consulta_e_cai_em_png_quando_nao_serve() {
        for (url, esperado) in [
            ("/uploads/a.png", "png"),
            ("/uploads/a.GIF", "gif"),
            ("https://cdn.exemplo/a.webp?v=2", "webp"),
            ("https://cdn.exemplo/sem-extensao", "png"),
            ("/uploads/a.jpeg2", "png"),
            ("/uploads/a.p", "png"),
            ("/uploads/a.p%g", "png"),
            ("/uploads/a.", "png"),
        ] {
            assert_eq!(extensao_da_imagem(url), esperado, "{url}");
        }
    }
}
