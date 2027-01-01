use crate::fonte::Fonte;
use crate::{tocador, Acoes, Miniatura, Principal};
use image::{DynamicImage, ImageFormat, ImageReader, Limits};
use slint::{ComponentHandle, Image, Rgba8Pixel, SharedPixelBuffer, SharedString};
use std::collections::VecDeque;
use std::io::Cursor;
use std::sync::mpsc::{channel, Sender};
use std::sync::{Arc, Mutex, PoisonError};

const GUARDADAS: usize = 40;
const TRABALHADORES: usize = 4;
const LADO_MAXIMO: u32 = 8192;
const MEMORIA_MAXIMA: u64 = 256 * 1024 * 1024;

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
}

impl Miniaturas {
    pub fn new(tela: slint::Weak<Principal>, entrega: Entrega) -> Self {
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
        if self.guardadas.len() > GUARDADAS {
            self.guardadas.pop_front();
        }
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
    leitor.limits(limites());
    Some(Decodificada {
        pixels: reduzir(leitor.decode().ok()?, caixa),
        anima: tocador::anima(&bytes),
    })
}
