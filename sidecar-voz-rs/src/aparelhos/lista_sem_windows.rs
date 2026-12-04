use super::tipos::{Aparelho, Sentido};
use livekit::prelude::PlatformAudio;

pub fn listar(sentido: Sentido) -> Result<Vec<Aparelho>, String> {
    let audio = PlatformAudio::new().map_err(|e| format!("abrir o áudio do sistema: {e}"))?;
    let pares: Vec<(String, String)> = match sentido {
        Sentido::Entrada => audio.recording_devices().map(|a| (a.id.to_string(), a.name)).collect(),
        Sentido::Saida => audio.playout_devices().map(|a| (a.id.to_string(), a.name)).collect(),
    };
    Ok(pares.into_iter().map(|(id, nome)| Aparelho { id, nome }).collect())
}

pub fn padrao(_sentido: Sentido) -> Option<String> {
    None
}
