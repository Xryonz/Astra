use crate::miniaturas;
use astra_nucleo::api::foto_de_perfil::RecorteNaVista;
use image::{DynamicImage, ImageDecoder, ImageFormat, ImageReader};
use slint::{Rgba8Pixel, SharedPixelBuffer};
use std::io::Cursor;

pub const ZOOM_MINIMO: f32 = 1.0;
pub const ZOOM_MAXIMO: f32 = 4.0;
const LADO_DA_PREVIA: u32 = 2048;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Enquadramento {
    largura: u32,
    altura: u32,
    centro_x: f32,
    centro_y: f32,
    zoom: f32,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Quadro {
    pub x: f32,
    pub y: f32,
    pub largura: f32,
    pub altura: f32,
}

impl Enquadramento {
    pub fn novo(largura: u32, altura: u32) -> Option<Self> {
        (largura > 0 && altura > 0).then(|| Self {
            largura,
            altura,
            centro_x: largura as f32 / 2.0,
            centro_y: altura as f32 / 2.0,
            zoom: ZOOM_MINIMO,
        })
    }

    pub fn zoom(&self) -> f32 {
        self.zoom
    }

    pub fn mover(&mut self, x: f32, y: f32) {
        let lado = self.lado();
        self.centro_x += x * lado;
        self.centro_y += y * lado;
        self.conter();
    }

    pub fn aproximar(&mut self, quanto: f32) {
        self.zoom = (self.zoom + quanto).clamp(ZOOM_MINIMO, ZOOM_MAXIMO);
        self.conter();
    }

    pub fn quadro(&self) -> Quadro {
        let lado = self.lado();
        Quadro {
            x: 0.5 - self.centro_x / lado,
            y: 0.5 - self.centro_y / lado,
            largura: self.largura as f32 / lado,
            altura: self.altura as f32 / lado,
        }
    }

    pub fn recorte(&self) -> RecorteNaVista {
        let menor = self.largura.min(self.altura);
        let lado = (self.lado().round() as u32).clamp(1, menor);
        let canto = |centro: f32, limite: u32| {
            ((centro - lado as f32 / 2.0).round().max(0.0) as u32).min(limite - lado)
        };
        RecorteNaVista {
            largura: self.largura,
            altura: self.altura,
            x: canto(self.centro_x, self.largura),
            y: canto(self.centro_y, self.altura),
            lado,
        }
    }

    fn lado(&self) -> f32 {
        self.largura.min(self.altura) as f32 / self.zoom
    }

    fn conter(&mut self) {
        let meio = self.lado() / 2.0;
        self.centro_x = self.centro_x.clamp(meio, self.largura as f32 - meio);
        self.centro_y = self.centro_y.clamp(meio, self.altura as f32 - meio);
    }
}

pub struct Previa {
    pub pixels: SharedPixelBuffer<Rgba8Pixel>,
    pub largura: u32,
    pub altura: u32,
}

pub fn previa(bytes: &[u8]) -> Option<Previa> {
    let leitor = ImageReader::new(Cursor::new(bytes))
        .with_guessed_format()
        .ok()?;
    let formato = leitor.format()?;
    if !matches!(
        formato,
        ImageFormat::Png | ImageFormat::Jpeg | ImageFormat::Gif | ImageFormat::WebP
    ) {
        return None;
    }
    let mut decodificador = leitor.into_decoder().ok()?;
    let mut limites = miniaturas::limites();
    let (cru_largura, cru_altura) = decodificador.dimensions();
    limites.check_dimensions(cru_largura, cru_altura).ok()?;
    limites.reserve(decodificador.total_bytes()).ok()?;
    let orientacao = match formato {
        ImageFormat::Jpeg => decodificador.orientation().ok(),
        _ => None,
    };
    let mut imagem = DynamicImage::from_decoder(decodificador).ok()?;
    if let Some(orientacao) = orientacao {
        imagem.apply_orientation(orientacao);
    }
    let (largura, altura) = (imagem.width(), imagem.height());
    Some(Previa {
        pixels: miniaturas::reduzir(imagem, Some((LADO_DA_PREVIA, LADO_DA_PREVIA))),
        largura,
        altura,
    })
}

#[cfg(test)]
mod testes {
    use super::*;

    fn deitada() -> Enquadramento {
        Enquadramento::novo(400, 200).unwrap()
    }

    fn recorte(x: u32, y: u32, lado: u32) -> RecorteNaVista {
        RecorteNaVista {
            largura: 400,
            altura: 200,
            x,
            y,
            lado,
        }
    }

    #[test]
    fn comeca_no_meio_cobrindo_o_lado_menor() {
        assert_eq!(deitada().recorte(), recorte(100, 0, 200));
        assert_eq!(
            deitada().quadro(),
            Quadro {
                x: -0.5,
                y: 0.0,
                largura: 2.0,
                altura: 1.0
            }
        );
    }

    #[test]
    fn mover_anda_em_fracoes_da_vista_e_para_nas_bordas() {
        let mut enquadramento = deitada();
        enquadramento.mover(0.25, 0.25);
        assert_eq!(enquadramento.recorte(), recorte(150, 0, 200));
        enquadramento.mover(9.0, -9.0);
        assert_eq!(enquadramento.recorte(), recorte(200, 0, 200));
        enquadramento.mover(-9.0, 0.0);
        assert_eq!(enquadramento.recorte(), recorte(0, 0, 200));
    }

    #[test]
    fn aproximar_encolhe_o_quadrado_sem_passar_de_quatro_vezes() {
        let mut enquadramento = deitada();
        enquadramento.aproximar(1.0);
        assert_eq!(enquadramento.recorte(), recorte(150, 50, 100));
        enquadramento.aproximar(9.0);
        assert_eq!(enquadramento.zoom(), ZOOM_MAXIMO);
        assert_eq!(enquadramento.recorte(), recorte(175, 75, 50));
        enquadramento.aproximar(-9.0);
        assert_eq!(enquadramento.zoom(), ZOOM_MINIMO);
        assert_eq!(enquadramento.recorte(), recorte(100, 0, 200));
    }

    #[test]
    fn afastar_na_borda_traz_o_quadrado_de_volta_para_dentro() {
        let mut enquadramento = deitada();
        enquadramento.aproximar(3.0);
        enquadramento.mover(9.0, 9.0);
        assert_eq!(enquadramento.recorte(), recorte(350, 150, 50));
        enquadramento.aproximar(-3.0);
        assert_eq!(enquadramento.recorte(), recorte(200, 0, 200));
    }

    #[test]
    fn imagem_sem_tamanho_nao_tem_enquadramento() {
        assert_eq!(Enquadramento::novo(0, 10), None);
        assert_eq!(Enquadramento::novo(10, 0), None);
    }

    fn jpeg_deitado(orientacao: u8) -> Vec<u8> {
        let mut jpeg = Vec::new();
        DynamicImage::ImageRgb8(image::RgbImage::new(40, 20))
            .write_to(&mut Cursor::new(&mut jpeg), ImageFormat::Jpeg)
            .unwrap();
        let exif = [
            0xff, 0xe1, 0x00, 0x22, b'E', b'x', b'i', b'f', 0, 0, b'M', b'M', 0, 0x2a, 0, 0, 0, 8,
            0, 1, 0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, orientacao, 0, 0, 0, 0, 0, 0,
        ];
        jpeg.splice(2..2, exif);
        jpeg
    }

    #[test]
    fn a_previa_fica_em_pe_conforme_o_exif_do_jpeg() {
        let reta = previa(&jpeg_deitado(1)).unwrap();
        assert_eq!((reta.largura, reta.altura), (40, 20));
        let girada = previa(&jpeg_deitado(6)).unwrap();
        assert_eq!((girada.largura, girada.altura), (20, 40));
        assert_eq!((girada.pixels.width(), girada.pixels.height()), (20, 40));
    }

    #[test]
    fn a_previa_encolhe_so_os_pixels_e_guarda_o_tamanho_original() {
        let mut png = Vec::new();
        DynamicImage::ImageRgb8(image::RgbImage::new(4096, 1024))
            .write_to(&mut Cursor::new(&mut png), ImageFormat::Png)
            .unwrap();
        let grande = previa(&png).unwrap();
        assert_eq!((grande.largura, grande.altura), (4096, 1024));
        assert_eq!((grande.pixels.width(), grande.pixels.height()), (2048, 512));
    }

    #[test]
    fn arquivo_que_nao_e_imagem_nao_tem_previa() {
        assert!(previa(b"nao sou imagem").is_none());
    }
}
