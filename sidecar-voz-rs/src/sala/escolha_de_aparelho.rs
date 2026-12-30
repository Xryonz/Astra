use crate::aparelhos::{self, Aparelho, Sentido};
use livekit::prelude::{AudioResult, PlatformAudio, PlayoutDeviceId, RecordingDeviceId};

#[derive(Default)]
pub struct Escolhas {
    entrada: String,
    saida: String,
}

impl Escolhas {
    pub fn de(&self, sentido: Sentido) -> &str {
        match sentido {
            Sentido::Entrada => &self.entrada,
            Sentido::Saida => &self.saida,
        }
    }

    pub fn definir(&mut self, sentido: Sentido, id: String) {
        match sentido {
            Sentido::Entrada => self.entrada = id,
            Sentido::Saida => self.saida = id,
        }
    }
}

pub async fn levar_ao_aparelho_certo(audio: &PlatformAudio, em_uso: &mut Escolhas, sentido: Sentido, escolha: &str) {
    let Some(alvo) = alvo_de(sentido, escolha.to_owned()).await else { return };
    if cfg!(windows) && em_uso.de(sentido) == alvo {
        return;
    }
    match trocar(audio, sentido, &alvo) {
        Ok(()) => {
            eprintln!("{} em {alvo}", sentido.nome());
            em_uso.definir(sentido, alvo);
        }
        Err(e) => eprintln!("não consegui levar a {} para {alvo}: {e}", sentido.nome()),
    }
}

async fn alvo_de(sentido: Sentido, escolha: String) -> Option<String> {
    tokio::task::spawn_blocking(move || alvo_vivo(sentido, &escolha)).await.ok().flatten()
}

fn alvo_vivo(sentido: Sentido, escolha: &str) -> Option<String> {
    if !escolha.is_empty() {
        let lista = aparelhos::listar(sentido).unwrap_or_default();
        if let Some(id) = escolher_na_lista(&lista, escolha) {
            return Some(id);
        }
        eprintln!("aparelho escolhido indisponível ({escolha}); usando o padrão");
    }
    aparelhos::padrao(sentido)
}

fn escolher_na_lista(lista: &[Aparelho], escolha: &str) -> Option<String> {
    if let Some(aparelho) = lista.iter().find(|aparelho| aparelho.id == escolha) {
        return Some(aparelho.id.clone());
    }
    let mut com_esse_nome = lista.iter().filter(|aparelho| aparelho.nome == escolha);
    match (com_esse_nome.next(), com_esse_nome.next()) {
        (Some(unico), None) => Some(unico.id.clone()),
        _ => None,
    }
}

fn trocar(audio: &PlatformAudio, sentido: Sentido, id: &str) -> AudioResult<()> {
    match sentido {
        Sentido::Entrada => audio.switch_recording_device(&RecordingDeviceId::from_unchecked_guid(id)),
        Sentido::Saida => audio.switch_playout_device(&PlayoutDeviceId::from_unchecked_guid(id)),
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    fn aparelho(id: &str, nome: &str) -> Aparelho {
        Aparelho { id: id.into(), nome: nome.into() }
    }

    fn lista() -> Vec<Aparelho> {
        vec![
            aparelho("index:0", "default: Fone"),
            aparelho("index:1", "Fone"),
            aparelho("index:2", "Caixa"),
            aparelho("index:3", "Caixa"),
        ]
    }

    #[test]
    fn o_id_exato_vale() {
        assert_eq!(escolher_na_lista(&lista(), "index:2"), Some("index:2".into()));
    }

    #[test]
    fn o_nome_unico_leva_ao_id_de_agora() {
        assert_eq!(escolher_na_lista(&lista(), "Fone"), Some("index:1".into()));
    }

    #[test]
    fn nome_repetido_ou_ausente_nao_escolhe_ninguem() {
        assert_eq!(escolher_na_lista(&lista(), "Caixa"), None);
        assert_eq!(escolher_na_lista(&lista(), "Monitor"), None);
    }
}
