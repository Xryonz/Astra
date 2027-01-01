use crate::fonte::Fonte;
use crate::{tocador, Acoes, Miniatura, Principal};
use astra_nucleo::api::foto_de_perfil::RecorteNaVista;
use image::imageops::FilterType;
use image::{DynamicImage, ImageFormat, ImageReader, Limits, RgbaImage};
use slint::{ComponentHandle, Image, Rgba8Pixel, SharedPixelBuffer, SharedString};
use std::collections::VecDeque;
use std::io::Cursor;
use std::sync::mpsc::{channel, Sender};
use std::sync::{Arc, Mutex, PoisonError};

const GUARDADAS: usize = 40;
const TRABALHADORES: usize = 4;
const LADO_MAXIMO: u32 = 8192;
const MEMORIA_MAXIMA: u64 = 256 * 1024 * 1024;
const LADO_MAXIMO_DA_FOTO: u32 = 4096;
const MEMORIA_MAXIMA_DA_FOTO: u64 = 64 * 1024 * 1024;
const CAIXA_DA_CAPA: (u32, u32) = (1200, 800);
const LADO_DO_RETRATO_LOCAL: u32 = 128;

pub type Entrega = fn(&Principal, SharedString, Miniatura);

struct Pedido {
    chave: String,
    fonte: Fonte,
    caixa: Option<(u32, u32)>,
}

struct Decodificada {
    pixels: SharedPixelBuffer<Rgba8Pixel>,
    anima: bool,
}

pub struct Miniaturas {
    guardadas: VecDeque<(String, Miniatura)>,
    pedidos: Sender<Pedido>,
    capacidade: usize,
}

impl Miniaturas {
    pub fn new(tela: slint::Weak<Principal>, entrega: Entrega) -> Self {
        Self::com_capacidade(tela, entrega, GUARDADAS)
    }

    pub fn com_capacidade(
        tela: slint::Weak<Principal>,
        entrega: Entrega,
        capacidade: usize,
    ) -> Self {
        let (pedidos, fila) = channel::<Pedido>();
        let fila = Arc::new(Mutex::new(fila));
        for _ in 0..TRABALHADORES {
            let (fila, tela) = (fila.clone(), tela.clone());
            std::thread::spawn(move || loop {
                let recebido = fila.lock().unwrap_or_else(PoisonError::into_inner).recv();
                let Ok(pedido) = recebido else {
                    break;
                };
                let feita = decodificar(&pedido.fonte, pedido.caixa);
                let entregue =
                    tela.upgrade_in_event_loop(move |tela| entregar(&tela, pedido, feita, entrega));
                if entregue.is_err() {
                    break;
                }
            });
        }
        Self {
            guardadas: VecDeque::new(),
            pedidos,
            capacidade,
        }
    }

    pub fn guardada(&mut self, chave: &str) -> Option<Miniatura> {
        let posicao = self.guardadas.iter().position(|(de, _)| de == chave)?;
        let item = self.guardadas.remove(posicao)?;
        let miniatura = item.1.clone();
        self.guardadas.push_back(item);
        Some(miniatura)
    }

    pub fn pedir(&mut self, chave: &str, fonte: Fonte, caixa: (u32, u32)) {
        self.guardar(chave, Miniatura::default());
        self.enviar(chave, fonte, Some(caixa));
    }

    pub fn pedir_inteira(&self, chave: &str, fonte: Fonte) {
        self.enviar(chave, fonte, None);
    }

    pub fn guardar(&mut self, chave: &str, miniatura: Miniatura) {
        self.guardadas.retain(|(de, _)| de != chave);
        self.guardadas.push_back((chave.into(), miniatura));
        if self.guardadas.len() > self.capacidade {
            self.guardadas.pop_front();
        }
    }

    pub fn esquecer_as_falhas(&mut self) {
        self.guardadas.retain(|(_, miniatura)| !miniatura.falhou);
    }

    fn enviar(&self, chave: &str, fonte: Fonte, caixa: Option<(u32, u32)>) {
        let _ = self.pedidos.send(Pedido {
            chave: chave.into(),
            fonte,
            caixa,
        });
    }
}

fn entregar(tela: &Principal, pedido: Pedido, feita: Option<Decodificada>, entrega: Entrega) {
    let miniatura = match feita {
        Some(feita) => Miniatura {
            figura: Image::from_rgba8(feita.pixels),
            anima: feita.anima,
            pronta: true,
            falhou: false,
        },
        None => Miniatura {
            pronta: true,
            falhou: true,
            ..Default::default()
        },
    };
    if pedido.caixa.is_some() {
        entrega(tela, pedido.chave.into(), miniatura);
        return;
    }
    let acoes = tela.global::<Acoes>();
    if acoes.get_aberta() == pedido.chave.as_str() && !miniatura.falhou {
        acoes.set_figura_aberta(miniatura.figura);
    }
}

pub fn limites() -> Limits {
    let mut limites = Limits::default();
    limites.max_image_width = Some(LADO_MAXIMO);
    limites.max_image_height = Some(LADO_MAXIMO);
    limites.max_alloc = Some(MEMORIA_MAXIMA);
    limites
}

pub fn reduzir(
    mut imagem: DynamicImage,
    caixa: Option<(u32, u32)>,
) -> SharedPixelBuffer<Rgba8Pixel> {
    if let Some((largura, altura)) = caixa {
        if imagem.width() > largura || imagem.height() > altura {
            imagem = imagem.thumbnail(largura, altura);
        }
    }
    let rgba = imagem.into_rgba8();
    SharedPixelBuffer::clone_from_slice(rgba.as_raw(), rgba.width(), rgba.height())
}

fn decodificar(fonte: &Fonte, caixa: Option<(u32, u32)>) -> Option<Decodificada> {
    let bytes = fonte.ler()?;
    let mut leitor = ImageReader::new(Cursor::new(bytes.clone()))
        .with_guessed_format()
        .ok()?;
    if !matches!(
        leitor.format()?,
        ImageFormat::Png | ImageFormat::Jpeg | ImageFormat::Gif | ImageFormat::WebP
    ) {
        return None;
    }
    leitor.limits(match fonte {
        Fonte::Retrato(_) | Fonte::Emblema(_) | Fonte::Capa(_) => limites_da_foto(),
        _ => limites(),
    });
    let imagem = leitor.decode().ok()?;
    let pixels = match (fonte, caixa) {
        (Fonte::Retrato(_), Some((lado, _))) => em_circulo(quadrada(imagem, lado)),
        (Fonte::Emblema(_), Some((lado, _))) => quadrada(imagem, lado),
        _ => reduzir(imagem, caixa),
    };
    Some(Decodificada {
        pixels,
        anima: tocador::anima(&bytes),
    })
}

pub fn capa(endereco: String) -> Option<SharedPixelBuffer<Rgba8Pixel>> {
    decodificar(&Fonte::Capa(endereco), Some(CAIXA_DA_CAPA)).map(|feita| feita.pixels)
}

fn limites_da_foto() -> Limits {
    let mut limites = Limits::default();
    limites.max_image_width = Some(LADO_MAXIMO_DA_FOTO);
    limites.max_image_height = Some(LADO_MAXIMO_DA_FOTO);
    limites.max_alloc = Some(MEMORIA_MAXIMA_DA_FOTO);
    limites
}

pub fn retrato_do_recorte(
    previa: &SharedPixelBuffer<Rgba8Pixel>,
    vista: RecorteNaVista,
) -> Option<SharedPixelBuffer<Rgba8Pixel>> {
    let inteira = RgbaImage::from_raw(previa.width(), previa.height(), previa.as_bytes().to_vec())?;
    let na_previa = |medida: u32| {
        (u64::from(medida) * u64::from(previa.width()) / u64::from(vista.largura.max(1))) as u32
    };
    let lado = na_previa(vista.lado).max(1);
    let trecho = DynamicImage::ImageRgba8(inteira).crop_imm(
        na_previa(vista.x),
        na_previa(vista.y),
        lado,
        lado,
    );
    Some(em_circulo(quadrada(trecho, LADO_DO_RETRATO_LOCAL)))
}

fn quadrada(imagem: DynamicImage, lado: u32) -> SharedPixelBuffer<Rgba8Pixel> {
    reduzir(
        imagem.resize_to_fill(lado, lado, FilterType::Triangle),
        None,
    )
}

fn em_circulo(mut pixels: SharedPixelBuffer<Rgba8Pixel>) -> SharedPixelBuffer<Rgba8Pixel> {
    let largura = pixels.width() as usize;
    let raio = pixels.width() as f32 / 2.0;
    for (posicao, pixel) in pixels.make_mut_slice().iter_mut().enumerate() {
        let x = (posicao % largura) as f32 + 0.5 - raio;
        let y = (posicao / largura) as f32 + 0.5 - raio;
        let cobertura = (raio - x.hypot(y) + 0.5).clamp(0.0, 1.0);
        pixel.a = (f32::from(pixel.a) * cobertura).round() as u8;
    }
    pixels
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn o_retrato_fica_redondo_e_o_emblema_fica_quadrado() {
        let larga = || DynamicImage::ImageRgb8(image::RgbImage::new(40, 20));
        let emblema = quadrada(larga(), 16);
        let retrato = em_circulo(quadrada(larga(), 16));
        let opacidade = |pixels: &SharedPixelBuffer<Rgba8Pixel>, x: usize, y: usize| {
            pixels.as_slice()[y * 16 + x].a
        };
        assert_eq!((retrato.width(), retrato.height()), (16, 16));
        assert_eq!(opacidade(&emblema, 0, 0), 255);
        assert_eq!(opacidade(&retrato, 0, 0), 0);
        assert_eq!(opacidade(&retrato, 8, 8), 255);
        assert_eq!(opacidade(&retrato, 8, 1), 255);
    }

    #[test]
    fn o_retrato_do_recorte_pega_o_trecho_escolhido_na_previa_reduzida() {
        let metades = image::RgbImage::from_fn(40, 20, |x, _| {
            image::Rgb(if x < 20 { [255, 0, 0] } else { [0, 0, 255] })
        });
        let previa = reduzir(DynamicImage::ImageRgb8(metades), None);
        let vista = RecorteNaVista {
            largura: 80,
            altura: 40,
            x: 40,
            y: 0,
            lado: 40,
        };
        let retrato = retrato_do_recorte(&previa, vista).unwrap();
        let lado = retrato.width() as usize;
        let meio = retrato.as_slice()[lado / 2 * lado + lado / 2];
        assert_eq!((meio.r, meio.b, meio.a), (0, 255, 255));
        assert_eq!(retrato.as_slice()[0].a, 0);
    }
}
