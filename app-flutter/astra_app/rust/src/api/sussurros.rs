use reqwest::{Method, StatusCode};
use serde::Deserialize;
use serde_json::json;

use crate::acesso::{autenticada, identificador_valido, ler_dados, pedido};
use crate::api::anexos::endereco_da_imagem;
use crate::api::mensagens::{apagar_em, enviar_em, listar_em, Mensagem, PaginaDeMensagens};
use crate::api::perfil_ao_vivo::PerfilAoVivo;
use crate::api::sessao::{nome_para_exibir, ErroDeAcesso};

const PESSOA_DESCONHECIDA: &str = "Usuário";

#[derive(Clone, Debug, PartialEq)]
pub struct Sussurro {
    pub id: String,
    pub com: String,
    pub pessoa: Option<String>,
    pub avatar: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ParticipanteRemoto {
    #[serde(default)]
    id: Option<String>,
    username: String,
    display_name: Option<String>,
    avatar_url: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ConversaRemota {
    #[serde(alias = "conversationId")]
    id: String,
    other_user: Option<ParticipanteRemoto>,
}

impl From<ConversaRemota> for Sussurro {
    fn from(remota: ConversaRemota) -> Self {
        let (com, pessoa, avatar) = match remota.other_user {
            Some(outra) => (
                nome_para_exibir(outra.display_name, &outra.username),
                outra.id,
                endereco_da_imagem(outra.avatar_url),
            ),
            None => (PESSOA_DESCONHECIDA.to_owned(), None, None),
        };
        Self {
            id: remota.id,
            com,
            pessoa,
            avatar,
        }
    }
}

#[flutter_rust_bridge::frb(sync)]
pub fn aplicar_perfil_nos_sussurros(
    sussurros: Vec<Sussurro>,
    perfil: PerfilAoVivo,
) -> Vec<Sussurro> {
    sussurros
        .into_iter()
        .map(|mut sussurro| {
            if sussurro.pessoa.as_deref() == Some(perfil.pessoa.as_str()) {
                sussurro.com.clone_from(&perfil.nome);
                sussurro.avatar.clone_from(&perfil.avatar);
            }
            sussurro
        })
        .collect()
}

pub(crate) fn base_da_conversa(conversa: &str) -> Result<String, ErroDeAcesso> {
    identificador_valido(conversa)
        .then(|| format!("/api/dm/{conversa}"))
        .ok_or(ErroDeAcesso::DadosInvalidos)
}

pub async fn listar_sussurros() -> Result<Vec<Sussurro>, ErroDeAcesso> {
    let resposta = autenticada(|acesso| pedido(Method::GET, "/api/dm").bearer_auth(acesso)).await?;
    let conversas: Vec<ConversaRemota> = ler_dados(resposta).await?;
    Ok(conversas.into_iter().map(Sussurro::from).collect())
}

pub async fn abrir_sussurro(pessoa: String) -> Result<Sussurro, ErroDeAcesso> {
    if !identificador_valido(&pessoa) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let resposta = autenticada(|acesso| {
        pedido(Method::POST, "/api/dm/open")
            .bearer_auth(acesso)
            .json(&json!({ "userId": pessoa }))
    })
    .await?;
    if resposta.status() == StatusCode::FORBIDDEN {
        return Err(ErroDeAcesso::Recusado);
    }
    let aberta: ConversaRemota = ler_dados(resposta).await?;
    Ok(Sussurro::from(aberta))
}

pub async fn listar_mensagens_do_sussurro(
    conversa: String,
    antes: Option<String>,
) -> Result<PaginaDeMensagens, ErroDeAcesso> {
    listar_em(&base_da_conversa(&conversa)?, antes).await
}

pub async fn enviar_no_sussurro(
    conversa: String,
    conteudo: String,
    responde_a: Option<String>,
) -> Result<Mensagem, ErroDeAcesso> {
    enviar_em(&base_da_conversa(&conversa)?, conteudo, responde_a).await
}

pub async fn apagar_no_sussurro(conversa: String, mensagem: String) -> Result<(), ErroDeAcesso> {
    apagar_em(&base_da_conversa(&conversa)?, mensagem).await
}

#[cfg(test)]
mod testes {
    use serde_json::json;

    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const CONVERSAS: &str = r#"{"data":[
        {"id":"d1","otherUser":{"id":"u2","username":"outra","displayName":"Outra Pessoa",
         "avatarUrl":"/uploads/outra.webp","displayFont":null},"lastMessage":null,"updatedAt":"2026-12-14T10:00:00.000Z","muted":false},
        {"id":"d2","otherUser":{"id":"u3","username":"terceira","displayName":null,
         "avatarUrl":"https://cdn.exemplo/terceira.webp","displayFont":null},"lastMessage":null,"updatedAt":"2026-12-13T10:00:00.000Z","muted":true},
        {"id":"d3","otherUser":null,"lastMessage":null,"updatedAt":"2026-12-12T10:00:00.000Z","muted":false}
    ]}"#;

    const MENSAGENS: &str = r#"{"data":{"items":[
        {"id":"m1","content":"oi","createdAt":"2026-12-14T09:00:00.000Z",
         "author":{"id":"u2","username":"outra","displayName":"Outra Pessoa","avatarUrl":null}}
    ],"nextCursor":"cur_1","hasMore":true}}"#;

    const ENVIADA: &str = r#"{"data":{"id":"m9","content":"olá","createdAt":"2026-12-14T10:00:00.000Z",
        "conversationId":"d1",
        "author":{"id":"u","username":"pessoa","displayName":"Pessoa Nova","avatarUrl":null},
        "replyTo":{"id":"m1","content":"oi","authorId":"u2","authorName":"Outra Pessoa"}}}"#;

    fn api_de_sussurros(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", "/api/dm", Some("velho")) => Resposta::com(200, CONVERSAS),
            ("GET", "/api/dm/d1/messages", Some("velho"))
            | ("GET", "/api/dm/d1/messages?cursor=cur_0", Some("velho")) => {
                Resposta::com(200, MENSAGENS)
            }
            ("POST", "/api/dm/d1/messages", Some("velho")) => Resposta::com(201, ENVIADA),
            ("DELETE", "/api/dm/d1/messages/m9", Some("velho")) => Resposta::com(204, ""),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    const ABERTA: &str = r#"{"data":{"conversationId":"d7","otherUser":{"id":"u9","username":"nova",
        "displayName":"Pessoa Nova","avatarUrl":null,"bio":null}}}"#;

    fn api_de_abertura(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("POST", "/api/dm/open", Some("velho")) => match recebido.corpo.as_str() {
                r#"{"userId":"u9"}"# => Resposta::com(200, ABERTA),
                r#"{"userId":"bloqueou"}"# => Resposta::com(
                    403,
                    r#"{"error":"Não é possível conversar com essa pessoa"}"#,
                ),
                r#"{"userId":"eu"}"# => {
                    Resposta::com(400, r#"{"error":"Não pode abrir DM consigo mesmo"}"#)
                }
                _ => Resposta::com(404, r#"{"error":"Usuário não encontrado"}"#),
            },
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn sussurro(id: &str, com: &str) -> Sussurro {
        Sussurro {
            id: id.into(),
            com: com.into(),
            pessoa: None,
            avatar: None,
        }
    }

    fn da_pessoa(pessoa: &str, sussurro: Sussurro) -> Sussurro {
        Sussurro {
            pessoa: Some(pessoa.into()),
            ..sussurro
        }
    }

    fn com_avatar(id: &str, com: &str, avatar: String) -> Sussurro {
        Sussurro {
            avatar: Some(avatar),
            ..sussurro(id, com)
        }
    }

    fn perfil_de(pessoa: &str, nome: &str, avatar: Option<&str>) -> PerfilAoVivo {
        PerfilAoVivo {
            pessoa: pessoa.into(),
            nome: nome.into(),
            avatar: avatar.map(str::to_owned),
        }
    }

    fn conversas() -> Vec<Sussurro> {
        vec![
            da_pessoa(
                "u2",
                com_avatar(
                    "d1",
                    "Outra Pessoa",
                    "https://cdn.exemplo/outra.webp".into(),
                ),
            ),
            da_pessoa("u3", sussurro("d2", "terceira")),
            sussurro("d3", "Usuário"),
        ]
    }

    #[test]
    fn o_perfil_novo_troca_nome_e_foto_so_da_conversa_com_aquela_pessoa() {
        let atualizadas = aplicar_perfil_nos_sussurros(
            conversas(),
            perfil_de("u3", "Terceira Souza", Some("https://cdn.exemplo/t.webp")),
        );
        assert_eq!(
            atualizadas,
            vec![
                conversas().remove(0),
                da_pessoa(
                    "u3",
                    com_avatar("d2", "Terceira Souza", "https://cdn.exemplo/t.webp".into())
                ),
                conversas().remove(2),
            ]
        );
    }

    #[test]
    fn o_perfil_sem_foto_tira_a_foto_da_conversa() {
        let atualizadas = aplicar_perfil_nos_sussurros(conversas(), perfil_de("u2", "Outra", None));
        assert_eq!(atualizadas[0], da_pessoa("u2", sussurro("d1", "Outra")));
    }

    #[test]
    fn perfil_de_quem_nao_tem_conversa_nao_muda_nada() {
        assert_eq!(
            aplicar_perfil_nos_sussurros(conversas(), perfil_de("u9", "Alguém", None)),
            conversas()
        );
    }

    #[test]
    fn conversa_sem_pessoa_conhecida_nunca_casa_com_um_perfil() {
        let atualizadas = aplicar_perfil_nos_sussurros(conversas(), perfil_de("", "Vazio", None));
        assert_eq!(atualizadas, conversas());
    }

    #[test]
    fn mesmo_perfil_repetido_nao_muda_a_lista() {
        let perfil = perfil_de("u2", "Outra Nova", Some("https://cdn.exemplo/n.webp"));
        let uma_vez = aplicar_perfil_nos_sussurros(conversas(), perfil.clone());
        assert_eq!(
            aplicar_perfil_nos_sussurros(uma_vez.clone(), perfil),
            uma_vez
        );
    }

    #[tokio::test]
    async fn conversas_viram_sussurros_na_ordem_da_api_com_o_nome_da_outra_pessoa() {
        let (_serie, servidor) = preparar(api_de_sussurros).await;
        assert_eq!(
            listar_sussurros().await,
            Ok(vec![
                da_pessoa(
                    "u2",
                    com_avatar(
                        "d1",
                        "Outra Pessoa",
                        format!("{}/uploads/outra.webp", servidor.endereco)
                    )
                ),
                da_pessoa(
                    "u3",
                    com_avatar("d2", "terceira", "https://cdn.exemplo/terceira.webp".into())
                ),
                sussurro("d3", "Usuário"),
            ])
        );
        assert_eq!(servidor.quantos("GET", "/api/dm"), 1);
    }

    #[tokio::test]
    async fn resposta_sem_lista_de_conversas_vira_erro_do_servidor() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(200, r#"{"data":{}}"#)).await;
        assert_eq!(listar_sussurros().await, Err(ErroDeAcesso::Servidor));
    }

    #[tokio::test]
    async fn mensagens_do_sussurro_vem_da_rota_de_dm_com_o_cursor_na_consulta() {
        let (_serie, servidor) = preparar(api_de_sussurros).await;
        let primeira = listar_mensagens_do_sussurro("d1".into(), None)
            .await
            .unwrap();
        assert_eq!(
            primeira
                .mensagens
                .iter()
                .map(|m| m.id.as_str())
                .collect::<Vec<_>>(),
            ["m1"]
        );
        assert_eq!(primeira.proxima.as_deref(), Some("cur_1"));
        let anterior = listar_mensagens_do_sussurro("d1".into(), Some("cur_0".into())).await;
        assert!(anterior.is_ok());
        assert_eq!(servidor.quantos("GET", "/api/dm/d1/messages"), 1);
        assert_eq!(
            servidor.quantos("GET", "/api/dm/d1/messages?cursor=cur_0"),
            1
        );
    }

    #[tokio::test]
    async fn resposta_enviada_no_sussurro_leva_o_id_do_original_e_volta_com_a_referencia() {
        let (_serie, servidor) = preparar(api_de_sussurros).await;
        let enviada = enviar_no_sussurro("d1".into(), " olá ".into(), Some("m1".into()))
            .await
            .unwrap();
        assert_eq!(enviada.id, "m9");
        assert_eq!(enviada.autor, "Pessoa Nova");
        assert_eq!(
            enviada.responde_a.map(|referencia| referencia.autor),
            Some("Outra Pessoa".to_owned())
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            serde_json::from_str::<serde_json::Value>(&recebidos[0].corpo).unwrap(),
            json!({ "content": "olá", "replyToId": "m1" })
        );
    }

    #[tokio::test]
    async fn mensagem_apagada_no_sussurro_vai_em_delete_na_rota_de_dm() {
        let (_serie, servidor) = preparar(api_de_sussurros).await;
        assert_eq!(apagar_no_sussurro("d1".into(), "m9".into()).await, Ok(()));
        assert_eq!(servidor.quantos("DELETE", "/api/dm/d1/messages/m9"), 1);
    }

    #[tokio::test]
    async fn identificador_invalido_de_conversa_nunca_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_sussurros).await;
        for conversa in ["", "d1/../x", "d1?x=1", "d 1", "d1\n"] {
            assert_eq!(
                listar_mensagens_do_sussurro(conversa.into(), None).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{conversa:?}"
            );
            assert_eq!(
                enviar_no_sussurro(conversa.into(), "oi".into(), None).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{conversa:?}"
            );
            assert_eq!(
                apagar_no_sussurro(conversa.into(), "m9".into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{conversa:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn mensagem_com_id_invalido_nao_e_apagada() {
        let (_serie, servidor) = preparar(api_de_sussurros).await;
        assert_eq!(
            apagar_no_sussurro("d1".into(), "m9/../x".into()).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn sussurro_aberto_vai_em_post_com_o_id_da_pessoa_e_volta_com_o_nome_dela() {
        let (_serie, servidor) = preparar(api_de_abertura).await;
        assert_eq!(
            abrir_sussurro("u9".into()).await,
            Ok(da_pessoa("u9", sussurro("d7", "Pessoa Nova")))
        );
        assert_eq!(servidor.quantos("POST", "/api/dm/open"), 1);
    }

    #[tokio::test]
    async fn recusa_de_privacidade_vira_recusado_e_os_outros_erros_seguem_o_status() {
        let (_serie, _servidor) = preparar(api_de_abertura).await;
        assert_eq!(
            abrir_sussurro("bloqueou".into()).await,
            Err(ErroDeAcesso::Recusado)
        );
        assert_eq!(
            abrir_sussurro("eu".into()).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert_eq!(
            abrir_sussurro("sumiu".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[tokio::test]
    async fn pessoa_com_id_invalido_nunca_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_abertura).await;
        for pessoa in ["", "u9\"}", "u 9", "u9/../x"] {
            assert_eq!(
                abrir_sussurro(pessoa.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{pessoa:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }
}
