use std::sync::{LazyLock, Mutex, PoisonError};

use serde::Deserialize;
use serde_json::Value;
use tokio::sync::watch;

use crate::frb_generated::StreamSink;

pub(super) const EVENTO: &str = "voice_presence";

#[derive(Clone, Debug, PartialEq)]
pub struct PresencaDeVoz {
    pub canal: String,
    pub pessoa: String,
    pub entrou: bool,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PresencaDeVozRemota {
    channel_id: String,
    user_id: String,
    joined: bool,
}

type DestinoDaPresencaDeVoz = Box<dyn Fn(PresencaDeVoz) + Send>;

pub(crate) static SALA_DE_VOZ: LazyLock<watch::Sender<Option<String>>> =
    LazyLock::new(|| watch::channel(None).0);
static AVISO_DE_VOZ: Mutex<Option<DestinoDaPresencaDeVoz>> = Mutex::new(None);

pub(super) fn aviso(dados: Value) -> Option<PresencaDeVoz> {
    let remota = serde_json::from_value::<PresencaDeVozRemota>(dados).ok()?;
    Some(PresencaDeVoz {
        canal: remota.channel_id,
        pessoa: remota.user_id,
        entrou: remota.joined,
    })
}

pub(super) fn emitir(aviso: PresencaDeVoz) {
    let destino = AVISO_DE_VOZ.lock().unwrap_or_else(PoisonError::into_inner);
    if let Some(destino) = destino.as_ref() {
        destino(aviso);
    }
}

pub fn iniciar_presenca_de_voz(presencas: StreamSink<PresencaDeVoz>) {
    *AVISO_DE_VOZ.lock().unwrap_or_else(PoisonError::into_inner) = Some(Box::new(move |aviso| {
        let _ = presencas.add(aviso);
    }));
}

#[cfg(test)]
mod testes {
    use serde_json::json;

    use super::*;

    fn entrada_de_u2() -> PresencaDeVoz {
        PresencaDeVoz {
            canal: "v1".into(),
            pessoa: "u2".into(),
            entrou: true,
        }
    }

    #[test]
    fn evento_de_quem_entrou_vira_aviso_com_o_canal_e_a_pessoa() {
        let dados = json!({ "channelId": "v1", "userId": "u2", "joined": true });
        assert_eq!(aviso(dados), Some(entrada_de_u2()));
    }

    #[test]
    fn evento_de_quem_saiu_vira_aviso_de_saida() {
        let dados = json!({ "channelId": "v1", "userId": "u2", "joined": false });
        assert_eq!(
            aviso(dados),
            Some(PresencaDeVoz {
                entrou: false,
                ..entrada_de_u2()
            })
        );
    }

    #[test]
    fn evento_sem_canal_pessoa_ou_sentido_e_ignorado() {
        for dados in [
            json!({ "userId": "u2", "joined": true }),
            json!({ "channelId": "v1", "joined": true }),
            json!({ "channelId": "v1", "userId": "u2" }),
            json!({ "channelId": "v1", "userId": "u2", "joined": "sim" }),
            Value::Null,
        ] {
            assert_eq!(aviso(dados.clone()), None, "{dados}");
        }
    }

    #[test]
    fn aviso_vai_ao_ultimo_destino_registrado_e_some_sem_destino() {
        let recebidos = std::sync::Arc::new(Mutex::new(Vec::new()));
        emitir(entrada_de_u2());
        let coletor = std::sync::Arc::clone(&recebidos);
        *AVISO_DE_VOZ.lock().unwrap() = Some(Box::new(move |a| coletor.lock().unwrap().push(a)));
        emitir(entrada_de_u2());
        *AVISO_DE_VOZ.lock().unwrap() = None;
        emitir(entrada_de_u2());
        assert_eq!(*recebidos.lock().unwrap(), vec![entrada_de_u2()]);
    }
}
