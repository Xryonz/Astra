mod exemplo;
mod fala;

use slint::fontique_012::fontique::GenericFamily;
use slint::{ComponentHandle, Model, ModelRc, Timer, VecModel};
use std::rc::Rc;
use std::time::Duration;

slint::include_modules!();

fn main() -> Result<(), slint::PlatformError> {
    let tela = Principal::new()?;
    preferir_emoji_colorido();
    let mensagens = Rc::new(VecModel::from(exemplo::mensagens()));
    let grupos = exemplo::grupos();

    tela.set_constelacoes(ModelRc::new(VecModel::from(exemplo::constelacoes())));
    tela.set_membros(ModelRc::new(VecModel::from(exemplo::membros())));
    tela.set_mensagens(ModelRc::from(mensagens.clone()));
    abrir_canal(&tela, "geral", &grupos);
    tela.set_grupos(ModelRc::new(VecModel::from(grupos.clone())));

    let fraca = tela.as_weak();
    tela.on_constelacao_escolhida(move |indice| {
        if let Some(tela) = fraca.upgrade() {
            tela.set_constelacao(indice);
        }
    });

    let fraca = tela.as_weak();
    tela.on_canal_escolhido(move |id| {
        if let Some(tela) = fraca.upgrade() {
            abrir_canal(&tela, &id, &grupos);
        }
    });

    let fraca = tela.as_weak();
    tela.on_enviar(move |texto| {
        mensagens.push(exemplo::mensagem(
            "",
            "Pessoa de Teste",
            "agora",
            &texto,
            false,
        ));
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

fn abrir_canal(tela: &Principal, id: &str, grupos: &[GrupoDeCanais]) {
    let canal = grupos
        .iter()
        .flat_map(|grupo| grupo.canais.iter())
        .find(|canal| canal.id == id && !canal.voz);
    if let Some(canal) = canal {
        tela.set_titulo(format!("# {}", canal.nome).into());
        tela.set_canal(canal.id);
    }
}
