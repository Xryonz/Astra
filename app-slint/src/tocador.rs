use crate::fonte::Fonte;
use crate::miniaturas::{limites, reduzir};
use crate::{Acoes, Principal};
use image::codecs::gif::GifDecoder;
use image::codecs::png::PngDecoder;
use image::codecs::webp::WebPDecoder;
use image::{AnimationDecoder, DynamicImage, Frames, ImageDecoder, ImageFormat, ImageReader};
use slint::{ComponentHandle, Image, Rgba8Pixel, SharedPixelBuffer};
use std::io::Cursor;
use std::sync::mpsc::{channel, Receiver, RecvTimeoutError, Sender};
use std::sync::Arc;
use std::time::{Duration, Instant};

const ATRASO_NAO_DITO: Duration = Duration::from_millis(100);
const ATRASO_MINIMO: Duration = Duration::from_millis(20);

pub struct Tocador {
    pub chave: String,
    pub inteiro: bool,
    _ligado: Sender<()>,
}

impl Tocador {
    pub fn ligar(
        tela: slint::Weak<Principal>,
        chave: &str,
        fonte: Fonte,
        caixa: Option<(u32, u32)>,
    ) -> Self {
        let (ligado, parada) = channel();
        let de = chave.to_string();
        std::thread::spawn(move || {
            let Some(bytes) = fonte.ler() else {
                return;
            };
            tocar(&bytes, caixa, &parada, |pixels| {
                let de = de.clone();
                tela.upgrade_in_event_loop(move |tela| {
                    let quadro = Image::from_rgba8(pixels);
                    tela.global::<Acoes>()
                        .invoke_quadro_chegou(de.into(), quadro);
                })
                .is_ok()
            });
        });
        Self {
            chave: chave.into(),
            inteiro: caixa.is_none(),
            _ligado: ligado,
        }
    }
}

pub fn anima(bytes: &Arc<[u8]>) -> bool {
    quadros(bytes).is_some_and(|mut quadros| quadros.nth(1).is_some())
}

fn quadros(bytes: &Arc<[u8]>) -> Option<Frames<'static>> {
    let leitor = ImageReader::new(Cursor::new(bytes.clone()))
        .with_guessed_format()
        .ok()?;
    let formato = leitor.format()?;
    let arquivo = leitor.into_inner();
    match formato {
        ImageFormat::Gif => {
            let mut gif = GifDecoder::new(arquivo).ok()?;
            gif.set_limits(limites()).ok()?;
            Some(gif.into_frames())
        }
        ImageFormat::WebP => {
            let mut webp = WebPDecoder::new(arquivo).ok()?;
            webp.set_limits(limites()).ok()?;
            webp.has_animation().then(|| webp.into_frames())
        }
        ImageFormat::Png => {
            let png = PngDecoder::with_limits(arquivo, limites()).ok()?;
            if !png.is_apng().ok()? {
                return None;
            }
            Some(png.apng().ok()?.into_frames())
        }
        _ => None,
    }
}

fn atraso(pedido: Duration) -> Duration {
    if pedido.is_zero() {
        ATRASO_NAO_DITO
    } else {
        pedido.max(ATRASO_MINIMO)
    }
}

fn tocar(
    bytes: &Arc<[u8]>,
    caixa: Option<(u32, u32)>,
    parada: &Receiver<()>,
    mut mostrar: impl FnMut(SharedPixelBuffer<Rgba8Pixel>) -> bool,
) -> Option<()> {
    let mut prazo = Instant::now();
    loop {
        let mut mostrados = 0;
        for quadro in quadros(bytes)? {
            let quadro = quadro.ok()?;
            let duracao = atraso(quadro.delay().into());
            let pixels = reduzir(DynamicImage::ImageRgba8(quadro.into_buffer()), caixa);
            let espera = prazo.saturating_duration_since(Instant::now());
            if parada.recv_timeout(espera) != Err(RecvTimeoutError::Timeout) || !mostrar(pixels) {
                return Some(());
            }
            prazo = Instant::now() + duracao;
            mostrados += 1;
        }
        if mostrados < 2 {
            return Some(());
        }
    }
}

#[cfg(test)]
mod testes {
    use super::*;
    use image::codecs::gif::GifEncoder;
    use image::{Delay, Frame, Rgba, RgbaImage};
    use std::fs::File;

    #[test]
    fn toca_em_volta_no_tamanho_da_caixa_e_para_quando_o_tocador_sai() {
        let caminho =
            std::env::temp_dir().join(format!("astra-tocador-{}.gif", std::process::id()));
        let quadros = [0u8, 255].map(|tom| {
            let pintado = RgbaImage::from_pixel(8, 4, Rgba([tom, tom, tom, 255]));
            Frame::from_parts(pintado, 0, 0, Delay::from_numer_denom_ms(20, 1))
        });
        let mut gif = GifEncoder::new(File::create(&caminho).unwrap());
        gif.encode_frames(quadros).unwrap();
        drop(gif);
        let bytes: Arc<[u8]> = std::fs::read(&caminho).unwrap().into();

        let (_ligado, parada) = channel();
        let mut vistos = Vec::new();
        tocar(&bytes, Some((4, 4)), &parada, |pixels| {
            vistos.push((pixels.width(), pixels.height()));
            vistos.len() < 5
        });
        assert_eq!(vistos, vec![(4, 2); 5]);

        let (ligado, parada) = channel::<()>();
        drop(ligado);
        let mut depois_de_sair = 0;
        tocar(&bytes, None, &parada, |_| {
            depois_de_sair += 1;
            true
        });
        assert_eq!(depois_de_sair, 0);
        std::fs::remove_file(&caminho).unwrap();
    }
}
