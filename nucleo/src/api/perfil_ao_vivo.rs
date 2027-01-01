use std::sync::{Mutex, PoisonError};

use serde::Deserialize;
use serde_json::Value;

use crate::acesso::sessao;
use crate::api::anexos::endereco_da_imagem;
use crate::api::sessao::nome_para_exibir;

pub(super) const EVENTO: &str = "profile_updated";

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PerfilAoVivo {
    pub pessoa: String,
    pub nome: String,
    pub avatar: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PerfilPublicoRemoto {
    username: String,
    display_name: Option<String>,
    avatar_url: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PerfilMudouRemoto {
    user_id: String,
    publico: Option<PerfilPublicoRemoto>,
}

type DestinoDoPerfil = Box<dyn Fn(PerfilAoVivo) + Send>;

static AVISO_DE_PERFIL: Mutex<Option<DestinoDoPerfil>> = Mutex::new(None);

pub(super) fn aviso(dados: Value) -> Option<PerfilAoVivo> {
    let remoto = serde_json::from_value::<PerfilMudouRemoto>(dados).ok()?;
    let publico = remoto.publico?;
    Some(PerfilAoVivo {
        pessoa: remoto.user_id,
        nome: nome_para_exibir(publico.display_name, &publico.username),
        avatar: endereco_da_imagem(publico.avatar_url),
    })
}

pub(super) fn emitir(aviso: PerfilAoVivo) {
    if let Some(aberta) = sessao()
        .as_mut()
        .filter(|aberta| aberta.usuario.id == aviso.pessoa)
    {
        aberta.usuario.nome_de_exibicao.clone_from(&aviso.nome);
        aberta.usuario.avatar.clone_from(&aviso.avatar);
    }
    let destino = AVISO_DE_PERFIL
        .lock()
        .unwrap_or_else(PoisonError::into_inner);
    if let Some(destino) = destino.as_ref() {
        destino(aviso);
    }
}

pub fn iniciar_perfis(avisar: impl Fn(PerfilAoVivo) + Send + 'static) {
    *AVISO_DE_PERFIL
        .lock()
        .unwrap_or_else(PoisonError::into_inner) = Some(Box::new(avisar));
}

#[cfg(test)]
mod testes {
    use std::sync::Arc;

    use serde_json::json;

    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::Resposta;

    type Recebidos = Arc<Mutex<Vec<PerfilAoVivo>>>;

    fn mudou(dados: Value) -> Option<PerfilAoVivo> {
        aviso(dados)
    }

    fn do_servidor(pessoa: &str, usuario: &str, nome: Option<&str>, avatar: Option<&str>) -> Value {
        json!({
            "userId": pessoa,
            "publico": {
                "username": usuario,
                "displayName": nome,
                "avatarUrl": avatar,
                "displayFont": null
            }
        })
    }

    fn perfil(pessoa: &str, nome: &str) -> PerfilAoVivo {
        PerfilAoVivo {
            pessoa: pessoa.into(),
            nome: nome.into(),
            avatar: None,
        }
    }

    fn escutar() -> Recebidos {
        let recebidos = Recebidos::default();
        let coletor = Arc::clone(&recebidos);
        *AVISO_DE_PERFIL
            .lock()
            .unwrap_or_else(PoisonError::into_inner) =
            Some(Box::new(move |aviso| coletor.lock().unwrap().push(aviso)));
        recebidos
    }

    fn parar_de_escutar() {
        *AVISO_DE_PERFIL
            .lock()
            .unwrap_or_else(PoisonError::into_inner) = None;
    }

    fn nome_na_sessao() -> String {
        sessao()
            .as_ref()
            .map(|aberta| aberta.usuario.nome_de_exibicao.clone())
            .unwrap_or_default()
    }

    fn foto_na_sessao() -> Option<String> {
        sessao()
            .as_ref()
            .and_then(|aberta| aberta.usuario.avatar.clone())
    }

    #[test]
    fn le_a_pessoa_o_nome_e_a_foto_do_perfil_publico() {
        let dados = do_servidor(
            "u2",
            "ana",
            Some("Ana Souza"),
            Some("https://cdn.exemplo/ana.webp"),
        );

        assert_eq!(
            mudou(dados),
            Some(PerfilAoVivo {
                pessoa: "u2".into(),
                nome: "Ana Souza".into(),
                avatar: Some("https://cdn.exemplo/ana.webp".into()),
            })
        );
    }

    #[test]
    fn sem_nome_de_exibicao_vale_o_username() {
        let dados = do_servidor("u2", "ana", None, None);

        assert_eq!(mudou(dados), Some(perfil("u2", "ana")));
    }

    #[test]
    fn foto_de_servidor_estranho_vira_sem_foto() {
        let dados = do_servidor(
            "u2",
            "ana",
            Some("Ana"),
            Some("//estranho.exemplo/ana.webp"),
        );

        assert_eq!(mudou(dados), Some(perfil("u2", "Ana")));
    }

    #[test]
    fn aviso_sem_perfil_publico_e_ignorado() {
        assert_eq!(mudou(json!({ "userId": "u2" })), None);
        assert_eq!(mudou(json!({ "userId": "u2", "publico": null })), None);
    }

    #[test]
    fn aviso_malformado_e_ignorado() {
        assert_eq!(mudou(json!({ "publico": { "username": "ana" } })), None);
        assert_eq!(mudou(json!({ "userId": "u2", "publico": {} })), None);
        assert_eq!(mudou(json!("texto")), None);
    }

    #[tokio::test]
    async fn aviso_da_propria_pessoa_troca_o_nome_e_a_foto_da_sessao_e_chega_ao_destino() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(401, RECUSADO)).await;
        let recebidos = escutar();
        assert_eq!(nome_na_sessao(), "Pessoa");
        let com_foto = PerfilAoVivo {
            avatar: Some("https://cdn.exemplo/nova.webp".into()),
            ..perfil("u", "Ana Souza")
        };

        emitir(com_foto.clone());

        assert_eq!(nome_na_sessao(), "Ana Souza");
        assert_eq!(foto_na_sessao(), com_foto.avatar);
        assert_eq!(*recebidos.lock().unwrap(), vec![com_foto]);
        parar_de_escutar();
    }

    #[tokio::test]
    async fn aviso_de_outra_pessoa_chega_ao_destino_sem_mexer_na_sessao() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(401, RECUSADO)).await;
        let recebidos = escutar();

        emitir(perfil("u2", "Ana Souza"));

        assert_eq!(nome_na_sessao(), "Pessoa");
        assert_eq!(*recebidos.lock().unwrap(), vec![perfil("u2", "Ana Souza")]);
        parar_de_escutar();
    }

    #[tokio::test]
    async fn aviso_sem_destino_ainda_troca_o_nome_da_sessao() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(401, RECUSADO)).await;
        parar_de_escutar();

        emitir(perfil("u", "Ana Souza"));

        assert_eq!(nome_na_sessao(), "Ana Souza");
    }

    #[tokio::test]
    async fn aviso_sem_sessao_aberta_chega_ao_destino() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(401, RECUSADO)).await;
        let recebidos = escutar();
        sessao().take();

        emitir(perfil("u", "Ana Souza"));

        assert_eq!(*recebidos.lock().unwrap(), vec![perfil("u", "Ana Souza")]);
        parar_de_escutar();
    }
}
