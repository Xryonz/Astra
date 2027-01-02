use std::f32::consts::TAU;
use std::sync::OnceLock;

const TAXA: u32 = 44_100;
const GANHO: f32 = 0.26;
const PARTE_DA_BORDA: f32 = 0.18;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Som {
    Entrou,
    Saiu,
    Mensagem,
}

impl Som {
    fn notas(self) -> [(f32, u32); 2] {
        match self {
            Som::Entrou => [(620.0, 80), (930.0, 150)],
            Som::Saiu => [(430.0, 90), (300.0, 175)],
            Som::Mensagem => [(660.0, 75), (990.0, 105)],
        }
    }

    fn wav(self) -> &'static [u8] {
        static ENTROU: OnceLock<Vec<u8>> = OnceLock::new();
        static SAIU: OnceLock<Vec<u8>> = OnceLock::new();
        static MENSAGEM: OnceLock<Vec<u8>> = OnceLock::new();
        let guardado = match self {
            Som::Entrou => &ENTROU,
            Som::Saiu => &SAIU,
            Som::Mensagem => &MENSAGEM,
        };
        guardado.get_or_init(|| embrulhar(&amostrar(self.notas())))
    }
}

fn amostrar(notas: [(f32, u32); 2]) -> Vec<i16> {
    let mut amostras = Vec::new();
    for (hz, ms) in notas {
        let total = ms * TAXA / 1000;
        let borda = ((total as f32 * PARTE_DA_BORDA) as u32).max(1);
        amostras.extend((0..total).map(|i| {
            let envelope = (i.min(total - i) as f32 / borda as f32).min(1.0);
            let onda = (TAU * hz * i as f32 / TAXA as f32).sin();
            (onda * GANHO * envelope * f32::from(i16::MAX)) as i16
        }));
    }
    amostras
}

fn embrulhar(amostras: &[i16]) -> Vec<u8> {
    let dados = amostras.len() as u32 * 2;
    let mut wav = Vec::with_capacity(44 + dados as usize);
    wav.extend(b"RIFF");
    wav.extend((36 + dados).to_le_bytes());
    wav.extend(b"WAVEfmt ");
    wav.extend(16_u32.to_le_bytes());
    wav.extend(1_u16.to_le_bytes());
    wav.extend(1_u16.to_le_bytes());
    wav.extend(TAXA.to_le_bytes());
    wav.extend((TAXA * 2).to_le_bytes());
    wav.extend(2_u16.to_le_bytes());
    wav.extend(16_u16.to_le_bytes());
    wav.extend(b"data");
    wav.extend(dados.to_le_bytes());
    wav.extend(amostras.iter().flat_map(|amostra| amostra.to_le_bytes()));
    wav
}

#[cfg(windows)]
pub(crate) fn tocar(som: Som) {
    use windows_sys::Win32::Media::Audio::{PlaySoundW, SND_ASYNC, SND_MEMORY, SND_NODEFAULT};

    let wav = som.wav();
    unsafe {
        PlaySoundW(
            wav.as_ptr().cast(),
            std::ptr::null_mut(),
            SND_MEMORY | SND_ASYNC | SND_NODEFAULT,
        );
    }
}

#[cfg(not(windows))]
pub(crate) fn tocar(som: Som) {
    tokio::spawn(async move {
        if !entregar("pw-play", &["-"], som.wav()).await {
            entregar("paplay", &[], som.wav()).await;
        }
    });
}

#[cfg(not(windows))]
async fn entregar(programa: &str, argumentos: &[&str], wav: &[u8]) -> bool {
    use std::process::Stdio;
    use tokio::io::AsyncWriteExt;

    let tocador = tokio::process::Command::new(programa)
        .args(argumentos)
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
    let Ok(mut tocador) = tocador else {
        return false;
    };
    if let Some(mut entrada) = tocador.stdin.take() {
        let _ = entrada.write_all(wav).await;
    }
    tocador.wait().await.is_ok_and(|fim| fim.success())
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn cada_tom_e_um_wav_com_a_duracao_das_notas_e_sem_estourar() {
        for (som, esperadas) in [
            (Som::Entrou, 10_143),
            (Som::Saiu, 11_686),
            (Som::Mensagem, 7_937),
        ] {
            let wav = som.wav();
            assert_eq!(&wav[..4], b"RIFF");
            assert_eq!(&wav[8..16], b"WAVEfmt ");
            let dados = u32::from_le_bytes(wav[40..44].try_into().unwrap()) as usize;
            assert_eq!(dados, wav.len() - 44);
            assert_eq!(dados / 2, esperadas);
            let (pares, _) = wav[44..].as_chunks::<2>();
            let pico = pares
                .iter()
                .map(|par| i16::from_le_bytes(*par).unsigned_abs())
                .max()
                .unwrap();
            assert!((8000..=8520).contains(&pico), "pico {pico}");
        }
    }
}
