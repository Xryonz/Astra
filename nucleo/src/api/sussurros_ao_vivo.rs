use serde::Deserialize;
use serde_json::Value;

use super::ao_vivo::{MensagemAoVivo, TipoDeAviso};
use super::mensagens::{Mensagem, MensagemRemota};

pub(super) const EVENTO_DE_MENSAGEM: &str = "new_dm";
const EVENTO_DE_REMOCAO: &str = "dm_deleted";

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct NovoSussurroRemoto {
    conversation_id: String,
    #[serde(flatten)]
    mensagem: MensagemRemota,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct SussurroApagadoRemoto {
    conversation_id: String,
    message_id: String,
}

pub(super) fn aviso(nome: &str, dados: Value) -> Option<MensagemAoVivo> {
    match nome {
        EVENTO_DE_MENSAGEM => serde_json::from_value::<NovoSussurroRemoto>(dados)
            .ok()
            .map(|nova| MensagemAoVivo {
                canal: nova.conversation_id,
                tipo: TipoDeAviso::Nova,
                mensagem: nova.mensagem.into(),
            }),
        EVENTO_DE_REMOCAO => serde_json::from_value::<SussurroApagadoRemoto>(dados)
            .ok()
            .map(|apagada| MensagemAoVivo {
                canal: apagada.conversation_id,
                tipo: TipoDeAviso::Apagada,
                mensagem: Mensagem {
                    id: apagada.message_id,
                    ..Mensagem::default()
                },
            }),
        _ => None,
    }
}

#[cfg(test)]
mod testes {
    use serde_json::json;

    use super::*;
    use crate::api::anexos::AnexoDoOriginal;
    use crate::api::mensagens::Referencia;

    fn mensagem_de_dm() -> Value {
        json!({
            "id": "m1",
            "conversationId": "d1",
            "content": "oi",
            "createdAt": "2026-12-14T09:00:00.000Z",
            "attachments": [],
            "author": { "id": "u2", "username": "outra", "displayName": "Outra Pessoa", "avatarUrl": "https://cdn.exemplo/outra.webp" },
            "replyTo": { "id": "m0", "content": "bom dia", "authorId": "u", "authorName": "Pessoa", "anexoDoOriginal": "gif" },
        })
    }

    #[test]
    fn mensagem_nova_de_dm_chega_com_o_id_da_conversa_no_lugar_do_canal() {
        let esperada = MensagemAoVivo {
            canal: "d1".into(),
            tipo: TipoDeAviso::Nova,
            mensagem: Mensagem {
                mencoes: Vec::new(),
                recibo: None,
                id: "m1".into(),
                autor: "Outra Pessoa".into(),
                autor_id: "u2".into(),
                avatar: Some("https://cdn.exemplo/outra.webp".into()),
                conteudo: "oi".into(),
                criada_em: "2026-12-14T09:00:00.000Z".into(),
                editada: false,
                fixada: false,
                responde_a: Some(Referencia {
                    id: "m0".into(),
                    autor: "Pessoa".into(),
                    resumo: "bom dia".into(),
                    anexo_do_original: Some(AnexoDoOriginal::Gif),
                }),
                anexos: vec![],
            },
        };
        assert_eq!(aviso("new_dm", mensagem_de_dm()), Some(esperada));
    }

    #[test]
    fn mensagem_nova_de_dm_com_anexo_chega_com_o_anexo() {
        let mut com_anexo = mensagem_de_dm();
        com_anexo["attachments"] =
            json!([{"url": "https://cdn.exemplo/a.png", "type": "image/png"}]);
        let urls: Vec<String> = aviso("new_dm", com_anexo)
            .map(|aviso| aviso.mensagem.anexos.into_iter().map(|a| a.url).collect())
            .unwrap_or_default();
        assert_eq!(urls, ["https://cdn.exemplo/a.png"]);
    }

    #[test]
    fn remocao_de_dm_chega_com_o_id_da_conversa_e_o_da_mensagem() {
        let esperada = MensagemAoVivo {
            canal: "d1".into(),
            tipo: TipoDeAviso::Apagada,
            mensagem: Mensagem {
                id: "m1".into(),
                ..Mensagem::default()
            },
        };
        assert_eq!(
            aviso(
                "dm_deleted",
                json!({ "messageId": "m1", "conversationId": "d1" })
            ),
            Some(esperada)
        );
    }

    #[test]
    fn mensagem_de_dm_sem_autor_ou_sem_conversa_e_ignorada() {
        let mut sem_autor = mensagem_de_dm();
        sem_autor.as_object_mut().unwrap().remove("author");
        let mut sem_conversa = mensagem_de_dm();
        sem_conversa
            .as_object_mut()
            .unwrap()
            .remove("conversationId");
        assert_eq!(aviso("new_dm", sem_autor), None);
        assert_eq!(aviso("new_dm", sem_conversa), None);
        assert_eq!(aviso("dm_deleted", json!({ "messageId": "m1" })), None);
    }

    #[test]
    fn evento_de_canal_nao_vira_aviso_de_sussurro() {
        assert_eq!(aviso("new_message", mensagem_de_dm()), None);
    }
}
