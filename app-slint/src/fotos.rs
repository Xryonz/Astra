use crate::fonte::Fonte;
use crate::miniaturas::Miniaturas;
use crate::{Fotos, Miniatura, Principal};
use slint::{ComponentHandle, Image};
use std::cell::RefCell;
use std::rc::Rc;

const LADO: u32 = 112;
const GUARDADAS: usize = 300;
const MARCA_DE_EMBLEMA: &str = "emblema ";

pub fn ligar(tela: &Principal) {
    let guardadas = Rc::new(RefCell::new(Miniaturas::com_capacidade(
        tela.as_weak(),
        |tela, chave, miniatura| {
            tela.global::<Fotos>()
                .invoke_chegou(chave, miniatura.figura)
        },
        GUARDADAS,
    )));
    let fotos = tela.global::<Fotos>();

    let pedidas = guardadas.clone();
    fotos.on_de(move |endereco, redonda, _| pedir(&mut pedidas.borrow_mut(), &endereco, redonda));

    let (chegadas, fraca) = (guardadas.clone(), tela.as_weak());
    fotos.on_chegou(move |chave, figura| {
        chegadas.borrow_mut().guardar(&chave, pronta(figura));
        if let Some(tela) = fraca.upgrade() {
            redesenhar(&tela);
        }
    });

    let fraca = tela.as_weak();
    fotos.on_tentar_de_novo(move || {
        guardadas.borrow_mut().esquecer_as_falhas();
        if let Some(tela) = fraca.upgrade() {
            redesenhar(&tela);
        }
    });
}

fn redesenhar(tela: &Principal) {
    let fotos = tela.global::<Fotos>();
    fotos.set_versao(fotos.get_versao().wrapping_add(1));
}

fn pronta(figura: Image) -> Miniatura {
    Miniatura {
        pronta: true,
        falhou: figura.size().width == 0,
        figura,
        anima: false,
    }
}

fn pedir(guardadas: &mut Miniaturas, endereco: &str, redonda: bool) -> Image {
    if endereco.is_empty() {
        return Image::default();
    }
    let (chave, fonte) = if redonda {
        (endereco.to_owned(), Fonte::Retrato(endereco.into()))
    } else {
        (
            format!("{MARCA_DE_EMBLEMA}{endereco}"),
            Fonte::Emblema(endereco.into()),
        )
    };
    if let Some(guardada) = guardadas.guardada(&chave) {
        return guardada.figura;
    }
    guardadas.pedir(&chave, fonte, (LADO, LADO));
    Image::default()
}
