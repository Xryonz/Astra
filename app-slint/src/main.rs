mod canais;
mod conversa;
mod exemplo;

use canais::Lista;
use slint::fontique_012::fontique::GenericFamily;
use slint::{ComponentHandle, ModelRc, Timer, VecModel};
use std::cell::RefCell;
use std::rc::Rc;
use std::time::Duration;

slint::include_modules!();

fn main() -> Result<(), slint::PlatformError> {
    let tela = Principal::new()?;
    preferir_emoji_colorido();
    let historico = exemplo::mensagens();
    let mensagens = Rc::new(VecModel::from(conversa::linhas(&historico)));
    let ultima = RefCell::new(historico.last().cloned());
    let lista = Rc::new(RefCell::new(Lista::nova(exemplo::categorias())));
    let membros = exemplo::membros();

    tela.set_constelacoes(ModelRc::new(VecModel::from(exemplo::constelacoes())));
    tela.set_online(membros.iter().filter(|membro| membro.online).count() as i32);
    tela.set_membros(ModelRc::new(VecModel::from(membros)));
    tela.set_eu(exemplo::eu());
    tela.set_mensagens(ModelRc::from(mensagens.clone()));
    tela.set_grupos(lista.borrow().modelo());
    abrir_canal(&tela, "geral", &mut lista.borrow_mut());

    let fraca = tela.as_weak();
    tela.on_constelacao_escolhida(move |indice| {
        if let Some(tela) = fraca.upgrade() {
            tela.set_constelacao(indice);
        }
    });

    let fraca = tela.as_weak();
    let dos_canais = lista.clone();
    tela.on_canal_escolhido(move |id| {
        if let Some(tela) = fraca.upgrade() {
            abrir_canal(&tela, &id, &mut dos_canais.borrow_mut());
        }
    });

    let fraca = tela.as_weak();
    tela.on_alternar_categoria(move |indice| {
        if let Some(tela) = fraca.upgrade() {
            let mut lista = lista.borrow_mut();
            let categoria = &mut lista.categorias[indice as usize];
            categoria.recolhida = !categoria.recolhida;
            lista.atualizar(&tela.get_canal());
        }
    });

    tela.set_digitando(exemplo::digitando().into());
    tela.on_limitar(|texto| conversa::limitar(&texto).into());

    let fraca = tela.as_weak();
    tela.on_enviar(move |texto| {
        if texto.trim().is_empty() {
            return;
        }
        let mut ultima = ultima.borrow_mut();
        let nova = exemplo::enviada(ultima.as_ref(), texto.trim());
        mensagens.push(conversa::linha(ultima.as_ref(), &nova));
        *ultima = Some(nova);
        if let Some(tela) = fraca.upgrade() {
            tela.invoke_ir_para_o_fim();
        }
    });

    let fraca = tela.as_weak();
    Timer::single_shot(Duration::from_millis(50), move || {
        if let Some(tela) = fraca.upgrade() {
            tela.invoke_ir_para_o_fim();
        }
    });

    tela.run()
}

fn preferir_emoji_colorido() {
    let mut fontes = slint::fontique_012::shared_collection();
    let Some(emoji) = fontes.family_id("Noto Color Emoji") else {
        return;
    };
    let mut familias: Vec<_> = fontes
        .generic_families(GenericFamily::SansSerif)
        .take(1)
        .collect();
    familias.push(emoji);
    for generica in [
        GenericFamily::SansSerif,
        GenericFamily::SystemUi,
        GenericFamily::UiSansSerif,
    ] {
        fontes.set_generic_families(generica, familias.iter().copied());
    }
}

fn abrir_canal(tela: &Principal, id: &str, lista: &mut Lista) {
    let canal = lista
        .categorias
        .iter_mut()
        .flat_map(|categoria| categoria.canais.iter_mut())
        .find(|canal| canal.id == id && !canal.voz);
    if let Some(canal) = canal {
        canal.nao_lidas = 0;
        tela.set_titulo(canal.nome.clone());
        tela.set_canal(canal.id.clone());
        lista.atualizar(id);
    }
}
