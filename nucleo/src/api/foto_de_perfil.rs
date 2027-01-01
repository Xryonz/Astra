use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use reqwest::{Method, StatusCode};
use serde::Deserialize;
use serde_json::{json, Value};

use crate::acesso::{autenticada, ler_dados, pedido};
use crate::api::anexos::endereco_da_imagem;
use crate::api::sessao::ErroDeAcesso;

const MAXIMO_DE_BYTES: u64 = 9 * 1024 * 1024;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum ErroDaFoto {
    DadosInvalidos,
    Credenciais,
    MuitasTentativas,
    SemConexao,
    Servidor,
    Recusado,
    ArquivoIndisponivel,
    ArquivoGrande,
    FormatoNaoSuportado,
    ImagemRecusada,
}

impl From<ErroDeAcesso> for ErroDaFoto {
    fn from(erro: ErroDeAcesso) -> Self {
        match erro {
            ErroDeAcesso::DadosInvalidos => Self::DadosInvalidos,
            ErroDeAcesso::Credenciais => Self::Credenciais,
            ErroDeAcesso::MuitasTentativas => Self::MuitasTentativas,
            ErroDeAcesso::SemConexao => Self::SemConexao,
            ErroDeAcesso::Servidor => Self::Servidor,
            ErroDeAcesso::Recusado => Self::Recusado,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct RecorteNaVista {
    pub largura: u32,
    pub altura: u32,
    pub x: u32,
    pub y: u32,
    pub lado: u32,
}

#[derive(Clone, Copy, Debug, PartialEq)]
struct RecorteNoOriginal {
    x: u32,
    y: u32,
    lado: u32,
}

#[derive(Deserialize)]
struct FotoEnviada {
    url: String,
}

fn tipo_da_imagem(bytes: &[u8]) -> Option<&'static str> {
    match bytes {
        [0xFF, 0xD8, 0xFF, ..] => Some("image/jpeg"),
        [0x89, b'P', b'N', b'G', ..] => Some("image/png"),
        [b'G', b'I', b'F', b'8', ..] => Some("image/gif"),
        [b'R', b'I', b'F', b'F', _, _, _, _, b'W', b'E', b'B', b'P', ..] => Some("image/webp"),
        _ => None,
    }
}

fn segmento_exif(jpeg: &[u8]) -> Option<&[u8]> {
    if jpeg.get(..2)? != [0xFF, 0xD8] {
        return None;
    }
    let mut posicao = 2;
    loop {
        if *jpeg.get(posicao)? != 0xFF {
            return None;
        }
        let marcador = *jpeg.get(posicao + 1)?;
        match marcador {
            0xFF => posicao += 1,
            0x01 | 0xD0..=0xD8 => posicao += 2,
            0xD9 | 0xDA => return None,
            _ => {
                let tamanho = usize::from(u16::from_be_bytes([
                    *jpeg.get(posicao + 2)?,
                    *jpeg.get(posicao + 3)?,
                ]));
                let dados = jpeg.get(posicao + 4..posicao + 2 + tamanho)?;
                if marcador == 0xE1 {
                    if let Some(tiff) = dados.strip_prefix(b"Exif\0\0") {
                        return Some(tiff);
                    }
                }
                posicao += 2 + tamanho;
            }
        }
    }
}

fn orientacao_no_tiff(tiff: &[u8]) -> Option<u8> {
    let grande = match tiff.get(..2)? {
        b"MM" => true,
        b"II" => false,
        _ => return None,
    };
    let curto = |posicao: usize| -> Option<u16> {
        let par = [*tiff.get(posicao)?, *tiff.get(posicao + 1)?];
        Some(if grande {
            u16::from_be_bytes(par)
        } else {
            u16::from_le_bytes(par)
        })
    };
    let longo = |posicao: usize| -> Option<usize> {
        let quatro = [
            *tiff.get(posicao)?,
            *tiff.get(posicao + 1)?,
            *tiff.get(posicao + 2)?,
            *tiff.get(posicao + 3)?,
        ];
        usize::try_from(if grande {
            u32::from_be_bytes(quatro)
        } else {
            u32::from_le_bytes(quatro)
        })
        .ok()
    };
    let tabela = longo(4)?;
    (0..usize::from(curto(tabela)?)).find_map(|indice| {
        let entrada = tabela + 2 + indice * 12;
        if curto(entrada)? != 0x0112 {
            return None;
        }
        u8::try_from(curto(entrada + 8)?)
            .ok()
            .filter(|valor| (1..=8).contains(valor))
    })
}

fn orientacao_do_arquivo(tipo: &str, bytes: &[u8]) -> u8 {
    if tipo != "image/jpeg" {
        return 1;
    }
    segmento_exif(bytes)
        .and_then(orientacao_no_tiff)
        .unwrap_or(1)
}

fn para_o_original(x: u32, y: u32, orientacao: u8, largura: u32, altura: u32) -> (u32, u32) {
    match orientacao {
        2 => (largura - 1 - x, y),
        3 => (largura - 1 - x, altura - 1 - y),
        4 => (x, altura - 1 - y),
        5 => (y, x),
        6 => (y, altura - 1 - x),
        7 => (largura - 1 - y, altura - 1 - x),
        8 => (largura - 1 - y, x),
        _ => (x, y),
    }
}

fn no_original(vista: RecorteNaVista, orientacao: u8) -> Option<RecorteNoOriginal> {
    if vista.x >= vista.largura || vista.y >= vista.altura {
        return None;
    }
    let lado = vista
        .lado
        .min(vista.largura - vista.x)
        .min(vista.altura - vista.y);
    if lado == 0 {
        return None;
    }
    let (largura, altura) = if orientacao >= 5 {
        (vista.altura, vista.largura)
    } else {
        (vista.largura, vista.altura)
    };
    let (a_x, a_y) = para_o_original(vista.x, vista.y, orientacao, largura, altura);
    let (b_x, b_y) = para_o_original(
        vista.x + lado - 1,
        vista.y + lado - 1,
        orientacao,
        largura,
        altura,
    );
    Some(RecorteNoOriginal {
        x: a_x.min(b_x),
        y: a_y.min(b_y),
        lado,
    })
}

async fn ler_arquivo(caminho: &str) -> Result<Vec<u8>, ErroDaFoto> {
    let metadados = tokio::fs::metadata(caminho)
        .await
        .ok()
        .filter(std::fs::Metadata::is_file)
        .ok_or(ErroDaFoto::ArquivoIndisponivel)?;
    if metadados.len() > MAXIMO_DE_BYTES {
        return Err(ErroDaFoto::ArquivoGrande);
    }
    tokio::fs::read(caminho)
        .await
        .map_err(|_| ErroDaFoto::ArquivoIndisponivel)
}

pub(crate) async fn ler_imagem(caminho: &str) -> Result<(Vec<u8>, &'static str), ErroDaFoto> {
    let bytes = ler_arquivo(caminho).await?;
    let tipo = tipo_da_imagem(&bytes).ok_or(ErroDaFoto::FormatoNaoSuportado)?;
    Ok((bytes, tipo))
}

pub(crate) fn erro_da_resposta(status: StatusCode) -> Option<ErroDaFoto> {
    match status.as_u16() {
        413 => Some(ErroDaFoto::ArquivoGrande),
        422 => Some(ErroDaFoto::ImagemRecusada),
        _ => None,
    }
}

async fn guardar_recorte(corpo: Value) -> Result<String, ErroDaFoto> {
    let resposta = autenticada(|acesso| {
        pedido(Method::POST, "/api/profile/foto")
            .bearer_auth(acesso)
            .json(&corpo)
    })
    .await?;
    if let Some(erro) = erro_da_resposta(resposta.status()) {
        return Err(erro);
    }
    let enviada: FotoEnviada = ler_dados(resposta).await?;
    Ok(enviada.url)
}

async fn trocar_avatar(url: Option<&str>) -> Result<(), ErroDaFoto> {
    let corpo = json!({ "avatarUrl": url });
    let resposta = autenticada(|acesso| {
        pedido(Method::PATCH, "/api/profile")
            .bearer_auth(acesso)
            .json(&corpo)
    })
    .await?;
    ler_dados::<Value>(resposta).await?;
    Ok(())
}

pub async fn conferir_foto_de_perfil(caminho: String) -> Result<(), ErroDaFoto> {
    ler_imagem(&caminho).await.map(|_| ())
}

pub async fn enviar_foto_de_perfil(
    caminho: String,
    vista: RecorteNaVista,
) -> Result<String, ErroDaFoto> {
    let (bytes, tipo) = ler_imagem(&caminho).await?;
    let recorte = no_original(vista, orientacao_do_arquivo(tipo, &bytes))
        .ok_or(ErroDaFoto::DadosInvalidos)?;
    let corpo = json!({
        "imagem": format!("data:{tipo};base64,{}", STANDARD.encode(&bytes)),
        "recorte": { "x": recorte.x, "y": recorte.y, "lado": recorte.lado },
    });
    let url = guardar_recorte(corpo).await?;
    trocar_avatar(Some(&url)).await?;
    endereco_da_imagem(Some(url)).ok_or(ErroDaFoto::Servidor)
}

pub async fn remover_foto_de_perfil() -> Result<(), ErroDaFoto> {
    trocar_avatar(None).await
}

#[derive(Clone, Debug, PartialEq)]
pub enum TrocaDeFoto {
    Nova {
        caminho: String,
        vista: RecorteNaVista,
    },
    Remover,
}

pub(crate) async fn trocar_a_foto(troca: TrocaDeFoto) -> Result<Option<String>, ErroDaFoto> {
    match troca {
        TrocaDeFoto::Nova { caminho, vista } => {
            enviar_foto_de_perfil(caminho, vista).await.map(Some)
        }
        TrocaDeFoto::Remover => remover_foto_de_perfil().await.map(|()| None),
    }
}

#[cfg(test)]
mod testes {
    use std::path::PathBuf;

    use super::*;
    use crate::acesso::apoio::*;
    use crate::acesso::sessao;
    use crate::servidor_falso::{Recebido, Resposta};

    const CABECALHO_REAL_DE_JPEG_GIRADO: [u8; 56] = [
        0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x00, 0x00,
        0x01, 0x00, 0x01, 0x00, 0x00, 0xff, 0xe1, 0x00, 0x22, 0x45, 0x78, 0x69, 0x66, 0x00, 0x00,
        0x4d, 0x4d, 0x00, 0x2a, 0x00, 0x00, 0x00, 0x08, 0x00, 0x01, 0x01, 0x12, 0x00, 0x03, 0x00,
        0x00, 0x00, 0x01, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    ];

    const GRADES_VISTAS_PELO_FLUTTER: [(u8, &str); 8] = [
        (1, "012/345"),
        (2, "210/543"),
        (3, "543/210"),
        (4, "345/012"),
        (5, "03/14/25"),
        (6, "30/41/52"),
        (7, "52/41/30"),
        (8, "25/14/03"),
    ];

    const FOTO_ENVIADA: &str = r#"{"data":{"url":"/uploads/novo.webp"}}"#;
    const PERFIL_SALVO: &str = r#"{"data":{"user":{"id":"u","username":"pessoa"}}}"#;

    struct Temporario(PathBuf);

    impl Temporario {
        fn com(nome: &str, bytes: &[u8]) -> Self {
            let pasta = std::env::temp_dir().join(format!("astra-foto-{}", uuid::Uuid::new_v4()));
            std::fs::create_dir_all(&pasta).unwrap();
            let caminho = pasta.join(nome);
            std::fs::write(&caminho, bytes).unwrap();
            Self(caminho)
        }

        fn texto(&self) -> String {
            self.0.to_string_lossy().into_owned()
        }
    }

    impl Drop for Temporario {
        fn drop(&mut self) {
            if let Some(pasta) = self.0.parent() {
                std::fs::remove_dir_all(pasta).ok();
            }
        }
    }

    fn png() -> Vec<u8> {
        let mut bytes = vec![0x89, b'P', b'N', b'G', 0x0d, 0x0a, 0x1a, 0x0a];
        bytes.extend([7, 7, 7, 7]);
        bytes
    }

    fn vista(largura: u32, altura: u32, x: u32, y: u32, lado: u32) -> RecorteNaVista {
        RecorteNaVista {
            largura,
            altura,
            x,
            y,
            lado,
        }
    }

    fn jpeg_com_orientacao(valor: u16, grande: bool) -> Vec<u8> {
        let curto = |v: u16| {
            if grande {
                v.to_be_bytes()
            } else {
                v.to_le_bytes()
            }
        };
        let longo = |v: u32| {
            if grande {
                v.to_be_bytes()
            } else {
                v.to_le_bytes()
            }
        };
        let mut tiff: Vec<u8> = Vec::new();
        tiff.extend(if grande { b"MM" } else { b"II" });
        tiff.extend(curto(42));
        tiff.extend(longo(8));
        tiff.extend(curto(2));
        tiff.extend(curto(0x010F));
        tiff.extend(curto(2));
        tiff.extend(longo(1));
        tiff.extend([0, 0, 0, 0]);
        tiff.extend(curto(0x0112));
        tiff.extend(curto(3));
        tiff.extend(longo(1));
        tiff.extend(curto(valor));
        tiff.extend([0, 0]);
        let mut exif = b"Exif\0\0".to_vec();
        exif.extend(tiff);
        let mut jpeg = vec![0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, 0xFF, 0xE1];
        jpeg.extend(u16::try_from(exif.len() + 2).unwrap().to_be_bytes());
        jpeg.extend(exif);
        jpeg.extend([0xFF, 0xDA, 0x00, 0x02]);
        jpeg
    }

    fn api_de_foto(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("POST", "/api/profile/foto", Some("velho")) => Resposta::com(200, FOTO_ENVIADA),
            ("PATCH", "/api/profile", Some("velho")) => Resposta::com(200, PERFIL_SALVO),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn corpo_de(recebido: &Recebido) -> Value {
        serde_json::from_str(&recebido.corpo).unwrap()
    }

    #[test]
    fn formato_vem_dos_primeiros_bytes_e_nao_da_extensao() {
        let webp = *b"RIFF\x10\0\0\0WEBPVP8 ";
        let casos: [(&[u8], Option<&str>); 9] = [
            (&[0xFF, 0xD8, 0xFF, 0xE0], Some("image/jpeg")),
            (&[0x89, b'P', b'N', b'G', 0x0d], Some("image/png")),
            (b"GIF89a", Some("image/gif")),
            (b"GIF87a", Some("image/gif")),
            (b"GIFT", None),
            (&webp, Some("image/webp")),
            (b"RIFF\x10\0\0\0WAVEfmt ", None),
            (b"%PDF-1.7", None),
            (&[0xFF, 0xD8], None),
        ];
        for (bytes, esperado) in casos {
            assert_eq!(tipo_da_imagem(bytes), esperado, "{bytes:?}");
        }
    }

    #[test]
    fn orientacao_e_lida_do_cabecalho_real_de_um_jpeg() {
        assert_eq!(
            segmento_exif(&CABECALHO_REAL_DE_JPEG_GIRADO).and_then(orientacao_no_tiff),
            Some(6)
        );
    }

    #[test]
    fn orientacao_vale_nas_duas_ordens_de_bytes_e_nos_oito_valores() {
        for grande in [true, false] {
            for valor in 1..=8u16 {
                let jpeg = jpeg_com_orientacao(valor, grande);
                assert_eq!(
                    orientacao_do_arquivo("image/jpeg", &jpeg),
                    u8::try_from(valor).unwrap(),
                    "valor {valor}, grande {grande}"
                );
            }
        }
    }

    #[test]
    fn valores_fora_de_um_a_oito_contam_como_sem_rotacao() {
        for valor in [0u16, 9, 300] {
            let jpeg = jpeg_com_orientacao(valor, true);
            assert_eq!(orientacao_do_arquivo("image/jpeg", &jpeg), 1, "{valor}");
        }
    }

    #[test]
    fn so_jpeg_tem_a_orientacao_lida() {
        let jpeg = jpeg_com_orientacao(6, true);
        assert_eq!(orientacao_do_arquivo("image/png", &jpeg), 1);
        assert_eq!(orientacao_do_arquivo("image/jpeg", &jpeg), 6);
    }

    #[test]
    fn jpeg_sem_exif_truncado_ou_estranho_conta_como_sem_rotacao() {
        let completo = jpeg_com_orientacao(6, true);
        let sem_exif = [
            0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, 0xFF, 0xDA, 0x00, 0x02,
        ];
        let mut ultimo_trecho_cortado = completo.clone();
        ultimo_trecho_cortado.truncate(30);
        let casos: [&[u8]; 8] = [
            &sem_exif,
            &ultimo_trecho_cortado,
            &[0xFF, 0xD8],
            &[0xFF, 0xD8, 0xFF],
            &[0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x00],
            &[0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x01, 0x00],
            &[0xFF, 0xD8, 0x00, 0x00],
            &[],
        ];
        for bytes in casos {
            assert_eq!(orientacao_do_arquivo("image/jpeg", bytes), 1, "{bytes:?}");
        }
    }

    #[test]
    fn exif_sem_a_marca_de_orientacao_conta_como_sem_rotacao() {
        let mut jpeg = jpeg_com_orientacao(6, true);
        let posicao = jpeg.windows(2).position(|par| par == [0x01, 0x12]).unwrap();
        jpeg[posicao + 1] = 0x13;
        assert_eq!(orientacao_do_arquivo("image/jpeg", &jpeg), 1);
    }

    #[test]
    fn as_oito_orientacoes_levam_cada_pixel_visto_ao_pixel_certo_do_original() {
        for (orientacao, grade) in GRADES_VISTAS_PELO_FLUTTER {
            let linhas: Vec<&str> = grade.split('/').collect();
            let (largura, altura) = (
                u32::try_from(linhas[0].len()).unwrap(),
                u32::try_from(linhas.len()).unwrap(),
            );
            let (largura_original, _) = if orientacao >= 5 {
                (altura, largura)
            } else {
                (largura, altura)
            };
            for (y, linha) in linhas.iter().enumerate() {
                for (x, celula) in linha.chars().enumerate() {
                    let pedido = vista(
                        largura,
                        altura,
                        u32::try_from(x).unwrap(),
                        u32::try_from(y).unwrap(),
                        1,
                    );
                    let original = no_original(pedido, orientacao).unwrap();
                    let encontrada = original.y * largura_original + original.x;
                    assert_eq!(
                        char::from_digit(encontrada, 10),
                        Some(celula),
                        "orientação {orientacao}, pixel ({x}, {y})"
                    );
                }
            }
        }
    }

    #[test]
    fn recorte_maior_que_um_pixel_cobre_exatamente_os_pixels_do_original() {
        let (largura, altura) = (5u32, 4u32);
        for orientacao in 1..=8u8 {
            for lado in 1..=altura {
                for y in 0..=(altura - lado) {
                    for x in 0..=(largura - lado) {
                        let original =
                            no_original(vista(largura, altura, x, y, lado), orientacao).unwrap();
                        let (l, a) = if orientacao >= 5 {
                            (altura, largura)
                        } else {
                            (largura, altura)
                        };
                        let mut vistos = std::collections::BTreeSet::new();
                        for dy in 0..lado {
                            for dx in 0..lado {
                                vistos.insert(para_o_original(x + dx, y + dy, orientacao, l, a));
                            }
                        }
                        let esperados: std::collections::BTreeSet<_> = (original.y
                            ..original.y + original.lado)
                            .flat_map(|py| {
                                (original.x..original.x + original.lado).map(move |px| (px, py))
                            })
                            .collect();
                        assert_eq!(vistos, esperados, "o{orientacao} x{x} y{y} lado{lado}");
                    }
                }
            }
        }
    }

    #[test]
    fn recorte_que_passa_da_borda_e_encolhido_e_o_que_esta_fora_e_recusado() {
        assert_eq!(
            no_original(vista(10, 8, 6, 5, 9), 1),
            Some(RecorteNoOriginal {
                x: 6,
                y: 5,
                lado: 3
            })
        );
        assert_eq!(
            no_original(vista(10, 8, 7, 0, 9), 1),
            Some(RecorteNoOriginal {
                x: 7,
                y: 0,
                lado: 3
            })
        );
        assert_eq!(no_original(vista(10, 8, 10, 0, 1), 1), None);
        assert_eq!(no_original(vista(10, 8, 0, 8, 1), 1), None);
        assert_eq!(no_original(vista(10, 8, 0, 9, 1), 1), None);
        assert_eq!(no_original(vista(10, 8, 11, 0, 1), 1), None);
        assert_eq!(no_original(vista(10, 8, 0, 0, 0), 1), None);
        assert_eq!(no_original(vista(0, 0, 0, 0, 1), 6), None);
    }

    #[test]
    fn sem_rotacao_o_recorte_segue_como_a_pessoa_o_viu() {
        assert_eq!(
            no_original(vista(100, 60, 12, 7, 30), 1),
            Some(RecorteNoOriginal {
                x: 12,
                y: 7,
                lado: 30
            })
        );
    }

    fn com_bytes_apos_o_inicio(jpeg: &[u8], extra: &[u8]) -> Vec<u8> {
        let mut bytes = jpeg[..2].to_vec();
        bytes.extend(extra);
        bytes.extend(&jpeg[2..]);
        bytes
    }

    #[test]
    fn marcadores_soltos_e_preenchimento_antes_do_exif_sao_pulados() {
        let base = jpeg_com_orientacao(6, true);
        let extras: [&[u8]; 7] = [
            &[0xFF],
            &[0xFF, 0xFF],
            &[0xFF, 0x01],
            &[0xFF, 0xD0],
            &[0xFF, 0xD7],
            &[0xFF, 0xD8],
            &[0xFF, 0xFF, 0xFF, 0x01],
        ];
        for extra in extras {
            let jpeg = com_bytes_apos_o_inicio(&base, extra);
            assert_eq!(orientacao_do_arquivo("image/jpeg", &jpeg), 6, "{extra:?}");
        }
    }

    #[test]
    fn exif_depois_do_inicio_dos_dados_da_imagem_e_ignorado() {
        let base = jpeg_com_orientacao(6, true);
        let mut jpeg = vec![0xFF, 0xD8, 0xFF, 0xDA, 0x00, 0x02];
        jpeg.extend(&base[2..]);
        assert_eq!(orientacao_do_arquivo("image/jpeg", &jpeg), 1);
    }

    #[test]
    fn outro_segmento_app1_antes_do_exif_e_pulado() {
        let base = jpeg_com_orientacao(6, true);
        let xmp = b"http://ns.adobe.com/xap/1.0/\0<x/>";
        let mut extra = vec![0xFF, 0xE1];
        extra.extend(u16::try_from(xmp.len() + 2).unwrap().to_be_bytes());
        extra.extend(xmp);
        let jpeg = com_bytes_apos_o_inicio(&base, &extra);
        assert_eq!(orientacao_do_arquivo("image/jpeg", &jpeg), 6);
    }

    #[test]
    fn cada_erro_de_acesso_vira_o_erro_da_foto_de_mesmo_nome() {
        let pares = [
            (ErroDeAcesso::DadosInvalidos, ErroDaFoto::DadosInvalidos),
            (ErroDeAcesso::Credenciais, ErroDaFoto::Credenciais),
            (ErroDeAcesso::MuitasTentativas, ErroDaFoto::MuitasTentativas),
            (ErroDeAcesso::SemConexao, ErroDaFoto::SemConexao),
            (ErroDeAcesso::Servidor, ErroDaFoto::Servidor),
            (ErroDeAcesso::Recusado, ErroDaFoto::Recusado),
        ];
        for (acesso, foto) in pares {
            assert_eq!(ErroDaFoto::from(acesso), foto);
        }
    }

    #[tokio::test]
    async fn conferir_aceita_imagem_conhecida_ate_o_limite() {
        let arquivo = Temporario::com("a.png", &png());
        assert_eq!(conferir_foto_de_perfil(arquivo.texto()).await, Ok(()));
        let limite = Temporario::com("limite.png", &png());
        std::fs::OpenOptions::new()
            .write(true)
            .open(&limite.0)
            .unwrap()
            .set_len(9 * 1024 * 1024)
            .unwrap();
        assert_eq!(conferir_foto_de_perfil(limite.texto()).await, Ok(()));
    }

    #[tokio::test]
    async fn conferir_recusa_arquivo_inexistente_grande_demais_ou_que_nao_e_imagem() {
        let grande = Temporario::com("grande.png", &png());
        std::fs::OpenOptions::new()
            .write(true)
            .open(&grande.0)
            .unwrap()
            .set_len(9 * 1024 * 1024 + 1)
            .unwrap();
        let texto = Temporario::com("nota.png", b"isto nao e uma imagem");
        assert_eq!(
            conferir_foto_de_perfil("/nao/existe/foto.png".into()).await,
            Err(ErroDaFoto::ArquivoIndisponivel)
        );
        assert_eq!(
            conferir_foto_de_perfil(grande.texto()).await,
            Err(ErroDaFoto::ArquivoGrande)
        );
        assert_eq!(
            conferir_foto_de_perfil(texto.texto()).await,
            Err(ErroDaFoto::FormatoNaoSuportado)
        );
    }

    #[tokio::test]
    async fn arquivo_inexistente_ou_pasta_nao_sobe_nada() {
        let (_serie, servidor) = preparar(api_de_foto).await;
        let pasta = std::env::temp_dir().to_string_lossy().into_owned();
        for caminho in ["/nao/existe/foto.png".to_owned(), pasta] {
            assert_eq!(
                enviar_foto_de_perfil(caminho, vista(10, 10, 0, 0, 10)).await,
                Err(ErroDaFoto::ArquivoIndisponivel)
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn arquivo_acima_de_9_mib_e_recusado_antes_do_envio() {
        let (_serie, servidor) = preparar(api_de_foto).await;
        let arquivo = Temporario::com("grande.png", &png());
        let aberto = std::fs::OpenOptions::new()
            .write(true)
            .open(&arquivo.0)
            .unwrap();
        aberto.set_len(9 * 1024 * 1024 + 1).unwrap();
        assert_eq!(
            enviar_foto_de_perfil(arquivo.texto(), vista(10, 10, 0, 0, 10)).await,
            Err(ErroDaFoto::ArquivoGrande)
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn arquivo_com_exatamente_9_mib_passa_na_conferencia_de_tamanho() {
        let (_serie, servidor) = preparar(api_de_foto).await;
        let arquivo = Temporario::com("limite.png", &png());
        let aberto = std::fs::OpenOptions::new()
            .write(true)
            .open(&arquivo.0)
            .unwrap();
        aberto.set_len(9 * 1024 * 1024).unwrap();
        assert_eq!(
            ler_arquivo(&arquivo.texto()).await.map(|bytes| bytes.len()),
            Ok(9 * 1024 * 1024)
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn arquivo_que_nao_e_imagem_conhecida_e_recusado_antes_do_envio() {
        let (_serie, servidor) = preparar(api_de_foto).await;
        let arquivo = Temporario::com("nota.png", b"isto nao e uma imagem");
        assert_eq!(
            enviar_foto_de_perfil(arquivo.texto(), vista(10, 10, 0, 0, 10)).await,
            Err(ErroDaFoto::FormatoNaoSuportado)
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn recorte_fora_da_imagem_e_recusado_antes_do_envio() {
        let (_serie, servidor) = preparar(api_de_foto).await;
        let arquivo = Temporario::com("a.png", &png());
        assert_eq!(
            enviar_foto_de_perfil(arquivo.texto(), vista(10, 10, 10, 0, 5)).await,
            Err(ErroDaFoto::DadosInvalidos)
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn foto_vai_em_data_uri_com_o_recorte_e_depois_o_avatar_troca() {
        let (_serie, servidor) = preparar(api_de_foto).await;
        let bytes = png();
        let arquivo = Temporario::com("a.png", &bytes);
        assert_eq!(
            enviar_foto_de_perfil(arquivo.texto(), vista(100, 60, 12, 7, 30)).await,
            Ok(format!("{}/uploads/novo.webp", servidor.endereco))
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 2);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("POST", "/api/profile/foto")
        );
        assert_eq!(
            corpo_de(&recebidos[0]),
            json!({
                "imagem": format!("data:image/png;base64,{}", STANDARD.encode(&bytes)),
                "recorte": {"x": 12, "y": 7, "lado": 30},
            })
        );
        assert_eq!(
            (recebidos[1].metodo.as_str(), recebidos[1].caminho.as_str()),
            ("PATCH", "/api/profile")
        );
        assert_eq!(
            corpo_de(&recebidos[1]),
            json!({"avatarUrl": "/uploads/novo.webp"})
        );
    }

    #[tokio::test]
    async fn jpeg_girado_manda_ao_servidor_o_recorte_nas_coordenadas_do_original() {
        let (_serie, servidor) = preparar(api_de_foto).await;
        let arquivo = Temporario::com("celular.jpg", &CABECALHO_REAL_DE_JPEG_GIRADO);
        assert!(
            enviar_foto_de_perfil(arquivo.texto(), vista(20, 40, 2, 10, 5))
                .await
                .is_ok()
        );
        let corpo = corpo_de(&servidor.recebidos()[0]);
        assert_eq!(corpo["recorte"], json!({"x": 10, "y": 13, "lado": 5}));
        assert!(corpo["imagem"]
            .as_str()
            .unwrap()
            .starts_with("data:image/jpeg;base64,"));
    }

    #[tokio::test]
    async fn recusas_do_servidor_viram_o_motivo_certo_e_o_avatar_nao_troca() {
        let casos = [
            (413, ErroDaFoto::ArquivoGrande),
            (422, ErroDaFoto::ImagemRecusada),
            (429, ErroDaFoto::MuitasTentativas),
            (400, ErroDaFoto::DadosInvalidos),
            (500, ErroDaFoto::Servidor),
        ];
        for (status, esperado) in casos {
            let (_serie, servidor) = preparar(move |recebido| match recebido.metodo.as_str() {
                "POST" => Resposta::com(status, r#"{"error":"x"}"#),
                _ => Resposta::com(401, RECUSADO),
            })
            .await;
            let arquivo = Temporario::com("a.png", &png());
            assert_eq!(
                enviar_foto_de_perfil(arquivo.texto(), vista(10, 10, 0, 0, 10)).await,
                Err(esperado),
                "status {status}"
            );
            assert_eq!(
                servidor.quantos("PATCH", "/api/profile"),
                0,
                "status {status}"
            );
        }
    }

    #[tokio::test]
    async fn se_a_troca_do_avatar_falha_depois_do_envio_o_erro_chega() {
        let (_serie, servidor) = preparar(|recebido| match recebido.metodo.as_str() {
            "POST" => Resposta::com(200, FOTO_ENVIADA),
            "PATCH" => Resposta::com(500, r#"{"error":"x"}"#),
            _ => Resposta::com(401, RECUSADO),
        })
        .await;
        let arquivo = Temporario::com("a.png", &png());
        assert_eq!(
            enviar_foto_de_perfil(arquivo.texto(), vista(10, 10, 0, 0, 10)).await,
            Err(ErroDaFoto::Servidor)
        );
        assert_eq!(servidor.quantos("POST", "/api/profile/foto"), 1);
    }

    #[tokio::test]
    async fn sem_sessao_aberta_a_foto_nao_sobe() {
        let (_serie, servidor) = preparar(api_de_foto).await;
        sessao().take();
        let arquivo = Temporario::com("a.png", &png());
        assert_eq!(
            enviar_foto_de_perfil(arquivo.texto(), vista(10, 10, 0, 0, 10)).await,
            Err(ErroDaFoto::Credenciais)
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn remover_a_foto_manda_avatar_nulo() {
        let (_serie, servidor) = preparar(api_de_foto).await;
        assert_eq!(remover_foto_de_perfil().await, Ok(()));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("PATCH", "/api/profile")
        );
        assert_eq!(corpo_de(&recebidos[0]), json!({"avatarUrl": null}));
    }

    #[tokio::test]
    async fn remover_a_foto_com_o_servidor_fora_devolve_o_erro() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(500, r#"{"error":"x"}"#)).await;
        assert_eq!(remover_foto_de_perfil().await, Err(ErroDaFoto::Servidor));
    }
}
