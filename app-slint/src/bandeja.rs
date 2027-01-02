use crate::{Bandeja, Dados, Principal, Voz};
use slint::winit_030::winit::window::UserAttentionType;
use slint::winit_030::WinitWindowAccessor;
use slint::ComponentHandle;
use std::process::Command;

pub(crate) fn ligar(tela: &Principal) -> Option<Bandeja> {
    let bandeja = Bandeja::new().ok()?;
    let fraca = tela.as_weak();
    bandeja.on_abrir(move || {
        if let Some(tela) = fraca.upgrade() {
            mostrar(&tela);
        }
    });
    bandeja.on_sair(|| {
        let _ = slint::quit_event_loop();
    });
    let fraca = tela.as_weak();
    bandeja.on_alternar_mudo(move || {
        if let Some(tela) = fraca.upgrade() {
            tela.global::<Voz>().invoke_alternar_mudo();
        }
    });
    let fraca = tela.as_weak();
    bandeja.on_alternar_surdo(move || {
        if let Some(tela) = fraca.upgrade() {
            tela.global::<Voz>().invoke_alternar_surdo();
        }
    });
    let fraca = tela.as_weak();
    let da_bandeja = bandeja.as_weak();
    tela.on_voz_mudou(move || {
        let (Some(tela), Some(bandeja)) = (fraca.upgrade(), da_bandeja.upgrade()) else {
            return;
        };
        let voz = tela.global::<Voz>();
        bandeja.set_em_chamada(!voz.get_sala().is_empty());
        bandeja.set_mudo(voz.get_mudo());
        bandeja.set_surdo(voz.get_surdo());
    });
    bandeja.show().ok()?;
    Some(bandeja)
}

pub(crate) fn mostrar(tela: &Principal) {
    let janela = tela.window();
    let visivel = janela.is_visible();
    if visivel && janela.with_winit_window(|aberta| aberta.has_focus()) == Some(true) {
        return;
    }
    if visivel && !icone_registrado() {
        janela.with_winit_window(|aberta| {
            aberta.request_user_attention(Some(UserAttentionType::Informational));
        });
        return;
    }
    if visivel && janela.hide().is_err() {
        return;
    }
    if janela.show().is_err() {
        return;
    }
    tela.global::<Dados>().invoke_janela_voltou();
}

fn icone_registrado() -> bool {
    if !cfg!(target_os = "linux") {
        return true;
    }
    let nome = format!("string:org.kde.StatusNotifierItem-{}-1", std::process::id());
    Command::new("dbus-send")
        .args([
            "--session",
            "--print-reply",
            "--dest=org.freedesktop.DBus",
            "/org/freedesktop/DBus",
            "org.freedesktop.DBus.NameHasOwner",
            &nome,
        ])
        .output()
        .is_ok_and(|saida| String::from_utf8_lossy(&saida.stdout).contains("boolean true"))
}
