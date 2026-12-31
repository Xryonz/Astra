use crate::LinhaDeMensagem;

pub fn falado(mensagem: &LinhaDeMensagem) -> String {
    let editado = if mensagem.editada { ", editado" } else { "" };
    format!(
        "{}, {}{}: {}",
        mensagem.autor, mensagem.hora, editado, mensagem.texto
    )
}
