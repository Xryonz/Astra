use arboard::{Clipboard, ImageData};
use image::{ImageFormat, RgbaImage};
use std::io::Cursor;
use std::path::PathBuf;

pub enum Colado {
    Arquivos(Vec<PathBuf>),
    Imagem(Vec<u8>),
    Nada,
}

pub fn ler() -> Colado {
    let Ok(mut area) = Clipboard::new() else {
        return Colado::Nada;
    };
    if let Ok(arquivos) = area.get().file_list() {
        if !arquivos.is_empty() {
            return Colado::Arquivos(arquivos);
        }
    }
    if area.get_text().is_ok_and(|texto| !texto.is_empty()) {
        return Colado::Nada;
    }
    area.get_image()
        .ok()
        .and_then(em_png)
        .map_or(Colado::Nada, Colado::Imagem)
}

fn em_png(imagem: ImageData) -> Option<Vec<u8>> {
    let largura = u32::try_from(imagem.width).ok()?;
    let altura = u32::try_from(imagem.height).ok()?;
    let pixels = RgbaImage::from_raw(largura, altura, imagem.bytes.into_owned())?;
    let mut saida = Cursor::new(Vec::new());
    pixels.write_to(&mut saida, ImageFormat::Png).ok()?;
    Some(saida.into_inner())
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn pixels_colados_viram_png_do_mesmo_tamanho_e_cor() {
        let colada = ImageData {
            width: 3,
            height: 2,
            bytes: [10, 20, 30, 255].repeat(6).into(),
        };
        let png = em_png(colada).unwrap();
        let lida = image::load_from_memory(&png).unwrap().into_rgba8();
        assert_eq!(lida.dimensions(), (3, 2));
        assert_eq!(lida.get_pixel(2, 1).0, [10, 20, 30, 255]);
    }
}
