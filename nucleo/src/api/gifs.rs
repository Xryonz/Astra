use reqwest::{Method, Url};
use serde::Deserialize;
use serde_json::{json, Value};

use crate::acesso::{autenticada, enviar, ler_dados, pedido};
use crate::api::mensagens::{base_do_canal, enviar_so_o_anexo, Mensagem};
use crate::api::sessao::ErroDeAcesso;
use crate::api::sussurros::base_da_conversa;

const MAXIMO_DE_UNIDADES: usize = 100;
const MAXIMO_DO_NOME: usize = 250;
const MAXIMO_DO_TAMANHO: u64 = 50 * 1024 * 1024;
const BASE_PARA_CODIFICAR: &str = "http://gif.invalida/api/gif";

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Gif {
    pub id: String,
    pub titulo: String,
    pub miniatura: String,
    pub url: String,
    pub largura: Option<u32>,
    pub altura: Option<u32>,
    pub tamanho: u64,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PaginaDeGifs {
    pub gifs: Vec<Gif>,
    pub proxima: Option<String>,
}

#[derive(Deserialize)]
struct GifRemoto {
    id: String,
    title: String,
    preview: String,
    full: String,
    width: Option<u32>,
    height: Option<u32>,
    size: Option<u64>,
}

#[derive(Deserialize)]
struct PaginaRemota {
    results: Vec<GifRemoto>,
    next: Option<String>,
}

#[derive(Deserialize)]
struct Disponibilidade {
    enabled: bool,
}

fn so_https(endereco: &str) -> bool {
    endereco.starts_with("https://")
}

impl GifRemoto {
    fn pronto(self) -> Option<Gif> {
        so_https(&self.full).then(|| Gif {
            miniatura: if so_https(&self.preview) {
                self.preview
            } else {
                self.full.clone()
            },
            id: self.id,
            titulo: self.title,
            url: self.full,
            largura: self.width.filter(|medida| *medida > 0),
            altura: self.height.filter(|medida| *medida > 0),
            tamanho: self.size.unwrap_or(0),
        })
    }
}

fn caminho_dos_gifs(termo: &str, posicao: Option<&str>) -> Result<String, ErroDeAcesso> {
    let (rota, mut parametros) = if termo.is_empty() {
        ("featured", Vec::new())
    } else {
        ("search", vec![("q", termo)])
    };
    if let Some(posicao) = posicao {
        if posicao.is_empty() || !posicao.bytes().all(|byte| byte.is_ascii_digit()) {
            return Err(ErroDeAcesso::DadosInvalidos);
        }
        parametros.push(("pos", posicao));
    }
    let endereco = Url::parse_with_params(&format!("{BASE_PARA_CODIFICAR}/{rota}"), parametros)
        .map_err(|_| ErroDeAcesso::DadosInvalidos)?;
    Ok(
        match endereco.query().filter(|consulta| !consulta.is_empty()) {
            Some(consulta) => format!("{}?{consulta}", endereco.path()),
            None => endereco.path().to_owned(),
        },
    )
}

pub async fn gifs_disponiveis() -> Result<bool, ErroDeAcesso> {
    let resposta = enviar(pedido(Method::GET, "/api/gif/enabled")).await?;
    let disponibilidade: Disponibilidade = ler_dados(resposta).await?;
    Ok(disponibilidade.enabled)
}

pub async fn listar_gifs(
    termo: Option<String>,
    posicao: Option<String>,
) -> Result<PaginaDeGifs, ErroDeAcesso> {
    let termo = termo.as_deref().map_or("", str::trim);
    if termo.encode_utf16().count() > MAXIMO_DE_UNIDADES {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = caminho_dos_gifs(termo, posicao.as_deref())?;
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let pagina: PaginaRemota = ler_dados(resposta).await?;
    Ok(PaginaDeGifs {
        gifs: pagina
            .results
            .into_iter()
            .filter_map(GifRemoto::pronto)
            .collect(),
        proxima: pagina.next,
    })
}

fn anexo_do_gif(gif: &Gif) -> Result<Value, ErroDeAcesso> {
    if !so_https(&gif.url) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let titulo: String = gif.titulo.chars().take(MAXIMO_DO_NOME).collect();
    let mut anexo = json!({
        "url": gif.url,
        "type": "image/gif",
        "name": format!("{titulo}.gif"),
        "size": gif.tamanho.min(MAXIMO_DO_TAMANHO),
    });
    if let Some(largura) = gif.largura {
        anexo["width"] = json!(largura);
    }
    if let Some(altura) = gif.altura {
        anexo["height"] = json!(altura);
    }
    Ok(anexo)
}

pub async fn enviar_gif_no_canal(
    canal: String,
    gif: Gif,
    responde_a: Option<String>,
) -> Result<Mensagem, ErroDeAcesso> {
    enviar_so_o_anexo(base_do_canal(&canal), responde_a, anexo_do_gif(&gif)?).await
}

pub async fn enviar_gif_no_sussurro(
    conversa: String,
    gif: Gif,
    responde_a: Option<String>,
) -> Result<Mensagem, ErroDeAcesso> {
    enviar_so_o_anexo(base_da_conversa(&conversa), responde_a, anexo_do_gif(&gif)?).await
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const DESTAQUES: &str = r#"{"data":{"next":"24","results":[
        {"id":"g1","title":"gato dançando","preview":"https://media.giphy.com/g1/pequeno.gif",
         "full":"https://media.giphy.com/g1/giphy.gif","width":480,"height":270,"size":1048576},
        {"id":"g2","title":"gif","preview":"","full":"https://media.giphy.com/g2/giphy.gif"},
        {"id":"g3","title":"sem https","preview":"http://x/g3.gif","full":"http://x/g3.gif","width":0,"height":0,"size":9},
        {"id":"g4","title":"relativo","preview":"/g4.gif","full":"/g4.gif"}
    ]}}"#;
    const ENVIADA: &str = r#"{"data":{"id":"m9","content":"","authorId":"u","channelId":"c1",
        "createdAt":"2026-12-23T10:00:00.000Z","mentions":[],
        "attachments":[{"url":"https://media.giphy.com/g1/giphy.gif","type":"image/gif","name":"gato dançando.gif","size":1048576}],
        "author":{"id":"u","username":"pessoa","displayName":null,"avatarUrl":null}}}"#;

    fn api_de_gifs(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", "/api/gif/enabled", None) => Resposta::com(200, r#"{"data":{"enabled":true}}"#),
            ("GET", "/api/gif/featured", Some("velho")) => Resposta::com(200, DESTAQUES),
            ("GET", "/api/gif/featured?pos=24", Some("velho")) => {
                Resposta::com(200, r#"{"data":{"results":[],"next":null}}"#)
            }
            ("GET", "/api/gif/search?q=gato+dan%C3%A7ando", Some("velho")) => {
                Resposta::com(200, DESTAQUES)
            }
            ("GET", "/api/gif/search?q=gato&pos=48", Some("velho")) => {
                Resposta::com(200, r#"{"data":{"results":[],"next":"72"}}"#)
            }
            ("GET", "/api/gif/search?q=quebrado", Some("velho")) => {
                Resposta::com(200, r#"{"data":{"items":[]}}"#)
            }
            ("GET", "/api/gif/search?q=fora", Some("velho")) => {
                Resposta::com(503, r#"{"error":"indisponível"}"#)
            }
            ("GET", "/api/gif/search?q=zero", Some("velho")) => Resposta::com(
                200,
                r#"{"data":{"results":[{"id":"z","title":"zero","preview":"https://media.giphy.com/z/p.gif",
                    "full":"https://media.giphy.com/z/f.gif","width":0,"height":0}],"next":null}}"#,
            ),
            ("GET", caminho, Some("velho")) if caminho.starts_with("/api/gif/search?q=aaaa") => {
                Resposta::com(200, r#"{"data":{"results":[],"next":null}}"#)
            }
            ("POST", "/api/channels/c1/messages" | "/api/dm/d1/messages", Some("velho")) => {
                Resposta::com(201, ENVIADA)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn gato() -> Gif {
        Gif {
            id: "g1".into(),
            titulo: "gato dançando".into(),
            miniatura: "https://media.giphy.com/g1/pequeno.gif".into(),
            url: "https://media.giphy.com/g1/giphy.gif".into(),
            largura: Some(480),
            altura: Some(270),
            tamanho: 1_048_576,
        }
    }

    fn corpo_enviado(servidor: &crate::servidor_falso::ServidorFalso) -> Value {
        let enviado = servidor
            .recebidos()
            .into_iter()
            .find(|pedido| pedido.metodo == "POST")
            .expect("envio");
        serde_json::from_str(&enviado.corpo).expect("json")
    }

    #[tokio::test]
    async fn a_disponibilidade_vem_do_servidor_sem_precisar_de_login() {
        let (_serie, _servidor) = preparar(api_de_gifs).await;
        assert_eq!(gifs_disponiveis().await, Ok(true));
    }

    #[tokio::test]
    async fn sem_termo_pede_os_destaques_e_so_https_passa() {
        let (_serie, _servidor) = preparar(api_de_gifs).await;
        let pagina = listar_gifs(None, None).await.expect("pagina");
        assert_eq!(pagina.proxima, Some("24".into()));
        assert_eq!(pagina.gifs.len(), 2);
        assert_eq!(pagina.gifs[0], gato());
    }

    #[tokio::test]
    async fn gif_sem_miniatura_usa_o_arquivo_inteiro() {
        let (_serie, _servidor) = preparar(api_de_gifs).await;
        let pagina = listar_gifs(Some("  ".into()), None).await.expect("pagina");
        assert_eq!(pagina.gifs[1].miniatura, pagina.gifs[1].url);
        assert_eq!((pagina.gifs[1].largura, pagina.gifs[1].tamanho), (None, 0));
    }

    #[tokio::test]
    async fn o_termo_vai_codificado_e_a_posicao_pede_a_proxima_pagina() {
        let (_serie, servidor) = preparar(api_de_gifs).await;
        listar_gifs(Some(" gato dançando ".into()), None)
            .await
            .expect("busca");
        let vazia = listar_gifs(Some("gato".into()), Some("48".into()))
            .await
            .expect("pagina");
        assert_eq!(vazia.proxima, Some("72".into()));
        let seguinte = listar_gifs(None, Some("24".into())).await.expect("pagina");
        assert_eq!((seguinte.gifs.len(), seguinte.proxima), (0, None));
        assert_eq!(servidor.recebidos().len(), 3);
    }

    #[tokio::test]
    async fn termo_longo_e_posicao_torta_sao_recusados_antes_da_rede() {
        let (_serie, servidor) = preparar(api_de_gifs).await;
        assert_eq!(
            listar_gifs(Some("a".repeat(101)), None).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        for posicao in ["", "abc", "-1", "1&x=2", "2.5"] {
            assert_eq!(
                listar_gifs(None, Some(posicao.into())).await,
                Err(ErroDeAcesso::DadosInvalidos)
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn medida_zero_do_servidor_vira_ausente() {
        let (_serie, _servidor) = preparar(api_de_gifs).await;
        let pagina = listar_gifs(Some("zero".into()), None)
            .await
            .expect("pagina");
        assert_eq!(
            (pagina.gifs[0].largura, pagina.gifs[0].altura),
            (None, None)
        );
    }

    #[tokio::test]
    async fn o_limite_conta_unidades_utf16_e_cem_ainda_passa() {
        let (_serie, servidor) = preparar(api_de_gifs).await;
        assert!(listar_gifs(Some("a".repeat(100)), None).await.is_ok());
        assert_eq!(
            listar_gifs(Some("😀".repeat(51)), None).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn resposta_torta_e_servico_fora_do_ar_viram_erro_do_servidor() {
        let (_serie, _servidor) = preparar(api_de_gifs).await;
        assert_eq!(
            listar_gifs(Some("quebrado".into()), None).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(
            listar_gifs(Some("fora".into()), None).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[tokio::test]
    async fn o_gif_vai_como_mensagem_vazia_com_um_anexo_de_endereco_remoto() {
        let (_serie, servidor) = preparar(api_de_gifs).await;
        let enviada = enviar_gif_no_canal("c1".into(), gato(), Some("m0".into()))
            .await
            .expect("enviada");
        assert_eq!(enviada.id, "m9");
        assert_eq!(
            corpo_enviado(&servidor),
            json!({
                "content": "",
                "replyToId": "m0",
                "attachments": [{
                    "url": "https://media.giphy.com/g1/giphy.gif",
                    "type": "image/gif",
                    "name": "gato dançando.gif",
                    "size": 1_048_576,
                    "width": 480,
                    "height": 270,
                }],
            })
        );
    }

    #[tokio::test]
    async fn o_sussurro_recebe_o_mesmo_anexo_no_caminho_dele() {
        let (_serie, servidor) = preparar(api_de_gifs).await;
        enviar_gif_no_sussurro("d1".into(), gato(), None)
            .await
            .expect("enviada");
        let enviado = &servidor.recebidos()[0];
        assert_eq!(enviado.caminho, "/api/dm/d1/messages");
        assert_eq!(
            corpo_enviado(&servidor)["attachments"][0]["type"],
            "image/gif"
        );
    }

    #[tokio::test]
    async fn medidas_ausentes_nao_vao_no_anexo_e_o_nome_e_o_tamanho_respeitam_o_servidor() {
        let (_serie, servidor) = preparar(api_de_gifs).await;
        let sem_medidas = Gif {
            largura: None,
            altura: None,
            titulo: "é".repeat(300),
            tamanho: u64::MAX,
            ..gato()
        };
        enviar_gif_no_canal("c1".into(), sem_medidas, None)
            .await
            .expect("enviada");
        let anexo = &corpo_enviado(&servidor)["attachments"][0];
        assert!(anexo.get("width").is_none() && anexo.get("height").is_none());
        assert_eq!(anexo["name"].as_str().map(|n| n.chars().count()), Some(254));
        assert_eq!(anexo["size"], 50 * 1024 * 1024);
    }

    #[tokio::test]
    async fn endereco_sem_https_ou_destino_torto_nao_chega_a_rede() {
        let (_serie, servidor) = preparar(api_de_gifs).await;
        let sem_https = Gif {
            url: "http://media.giphy.com/g1/giphy.gif".into(),
            ..gato()
        };
        assert_eq!(
            enviar_gif_no_canal("c1".into(), sem_https, None).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert_eq!(
            enviar_gif_no_canal("c1/../x".into(), gato(), None).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert_eq!(
            enviar_gif_no_sussurro("".into(), gato(), None).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert!(servidor.recebidos().is_empty());
    }
}
