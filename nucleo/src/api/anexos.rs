use serde_json::Value;

use crate::acesso::{endereco, enviar, erro_do_status, pedido_sem_identidade};
use crate::api::sessao::ErroDeAcesso;

const MAXIMO_DA_IMAGEM: usize = 25 * 1024 * 1024;
const MAXIMO_DA_FOTO: usize = 10 * 1024 * 1024;

pub async fn baixar_foto(endereco_dela: &str) -> Result<Vec<u8>, ErroDeAcesso> {
    baixar_ate(endereco_dela, MAXIMO_DA_FOTO).await
}

pub async fn baixar_imagem(endereco_dela: &str) -> Result<Vec<u8>, ErroDeAcesso> {
    baixar_ate(endereco_dela, MAXIMO_DA_IMAGEM).await
}

async fn baixar_ate(endereco_dela: &str, limite: usize) -> Result<Vec<u8>, ErroDeAcesso> {
    let pedido = pedido_sem_identidade(endereco_dela).ok_or(ErroDeAcesso::Servidor)?;
    let mut resposta = enviar(pedido).await?;
    if !resposta.status().is_success() {
        return Err(erro_do_status(resposta.status()));
    }
    let mut bytes = Vec::new();
    while let Some(pedaco) = resposta
        .chunk()
        .await
        .map_err(|_| ErroDeAcesso::SemConexao)?
    {
        if bytes.len() + pedaco.len() > limite {
            return Err(ErroDeAcesso::Servidor);
        }
        bytes.extend_from_slice(&pedaco);
    }
    Ok(bytes)
}

#[derive(Clone, Debug, PartialEq)]
pub struct Anexo {
    pub url: String,
    pub miniatura: Option<String>,
    pub tipo: String,
    pub nome: String,
    pub tamanho: Option<u32>,
    pub largura: Option<u32>,
    pub altura: Option<u32>,
    pub blurhash: Option<String>,
    pub figurinha: bool,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum AnexoDoOriginal {
    Imagem,
    Gif,
    Arquivo,
}

impl AnexoDoOriginal {
    pub(crate) fn do_servidor(nome: &str) -> Self {
        match nome {
            "image" => Self::Imagem,
            "gif" => Self::Gif,
            _ => Self::Arquivo,
        }
    }
}

pub(crate) fn anexos_de(brutos: &Value, base: &str) -> Vec<Anexo> {
    brutos
        .as_array()
        .map(|lista| {
            lista
                .iter()
                .filter_map(|bruto| anexo_de(bruto, base))
                .collect()
        })
        .unwrap_or_default()
}

fn anexo_de(bruto: &Value, base: &str) -> Option<Anexo> {
    let url = endereco_do_anexo(&texto(bruto, "url")?, base)?;
    Some(Anexo {
        url,
        miniatura: texto(bruto, "thumbUrl").and_then(|bruta| endereco_do_anexo(&bruta, base)),
        tipo: texto(bruto, "type").unwrap_or_default(),
        nome: texto(bruto, "name").unwrap_or_default(),
        tamanho: numero(bruto, "size"),
        largura: numero(bruto, "width").filter(|medida| *medida > 0),
        altura: numero(bruto, "height").filter(|medida| *medida > 0),
        blurhash: texto(bruto, "blurhash"),
        figurinha: bruto.get("sticker").and_then(Value::as_bool) == Some(true),
    })
}

pub(crate) fn endereco_da_imagem(bruto: Option<String>) -> Option<String> {
    bruto.and_then(|valor| endereco_do_anexo(&valor, &endereco("")))
}

fn endereco_do_anexo(bruto: &str, base: &str) -> Option<String> {
    if bruto.starts_with("//") {
        None
    } else if bruto.starts_with('/') {
        Some(format!("{base}{bruto}"))
    } else if bruto.starts_with("https://") || bruto.starts_with("http://") {
        Some(bruto.to_owned())
    } else {
        None
    }
}

fn texto(bruto: &Value, campo: &str) -> Option<String> {
    bruto
        .get(campo)?
        .as_str()
        .filter(|valor| !valor.is_empty())
        .map(str::to_owned)
}

fn numero(bruto: &Value, campo: &str) -> Option<u32> {
    u32::try_from(bruto.get(campo)?.as_u64()?).ok()
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::preparar;
    use crate::servidor_falso::{Recebido, Resposta};
    use serde_json::json;

    const BASE: &str = "https://astra.exemplo";

    fn api_da_imagem(recebido: &Recebido) -> Resposta {
        match recebido.caminho.as_str() {
            "/uploads/foto.png" => Resposta::com(200, "bytes-da-foto"),
            _ => Resposta::com(404, ""),
        }
    }

    #[tokio::test]
    async fn baixar_imagem_nao_leva_identidade_e_respeita_o_limite_e_o_status() {
        let (_serie, servidor) = preparar(api_da_imagem).await;
        let endereco_dela = format!("{}/uploads/foto.png", servidor.endereco);

        assert_eq!(
            baixar_imagem(&endereco_dela).await,
            Ok(b"bytes-da-foto".to_vec())
        );
        let pedido = &servidor.recebidos()[0];
        assert_eq!(pedido.portador(), None);
        assert!(!pedido.cabecalhos.contains_key("x-device-id"));

        assert_eq!(
            baixar_ate(&endereco_dela, 4).await,
            Err(ErroDeAcesso::Servidor)
        );
        let sumida = format!("{}/uploads/nada.png", servidor.endereco);
        assert_eq!(baixar_imagem(&sumida).await, Err(ErroDeAcesso::Servidor));
        assert_eq!(
            baixar_foto("http://192.168.0.1/a.png").await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    fn unico(bruto: Value) -> Option<Anexo> {
        anexos_de(&json!([bruto]), BASE).into_iter().next()
    }

    #[test]
    fn anexo_completo_de_imagem_mantem_todos_os_campos() {
        let esperado = Anexo {
            url: "https://cdn.exemplo/a.webp".into(),
            miniatura: Some("https://cdn.exemplo/a_t.webp".into()),
            tipo: "image/webp".into(),
            nome: "foto.webp".into(),
            tamanho: Some(48_213),
            largura: Some(1280),
            altura: Some(720),
            blurhash: Some("LEHV6nWB2yk8".into()),
            figurinha: false,
        };
        let bruto = json!({
            "url": "https://cdn.exemplo/a.webp", "thumbUrl": "https://cdn.exemplo/a_t.webp",
            "type": "image/webp", "name": "foto.webp", "size": 48213,
            "width": 1280, "height": 720, "blurhash": "LEHV6nWB2yk8"
        });
        assert_eq!(unico(bruto), Some(esperado));
    }

    #[test]
    fn caminho_relativo_do_servidor_vira_endereco_absoluto() {
        let anexo = unico(json!({"url": "/uploads/a.png", "thumbUrl": "/uploads/a_t.webp"}));
        assert_eq!(
            anexo.map(|a| (a.url, a.miniatura)),
            Some((
                "https://astra.exemplo/uploads/a.png".into(),
                Some("https://astra.exemplo/uploads/a_t.webp".into())
            ))
        );
    }

    #[test]
    fn gif_sem_miniatura_nem_medidas_fica_com_esses_campos_vazios() {
        let anexo = unico(json!({
            "url": "https://cdn.exemplo/g.gif", "type": "image/gif", "name": "g.gif", "size": 9000
        }))
        .expect("gif");
        assert_eq!(
            (anexo.miniatura, anexo.largura, anexo.altura, anexo.blurhash),
            (None, None, None, None)
        );
    }

    #[test]
    fn enderecos_que_nao_sao_do_servidor_nem_http_descartam_o_anexo() {
        let recusados = [
            "//outro.exemplo/a.png",
            "javascript:alert(1)",
            "file:///etc/passwd",
            "uploads/a.png",
            "",
        ];
        let aceitos = recusados
            .iter()
            .filter(|url| unico(json!({ "url": url })).is_some())
            .count();
        assert_eq!(aceitos, 0);
    }

    #[test]
    fn endereco_absoluto_http_ou_https_passa_como_veio() {
        let urls: Vec<String> = ["http://127.0.0.1:9/a.png", "https://cdn.exemplo/a.png"]
            .iter()
            .filter_map(|url| unico(json!({ "url": url })))
            .map(|anexo| anexo.url)
            .collect();
        assert_eq!(
            urls,
            ["http://127.0.0.1:9/a.png", "https://cdn.exemplo/a.png"]
        );
    }

    #[test]
    fn campo_de_texto_vazio_ou_que_nao_e_texto_fica_vazio() {
        let anexo = unico(json!({"url": "/uploads/a.png", "name": "", "type": 7, "blurhash": ""}))
            .expect("anexo");
        assert_eq!(
            (anexo.nome, anexo.tipo, anexo.blurhash),
            (String::new(), String::new(), None)
        );
    }

    #[test]
    fn miniatura_invalida_some_mas_o_anexo_fica() {
        let anexo = unico(json!({"url": "/uploads/a.png", "thumbUrl": "//outro.exemplo/t.png"}));
        assert_eq!(anexo.map(|a| a.miniatura), Some(None));
    }

    #[test]
    fn medida_zero_negativa_fracionaria_ou_gigante_vira_desconhecida() {
        let anexo = unico(json!({
            "url": "/uploads/a.png", "width": 0, "height": -4, "size": 5_000_000_000_u64
        }))
        .expect("anexo");
        assert_eq!(
            (anexo.largura, anexo.altura, anexo.tamanho),
            (None, None, None)
        );
        let fracionario = unico(json!({"url": "/uploads/a.png", "width": 12.5})).expect("anexo");
        assert_eq!(fracionario.largura, None);
        let altura_zero = unico(json!({"url": "/uploads/a.png", "height": 0})).expect("anexo");
        assert_eq!(altura_zero.altura, None);
    }

    #[test]
    fn figurinha_so_vale_quando_o_campo_e_verdadeiro() {
        let figurinhas: Vec<bool> = [
            json!(true),
            json!("true"),
            json!(1),
            json!(false),
            Value::Null,
        ]
        .into_iter()
        .map(|valor| unico(json!({"url": "/uploads/a.png", "sticker": valor})).expect("anexo"))
        .map(|anexo| anexo.figurinha)
        .collect();
        assert_eq!(figurinhas, [true, false, false, false, false]);
    }

    #[test]
    fn item_malformado_no_meio_nao_derruba_os_vizinhos() {
        let brutos = json!([{"url": "/uploads/a.png"}, 42, null, {"name": "sem url"}, {"url": "/uploads/b.png"}]);
        let urls: Vec<String> = anexos_de(&brutos, BASE)
            .into_iter()
            .map(|a| a.url)
            .collect();
        assert_eq!(
            urls,
            [
                "https://astra.exemplo/uploads/a.png",
                "https://astra.exemplo/uploads/b.png"
            ]
        );
    }

    #[test]
    fn campo_ausente_nulo_ou_que_nao_e_lista_da_lista_vazia() {
        let casos = [
            Value::Null,
            json!("[]"),
            json!({"url": "/uploads/a.png"}),
            json!([]),
        ];
        assert!(casos.iter().all(|caso| anexos_de(caso, BASE).is_empty()));
    }
}
