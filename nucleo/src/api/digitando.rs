use std::collections::HashSet;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{LazyLock, Mutex, PoisonError};

use serde::Deserialize;
use serde_json::Value;
use tokio::sync::watch;

use crate::api::notificacao::limpo;
use crate::socketio::{enviar, quadro_de_evento, Soquete};

const MAIOR_NOME: usize = 64;

#[derive(Clone, Debug, PartialEq)]
pub struct Digitacao {
    pub conversa: String,
    pub pessoa: String,
    pub nome: String,
    pub escrevendo: bool,
}

#[derive(Clone, Debug, PartialEq)]
pub(super) struct Escrita {
    conversa: String,
    direta: bool,
    vez: u64,
}

impl Escrita {
    pub(super) fn nova(conversa: String, direta: bool) -> Self {
        static VEZ: AtomicU64 = AtomicU64::new(0);
        Self {
            conversa,
            direta,
            vez: VEZ.fetch_add(1, Ordering::Relaxed),
        }
    }
}

#[derive(Default)]
pub(super) struct Anunciado {
    entradas: HashSet<String>,
    escrita: Option<Escrita>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Remota {
    user_id: String,
    username: Option<String>,
    channel_id: Option<String>,
    conversation_id: Option<String>,
}

type Destino = Box<dyn Fn(Digitacao) + Send>;

static ESCRITA: LazyLock<watch::Sender<Option<Escrita>>> =
    LazyLock::new(|| watch::channel(None).0);
static SUSSURROS: LazyLock<watch::Sender<Vec<String>>> =
    LazyLock::new(|| watch::channel(Vec::new()).0);
static DESTINO: Mutex<Option<Destino>> = Mutex::new(None);

pub fn iniciar_digitacao(avisar: impl Fn(Digitacao) + Send + 'static) {
    *DESTINO.lock().unwrap_or_else(PoisonError::into_inner) = Some(Box::new(avisar));
}

pub fn sinalizar_escrita(onde: Option<(String, bool)>) {
    ESCRITA.send_replace(onde.map(|(conversa, direta)| Escrita::nova(conversa, direta)));
}

pub fn acompanhar_sussurros(conversas: Vec<String>) {
    SUSSURROS.send_if_modified(|atuais| {
        let mudou = *atuais != conversas;
        if mudou {
            *atuais = conversas;
        }
        mudou
    });
}

pub(super) fn esquecer() {
    ESCRITA.send_replace(None);
    SUSSURROS.send_replace(Vec::new());
}

fn emitir(aviso: Digitacao) {
    let destino = DESTINO.lock().unwrap_or_else(PoisonError::into_inner);
    if let Some(destino) = destino.as_ref() {
        destino(aviso);
    }
}

fn aviso(nome: &str, dados: &Value) -> Option<Digitacao> {
    let (direta, escrevendo) = match nome {
        "user_typing" => (false, true),
        "user_stopped_typing" => (false, false),
        "dm_user_typing" => (true, true),
        "dm_user_stopped_typing" => (true, false),
        _ => return None,
    };
    let remota = Remota::deserialize(dados).ok()?;
    let conversa = if direta {
        remota.conversation_id
    } else {
        remota.channel_id
    }?;
    Some(Digitacao {
        conversa,
        pessoa: remota.user_id,
        nome: limpo(&remota.username.unwrap_or_default(), MAIOR_NOME),
        escrevendo,
    })
}

pub(super) struct Digitando {
    escrita: watch::Receiver<Option<Escrita>>,
    sussurros: watch::Receiver<Vec<String>>,
    avisar: Box<dyn Fn(Digitacao) + Send + Sync>,
}

impl Digitando {
    pub(super) fn ligado() -> Self {
        Self::novo(ESCRITA.subscribe(), SUSSURROS.subscribe(), emitir)
    }

    pub(super) fn novo(
        escrita: watch::Receiver<Option<Escrita>>,
        sussurros: watch::Receiver<Vec<String>>,
        avisar: impl Fn(Digitacao) + Send + Sync + 'static,
    ) -> Self {
        Self {
            escrita,
            sussurros,
            avisar: Box::new(avisar),
        }
    }

    pub(super) async fn mudou(&mut self) -> bool {
        tokio::select! {
            mudou = self.escrita.changed() => mudou.is_ok(),
            mudou = self.sussurros.changed() => mudou.is_ok(),
        }
    }

    pub(super) async fn sincronizar(
        &self,
        soquete: &mut Soquete,
        anunciado: &mut Anunciado,
    ) -> bool {
        for quadro in self.quadros(anunciado) {
            if !enviar(soquete, &quadro).await {
                return false;
            }
        }
        true
    }

    pub(super) fn receber(&self, nome: &str, dados: &Value) {
        if let Some(aviso) = aviso(nome, dados) {
            (self.avisar)(aviso);
        }
    }

    fn quadros(&self, anunciado: &mut Anunciado) -> Vec<String> {
        let mut quadros = Vec::new();
        for conversa in self.sussurros.borrow().iter() {
            if anunciado.entradas.insert(conversa.clone()) {
                quadros.push(quadro_de_evento("join_dm", conversa));
            }
        }
        let pedida = self.escrita.borrow().clone();
        if pedida == anunciado.escrita {
            return quadros;
        }
        if let Some(antes) = &anunciado.escrita {
            if pedida
                .as_ref()
                .is_none_or(|agora| agora.conversa != antes.conversa)
            {
                let evento = if antes.direta {
                    "dm_typing_stop"
                } else {
                    "typing_stop"
                };
                quadros.push(quadro_de_evento(evento, &antes.conversa));
            }
        }
        if let Some(agora) = &pedida {
            let evento = if agora.direta {
                "dm_typing_start"
            } else {
                "typing_start"
            };
            quadros.push(quadro_de_evento(evento, &agora.conversa));
        }
        anunciado.escrita = pedida;
        quadros
    }
}

#[cfg(test)]
mod testes {
    use serde_json::json;

    use super::*;

    fn digitacao(conversa: &str, nome: &str, escrevendo: bool) -> Option<Digitacao> {
        Some(Digitacao {
            conversa: conversa.into(),
            pessoa: "u2".into(),
            nome: nome.into(),
            escrevendo,
        })
    }

    #[test]
    fn os_quatro_eventos_do_servidor_viram_avisos_com_o_nome_limpo() {
        let canal = json!({ "userId": "u2", "username": "ou\u{202e}tra", "channelId": "c0" });
        let direta = json!({ "userId": "u2", "conversationId": "d1" });
        assert_eq!(
            aviso("user_typing", &canal),
            digitacao("c0", "outra", true)
        );
        assert_eq!(
            aviso("user_stopped_typing", &canal),
            digitacao("c0", "outra", false)
        );
        assert_eq!(aviso("dm_user_typing", &direta), digitacao("d1", "", true));
        assert_eq!(
            aviso("dm_user_stopped_typing", &direta),
            digitacao("d1", "", false)
        );
        assert_eq!(aviso("user_typing", &direta), None);
        assert_eq!(aviso("user_typing", &json!({ "channelId": "c0" })), None);
        assert_eq!(aviso("new_message", &canal), None);
    }

    #[test]
    fn entra_em_cada_direta_uma_vez_e_anuncia_so_o_que_mudou() {
        let (escrita, escrita_lida) = watch::channel(None);
        let (sussurros, sussurros_lidos) = watch::channel(vec!["d1".to_owned()]);
        let digitando = Digitando::novo(escrita_lida, sussurros_lidos, |_| {});
        let mut anunciado = Anunciado::default();
        let quadros = |anunciado: &mut Anunciado| digitando.quadros(anunciado);

        assert_eq!(quadros(&mut anunciado), [r#"42["join_dm","d1"]"#]);
        assert!(quadros(&mut anunciado).is_empty());

        sussurros.send_replace(vec!["d1".into(), "d2".into()]);
        assert_eq!(quadros(&mut anunciado), [r#"42["join_dm","d2"]"#]);

        escrita.send_replace(Some(Escrita::nova("c0".into(), false)));
        assert_eq!(quadros(&mut anunciado), [r#"42["typing_start","c0"]"#]);
        assert!(quadros(&mut anunciado).is_empty());

        escrita.send_replace(Some(Escrita::nova("c0".into(), false)));
        assert_eq!(quadros(&mut anunciado), [r#"42["typing_start","c0"]"#]);

        escrita.send_replace(Some(Escrita::nova("d1".into(), true)));
        assert_eq!(
            quadros(&mut anunciado),
            [
                r#"42["typing_stop","c0"]"#,
                r#"42["dm_typing_start","d1"]"#
            ]
        );

        escrita.send_replace(None);
        assert_eq!(quadros(&mut anunciado), [r#"42["dm_typing_stop","d1"]"#]);

        let mut outra_conexao = Anunciado::default();
        assert_eq!(
            quadros(&mut outra_conexao),
            [r#"42["join_dm","d1"]"#, r#"42["join_dm","d2"]"#]
        );
    }
}
