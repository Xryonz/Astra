use reqwest::{Method, StatusCode};
use serde::Deserialize;
use serde_json::{json, Value};

use crate::acesso::{autenticada, identificador_valido, ler_dados, pedido};
use crate::api::anexos::endereco_da_imagem;
use crate::api::leituras::lidas_dos_sussurros;
use crate::api::membros::{ler_presenca, PRESENCA_OFFLINE};
use crate::api::mensagens::{
    apagar_em, enviar_com_anexos_em, listar_em, Mensagem, PaginaDeMensagens,
};
use crate::api::perfil_ao_vivo::PerfilAoVivo;
use crate::api::sessao::{nome_para_exibir, usuario_atual, ErroDeAcesso};

const PESSOA_DESCONHECIDA: &str = "Usuário";

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Sussurro {
    pub id: String,
    pub com: String,
    pub pessoa: Option<String>,
    pub avatar: Option<String>,
    pub previa: String,
    pub silenciado: bool,
    pub nao_lido: bool,
    pub online: bool,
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
struct UltimaRemota {
    #[serde(default)]
    content: String,
    sender_id: String,
    created_at: String,
    #[serde(default)]
    attachments: Value,
    #[serde(default)]
    call: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ConversaRemota {
    #[serde(alias = "conversationId")]
    id: String,
    other_user: Option<ParticipanteRemoto>,
    #[serde(default)]
    last_message: Option<UltimaRemota>,
    #[serde(default)]
    muted: bool,
}

impl ConversaRemota {
    fn nao_lida(&self, eu: &str, lida_ate: Option<&String>) -> bool {
        !self.muted
            && self.last_message.as_ref().is_some_and(|ultima| {
                ultima.sender_id != eu && lida_ate.is_none_or(|lida| ultima.created_at > *lida)
            })
    }
}

fn ha_anexos(brutos: &Value) -> bool {
    match brutos {
        Value::Array(lista) => !lista.is_empty(),
        Value::String(texto) => !matches!(texto.as_str(), "" | "[]"),
        _ => false,
    }
}

fn previa(texto: &str, tem_anexo: bool, chamada: bool) -> String {
    let corrido = texto.split_whitespace().collect::<Vec<_>>().join(" ");
    match corrido.as_str() {
        "" if tem_anexo => "Anexo".to_owned(),
        "" if chamada => "Chamada".to_owned(),
        _ => corrido,
    }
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
        let previa = remota.last_message.as_ref().map(|ultima| {
            previa(
                &ultima.content,
                ha_anexos(&ultima.attachments),
                ultima.call.is_some(),
            )
        });
        Self {
            id: remota.id,
            com,
            pessoa,
            avatar,
            previa: previa.unwrap_or_default(),
            silenciado: remota.muted,
            nao_lido: false,
            online: false,
        }
    }
}

pub fn receber_nos_sussurros(
    sussurros: &mut Vec<Sussurro>,
    conversa: &str,
    mensagem: &Mensagem,
    conta: bool,
) -> bool {
    let Some(posicao) = sussurros
        .iter()
        .position(|sussurro| sussurro.id == conversa)
    else {
        return false;
    };
    let mut sussurro = sussurros.remove(posicao);
    sussurro.previa = previa(&mensagem.conteudo, !mensagem.anexos.is_empty(), false);
    sussurro.nao_lido |= conta && !sussurro.silenciado;
    sussurros.insert(0, sussurro);
    true
}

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
    let pessoas: Vec<&str> = conversas
        .iter()
        .filter_map(|conversa| conversa.other_user.as_ref()?.id.as_deref())
        .filter(|id| identificador_valido(id))
        .collect();
    let (lidas, presencas) = tokio::join!(lidas_dos_sussurros(), ler_presenca(&pessoas));
    let (lidas, presencas) = (lidas?, presencas?);
    let eu = usuario_atual()
        .map(|usuario| usuario.id)
        .unwrap_or_default();
    Ok(conversas
        .into_iter()
        .map(|conversa| {
            let nao_lido = conversa.nao_lida(&eu, lidas.get(&conversa.id));
            let mut sussurro = Sussurro::from(conversa);
            sussurro.nao_lido = nao_lido;
            sussurro.online = sussurro
                .pessoa
                .as_ref()
                .and_then(|id| presencas.get(id))
                .is_some_and(|estado| estado != PRESENCA_OFFLINE);
            sussurro
        })
        .collect())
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
    recibo: Option<String>,
) -> Result<Mensagem, ErroDeAcesso> {
    let base = base_da_conversa(&conversa)?;
    enviar_com_anexos_em(&base, conteudo, responde_a, Vec::new(), recibo).await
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
         "avatarUrl":"/uploads/outra.webp","displayFont":null},
         "lastMessage":{"content":"bom\ndia","senderId":"u2","createdAt":"2026-12-14T10:00:00.000Z","attachments":"[]","call":null},
         "updatedAt":"2026-12-14T10:00:00.000Z","muted":false},
        {"id":"d2","otherUser":{"id":"u3","username":"terceira","displayName":null,
         "avatarUrl":"https://cdn.exemplo/terceira.webp","displayFont":null},
         "lastMessage":{"content":"","senderId":"u3","createdAt":"2026-12-13T10:00:00.000Z","attachments":"[{\"url\":\"/uploads/a.png\"}]"},
         "updatedAt":"2026-12-13T10:00:00.000Z","muted":true},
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
            ("GET", "/api/reads/dm", Some("velho")) => Resposta::com(
                200,
                r#"{"data":{"d1":{"mine":"2026-12-14T09:00:00.000Z","other":null}}}"#,
            ),
            ("GET", "/api/profile/presence?ids=u2,u3", Some("velho")) => {
                Resposta::com(200, r#"{"data":{"u2":"ONLINE","u3":"OFFLINE"}}"#)
            }
            ("GET", "/api/dm/d1/messages?limit=50", Some("velho"))
            | ("GET", "/api/dm/d1/messages?limit=50&cursor=cur_0", Some("velho")) => {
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
            ..Sussurro::default()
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
                Sussurro {
                    previa: "bom dia".into(),
                    nao_lido: true,
                    online: true,
                    ..da_pessoa(
                        "u2",
                        com_avatar(
                            "d1",
                            "Outra Pessoa",
                            format!("{}/uploads/outra.webp", servidor.endereco)
                        )
                    )
                },
                Sussurro {
                    previa: "Anexo".into(),
                    silenciado: true,
                    ..da_pessoa(
                        "u3",
                        com_avatar("d2", "terceira", "https://cdn.exemplo/terceira.webp".into())
                    )
                },
                sussurro("d3", "Usuário"),
            ])
        );
        assert_eq!(servidor.quantos("GET", "/api/dm"), 1);
    }

    #[test]
    fn so_fica_nao_lida_a_mensagem_alheia_depois_da_ultima_leitura() {
        let conversa = |remetente: &str, silenciada: bool| ConversaRemota {
            id: "d1".into(),
            other_user: None,
            last_message: Some(UltimaRemota {
                content: "oi".into(),
                sender_id: remetente.into(),
                created_at: "2026-12-14T10:00:00.000Z".into(),
                attachments: Value::Null,
                call: None,
            }),
            muted: silenciada,
        };
        let antes = "2026-12-14T09:59:59.999Z".to_owned();
        let depois = "2026-12-14T10:00:00.000Z".to_owned();
        assert!(conversa("u2", false).nao_lida("u", None));
        assert!(conversa("u2", false).nao_lida("u", Some(&antes)));
        assert!(!conversa("u2", false).nao_lida("u", Some(&depois)));
        assert!(!conversa("u", false).nao_lida("u", None));
        assert!(!conversa("u2", true).nao_lida("u", None));
    }

    #[test]
    fn a_mensagem_ao_vivo_sobe_a_conversa_troca_a_previa_e_so_conta_quando_deve() {
        let mensagem = Mensagem {
            conteudo: " duas\n linhas ".into(),
            ..Mensagem::default()
        };
        let mut lista = vec![
            sussurro("d1", "Uma"),
            sussurro("d2", "Outra"),
            Sussurro {
                silenciado: true,
                ..sussurro("d3", "Calada")
            },
        ];
        assert!(receber_nos_sussurros(&mut lista, "d2", &mensagem, true));
        assert_eq!(
            lista[0],
            Sussurro {
                previa: "duas linhas".into(),
                nao_lido: true,
                ..sussurro("d2", "Outra")
            }
        );
        assert!(receber_nos_sussurros(&mut lista, "d2", &mensagem, false));
        assert!(lista[0].nao_lido);
        assert!(receber_nos_sussurros(&mut lista, "d1", &mensagem, false));
        assert!(!lista[0].nao_lido);
        assert!(receber_nos_sussurros(&mut lista, "d3", &mensagem, true));
        assert!(!lista[0].nao_lido);
        assert!(!receber_nos_sussurros(&mut lista, "d9", &mensagem, true));
        assert_eq!(
            lista.iter().map(|s| s.id.as_str()).collect::<Vec<_>>(),
            ["d3", "d1", "d2"]
        );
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
        assert_eq!(servidor.quantos("GET", "/api/dm/d1/messages?limit=50"), 1);
        assert_eq!(
            servidor.quantos("GET", "/api/dm/d1/messages?limit=50&cursor=cur_0"),
            1
        );
    }

    #[tokio::test]
    async fn resposta_enviada_no_sussurro_leva_o_id_do_original_e_volta_com_a_referencia() {
        let (_serie, servidor) = preparar(api_de_sussurros).await;
        let enviada = enviar_no_sussurro(
            "d1".into(),
            " olá ".into(),
            Some("m1".into()),
            Some("r1".into()),
        )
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
            json!({ "content": "olá", "replyToId": "m1", "clientNonce": "r1" })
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
                enviar_no_sussurro(conversa.into(), "oi".into(), None, None).await,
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
