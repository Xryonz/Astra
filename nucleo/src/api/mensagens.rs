use reqwest::{Method, StatusCode};
use serde::Deserialize;
use serde_json::{json, Value};
use uuid::Uuid;

use crate::acesso::{
    autenticada, endereco, erro_do_status, identificador_valido, ler_dados, pedido,
};
use crate::api::anexos::{anexos_de, endereco_da_imagem, Anexo, AnexoDoOriginal};
use crate::api::sessao::{nome_para_exibir, ErroDeAcesso};

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Referencia {
    pub id: String,
    pub autor: String,
    pub resumo: String,
    pub anexo_do_original: Option<AnexoDoOriginal>,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Mensagem {
    pub id: String,
    pub autor: String,
    pub autor_id: String,
    pub avatar: Option<String>,
    pub conteudo: String,
    pub criada_em: String,
    pub editada: bool,
    pub fixada: bool,
    pub responde_a: Option<Referencia>,
    pub anexos: Vec<Anexo>,
    pub mencoes: Vec<String>,
    pub recibo: Option<String>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PaginaDeMensagens {
    pub mensagens: Vec<Mensagem>,
    pub proxima: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct AutorRemoto {
    #[serde(default)]
    id: String,
    username: String,
    display_name: Option<String>,
    avatar_url: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ReferenciaRemota {
    id: String,
    #[serde(default)]
    content: String,
    author_name: Option<String>,
    #[serde(default)]
    anexo_do_original: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct MensagemRemota {
    id: String,
    content: String,
    created_at: String,
    #[serde(default)]
    edited: bool,
    #[serde(default)]
    pinned: bool,
    author: AutorRemoto,
    reply_to: Option<ReferenciaRemota>,
    #[serde(default)]
    attachments: Value,
    #[serde(default)]
    mentions: Vec<String>,
    #[serde(default)]
    client_nonce: Option<String>,
}

#[derive(Deserialize)]
struct EdicaoRemota {
    content: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PaginaRemota {
    items: Vec<MensagemRemota>,
    next_cursor: Option<String>,
}

const AUTOR_DESCONHECIDO: &str = "Usuário";

impl From<ReferenciaRemota> for Referencia {
    fn from(remota: ReferenciaRemota) -> Self {
        Self {
            id: remota.id,
            autor: nome_para_exibir(remota.author_name, AUTOR_DESCONHECIDO),
            resumo: remota.content,
            anexo_do_original: remota
                .anexo_do_original
                .as_deref()
                .map(AnexoDoOriginal::do_servidor),
        }
    }
}

impl From<MensagemRemota> for Mensagem {
    fn from(remota: MensagemRemota) -> Self {
        Self {
            id: remota.id,
            autor: nome_para_exibir(remota.author.display_name, &remota.author.username),
            autor_id: remota.author.id,
            avatar: endereco_da_imagem(remota.author.avatar_url),
            conteudo: remota.content,
            criada_em: remota.created_at,
            editada: remota.edited,
            fixada: remota.pinned,
            responde_a: remota.reply_to.map(Referencia::from),
            anexos: anexos_de(&remota.attachments, &endereco("")),
            mencoes: remota.mentions,
            recibo: remota.client_nonce,
        }
    }
}

const LIMITE_DA_MENSAGEM: usize = 4000;
const POR_PAGINA: u8 = 50;

pub async fn listar_mensagens(
    canal: String,
    antes: Option<String>,
) -> Result<PaginaDeMensagens, ErroDeAcesso> {
    if !identificador_valido(&canal) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    listar_em(&format!("/api/channels/{canal}"), antes).await
}

pub(crate) async fn listar_em(
    base: &str,
    antes: Option<String>,
) -> Result<PaginaDeMensagens, ErroDeAcesso> {
    if !antes.as_deref().is_none_or(identificador_valido) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = match &antes {
        Some(cursor) => format!("{base}/messages?limit={POR_PAGINA}&cursor={cursor}"),
        None => format!("{base}/messages?limit={POR_PAGINA}"),
    };
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let pagina: PaginaRemota = ler_dados(resposta).await?;
    Ok(PaginaDeMensagens {
        mensagens: pagina.items.into_iter().map(Mensagem::from).collect(),
        proxima: pagina.next_cursor,
    })
}

fn texto_da_mensagem(conteudo: &str) -> Option<&str> {
    let texto = conteudo.trim();
    (!texto.is_empty() && texto.encode_utf16().count() <= LIMITE_DA_MENSAGEM).then_some(texto)
}

pub fn novo_recibo() -> String {
    Uuid::new_v4().simple().to_string()
}

pub async fn enviar_mensagem(
    canal: String,
    conteudo: String,
    responde_a: Option<String>,
    recibo: Option<String>,
) -> Result<Mensagem, ErroDeAcesso> {
    let base = base_do_canal(&canal)?;
    enviar_com_anexos_em(&base, conteudo, responde_a, Vec::new(), recibo).await
}

pub(crate) fn texto_com_anexos(conteudo: &str, ha_anexos: bool) -> Option<&str> {
    let texto = conteudo.trim();
    if texto.is_empty() {
        return ha_anexos.then_some(texto);
    }
    texto_da_mensagem(texto)
}

pub(crate) async fn enviar_com_anexos_em(
    base: &str,
    conteudo: String,
    responde_a: Option<String>,
    anexos: Vec<Value>,
    recibo: Option<String>,
) -> Result<Mensagem, ErroDeAcesso> {
    let Some(texto) = texto_com_anexos(&conteudo, !anexos.is_empty())
        .filter(|_| responde_a.as_deref().is_none_or(identificador_valido))
    else {
        return Err(ErroDeAcesso::DadosInvalidos);
    };
    let mut corpo = json!({ "content": texto });
    if let Some(original) = &responde_a {
        corpo["replyToId"] = json!(original);
    }
    if !anexos.is_empty() {
        corpo["attachments"] = Value::Array(anexos);
    }
    if let Some(recibo) = recibo {
        corpo["clientNonce"] = json!(recibo);
    }
    let caminho = format!("{base}/messages");
    let resposta = autenticada(|acesso| {
        pedido(Method::POST, &caminho)
            .bearer_auth(acesso)
            .json(&corpo)
    })
    .await?;
    let enviada: MensagemRemota = ler_dados(resposta).await?;
    Ok(Mensagem::from(enviada))
}

pub(crate) fn base_do_canal(canal: &str) -> Result<String, ErroDeAcesso> {
    identificador_valido(canal)
        .then(|| format!("/api/channels/{canal}"))
        .ok_or(ErroDeAcesso::DadosInvalidos)
}

pub(crate) async fn enviar_so_o_anexo(
    base: Result<String, ErroDeAcesso>,
    responde_a: Option<String>,
    anexo: Value,
) -> Result<Mensagem, ErroDeAcesso> {
    enviar_com_anexos_em(&base?, String::new(), responde_a, vec![anexo], None).await
}

pub async fn editar_mensagem(
    canal: String,
    mensagem: String,
    conteudo: String,
) -> Result<String, ErroDeAcesso> {
    let Some(texto) = texto_da_mensagem(&conteudo)
        .filter(|_| identificador_valido(&canal) && identificador_valido(&mensagem))
    else {
        return Err(ErroDeAcesso::DadosInvalidos);
    };
    let caminho = format!("/api/channels/{canal}/messages/{mensagem}");
    let resposta = autenticada(|acesso| {
        pedido(Method::PATCH, &caminho)
            .bearer_auth(acesso)
            .json(&json!({ "content": texto }))
    })
    .await?;
    if resposta.status() == StatusCode::FORBIDDEN {
        return Err(ErroDeAcesso::Recusado);
    }
    let editada: EdicaoRemota = ler_dados(resposta).await?;
    Ok(editada.content)
}

pub async fn apagar_mensagem(canal: String, mensagem: String) -> Result<(), ErroDeAcesso> {
    if !identificador_valido(&canal) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    apagar_em(&format!("/api/channels/{canal}"), mensagem).await
}

pub(crate) async fn apagar_em(base: &str, mensagem: String) -> Result<(), ErroDeAcesso> {
    if !identificador_valido(&mensagem) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("{base}/messages/{mensagem}");
    let resposta =
        autenticada(|acesso| pedido(Method::DELETE, &caminho).bearer_auth(acesso)).await?;
    match resposta.status() {
        status if status.is_success() || status == StatusCode::NOT_FOUND => Ok(()),
        StatusCode::FORBIDDEN => Err(ErroDeAcesso::Recusado),
        status => Err(erro_do_status(status)),
    }
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::aparelho;
    use crate::api::sessao::usuario_atual;
    use crate::servidor_falso::{Recebido, Resposta};

    const MENSAGENS: &str = r#"{"data":{"items":[
        {"id":"m1","content":"bom dia","createdAt":"2026-12-06T09:00:00.000Z","kind":null,"mentions":["u2"],
         "author":{"id":"u1","username":"pessoa","displayName":"Pessoa de Teste","avatarUrl":"/uploads/pessoa.webp"}},
        {"id":"m2","content":"oi","createdAt":"2026-12-06T09:01:30.000Z","attachments":[],"edited":true,
         "author":{"id":"u2","username":"outra","displayName":null,"avatarUrl":"https://cdn.exemplo/outra.webp"}}
    ],"nextCursor":null,"hasMore":false}}"#;

    const COM_ANEXOS: &str = r#"{"data":{"items":[
        {"id":"m3","content":"","createdAt":"2026-12-06T09:02:00.000Z","attachments":[
            {"url":"/uploads/a.png","thumbUrl":"/uploads/a_t.webp","type":"image/png","name":"a.png",
             "size":1200,"width":640,"height":480,"blurhash":"LEHV6nWB2yk8"},
            {"url":"https://cdn.exemplo/g.gif","type":"image/gif","name":"g.gif","size":9000}
        ],"author":{"id":"u1","username":"pessoa","displayName":null,"avatarUrl":null}},
        {"id":"m4","content":"sem anexo","createdAt":"2026-12-06T09:03:00.000Z","attachments":null,
         "author":{"id":"u1","username":"pessoa","displayName":null,"avatarUrl":null}}
    ],"nextCursor":null,"hasMore":false}}"#;

    fn api_de_anexos(recebido: &Recebido) -> Resposta {
        match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/channels/ch1/messages?limit=50", Some("velho")) => {
                Resposta::com(200, COM_ANEXOS)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn anexos_da_pagina_chegam_com_o_endereco_do_servidor_e_a_mensagem_sem_anexo_fica_vazia()
    {
        let (_serie, servidor) = preparar(api_de_anexos).await;
        let pagina = listar_mensagens("ch1".into(), None).await.expect("pagina");
        let urls: Vec<Vec<String>> = pagina
            .mensagens
            .iter()
            .map(|m| m.anexos.iter().map(|a| a.url.clone()).collect())
            .collect();
        assert_eq!(
            urls,
            vec![
                vec![
                    format!("{}/uploads/a.png", servidor.endereco),
                    "https://cdn.exemplo/g.gif".to_string()
                ],
                vec![]
            ]
        );
    }

    fn api_de_mensagens(recebido: &Recebido) -> Resposta {
        match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/channels/ch1/messages?limit=50", Some("velho")) => Resposta::com(200, MENSAGENS),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn mensagens_da_api_viram_lista_na_ordem_recebida_com_autor_e_hora() {
        let (_serie, servidor) = preparar(api_de_mensagens).await;
        let esperadas = vec![
            Mensagem {
                mencoes: vec!["u2".into()],
                recibo: None,
                id: "m1".into(),
                autor: "Pessoa de Teste".into(),
                autor_id: "u1".into(),
                avatar: Some(format!("{}/uploads/pessoa.webp", servidor.endereco)),
                conteudo: "bom dia".into(),
                criada_em: "2026-12-06T09:00:00.000Z".into(),
                editada: false,
                fixada: false,
                responde_a: None,
                anexos: vec![],
            },
            Mensagem {
                mencoes: Vec::new(),
                recibo: None,
                id: "m2".into(),
                autor: "outra".into(),
                autor_id: "u2".into(),
                avatar: Some("https://cdn.exemplo/outra.webp".into()),
                conteudo: "oi".into(),
                criada_em: "2026-12-06T09:01:30.000Z".into(),
                editada: true,
                fixada: false,
                responde_a: None,
                anexos: vec![],
            },
        ];
        assert_eq!(
            listar_mensagens("ch1".into(), None).await,
            Ok(PaginaDeMensagens {
                mensagens: esperadas,
                proxima: None
            })
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("GET", "/api/channels/ch1/messages?limit=50")
        );
        assert_eq!(
            recebidos[0]
                .cabecalhos
                .get("x-device-id")
                .map(String::as_str),
            Some(aparelho::identificador())
        );
    }

    #[tokio::test]
    async fn mensagens_com_acesso_vencido_renovam_e_repetem_o_pedido() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/channels/ch1/messages?limit=50", Some("novo")) => {
                        Resposta::com(200, MENSAGENS)
                    }
                    ("/api/auth/refresh", Some("renovacao-velha")) => Resposta::com(200, RENOVADOS),
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        assert_eq!(
            listar_mensagens("ch1".into(), None)
                .await
                .map(|pagina| pagina.mensagens.len()),
            Ok(2)
        );
        assert_eq!(
            servidor.quantos("GET", "/api/channels/ch1/messages?limit=50"),
            2
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn mensagens_de_canal_negado_viram_erro_do_servidor_e_mantem_a_sessao() {
        let (_serie, servidor) =
            preparar(|_| Resposta::com(403, r#"{"error":"Acesso negado"}"#)).await;
        assert_eq!(
            listar_mensagens("ch1".into(), None).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn mensagens_de_canal_com_id_estranho_nem_chegam_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_mensagens).await;
        for canal in ["", "a/b", "../servers", "a b", "ch1?limit=50"] {
            assert_eq!(
                listar_mensagens(canal.into(), None).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{canal:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn mensagens_com_cursor_estranho_nem_chegam_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_mensagens).await;
        for cursor in ["", "a/b", "a b", "a?b=1", "a&limit=50", "../x", "a=b"] {
            assert_eq!(
                listar_mensagens("ch1".into(), Some(cursor.into())).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{cursor:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn pagina_com_mais_mensagens_devolve_o_cursor_da_resposta() {
        let (_serie, _servidor) = preparar(|_| {
            Resposta::com(
                200,
                r#"{"data":{"items":[
                    {"id":"m1","content":"a","createdAt":"2026-12-06T09:00:00.000Z",
                     "author":{"username":"pessoa","displayName":null}}
                ],"nextCursor":"eyJpZCI6Im0xIn0","hasMore":true}}"#,
            )
        })
        .await;
        let pagina = listar_mensagens("ch1".into(), None).await;
        assert_eq!(
            pagina.map(|pagina| pagina.proxima),
            Ok(Some("eyJpZCI6Im0xIn0".to_owned()))
        );
    }

    #[tokio::test]
    async fn pagina_anterior_pede_o_cursor_na_consulta_e_chega_sem_proxima_no_fim() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/channels/ch1/messages?limit=50&cursor=cur_1-x", Some("velho")) => {
                        Resposta::com(
                            200,
                            r#"{"data":{"items":[
                        {"id":"m0","content":"antes","createdAt":"2026-12-05T09:00:00.000Z",
                         "author":{"username":"pessoa","displayName":null}}
                    ],"nextCursor":null,"hasMore":false}}"#,
                        )
                    }
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        let pagina = listar_mensagens("ch1".into(), Some("cur_1-x".into()))
            .await
            .unwrap();
        assert_eq!(
            pagina
                .mensagens
                .iter()
                .map(|m| m.id.as_str())
                .collect::<Vec<_>>(),
            ["m0"]
        );
        assert_eq!(pagina.proxima, None);
        assert_eq!(
            servidor.quantos("GET", "/api/channels/ch1/messages?limit=50&cursor=cur_1-x"),
            1
        );
    }

    #[tokio::test]
    async fn mensagens_sem_itens_na_resposta_viram_erro_do_servidor() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(200, r#"{"data":{}}"#)).await;
        assert_eq!(
            listar_mensagens("ch1".into(), None).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    const ENVIADA: &str = r#"{"data":{"id":"m9","content":"olá","createdAt":"2026-12-06T10:00:00.000Z",
        "attachments":[],"reactions":[],
        "author":{"id":"u","username":"pessoa","displayName":"Pessoa Nova","avatarUrl":null}}}"#;

    fn api_de_envio(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("POST", "/api/channels/ch1/messages", Some("velho")) => Resposta::com(201, ENVIADA),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn corpo_enviado(recebido: &Recebido) -> serde_json::Value {
        serde_json::from_str(&recebido.corpo).unwrap()
    }

    #[tokio::test]
    async fn mensagem_enviada_vai_em_post_sem_espacos_nas_pontas_e_volta_como_mensagem() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let esperada = Mensagem {
            mencoes: Vec::new(),
            recibo: None,
            id: "m9".into(),
            autor: "Pessoa Nova".into(),
            autor_id: "u".into(),
            avatar: None,
            conteudo: "olá".into(),
            criada_em: "2026-12-06T10:00:00.000Z".into(),
            editada: false,
            fixada: false,
            responde_a: None,
            anexos: vec![],
        };
        assert_eq!(
            enviar_mensagem("ch1".into(), "  olá \n".into(), None, Some("r1".into())).await,
            Ok(esperada)
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("POST", "/api/channels/ch1/messages")
        );
        assert_eq!(
            corpo_enviado(&recebidos[0]),
            json!({ "content": "olá", "clientNonce": "r1" })
        );
        assert_eq!(
            recebidos[0]
                .cabecalhos
                .get("x-device-id")
                .map(String::as_str),
            Some(aparelho::identificador())
        );
    }

    const ENVIADA_COMO_RESPOSTA: &str = r#"{"data":{"id":"m10","content":"concordo","createdAt":"2026-12-06T10:05:00.000Z",
        "attachments":[],"reactions":[],
        "author":{"id":"u","username":"pessoa","displayName":"Pessoa Nova","avatarUrl":null},
        "replyTo":{"id":"m1","content":"bom dia","authorId":"u1","authorName":"Pessoa de Teste",
                   "authorAvatar":null,"authorFont":null}}}"#;

    fn referencia(id: &str, autor: &str, resumo: &str) -> Option<Referencia> {
        Some(Referencia {
            id: id.into(),
            autor: autor.into(),
            resumo: resumo.into(),
            anexo_do_original: None,
        })
    }

    #[tokio::test]
    async fn resposta_enviada_leva_o_id_do_original_e_volta_com_a_referencia() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/channels/ch1/messages", Some("velho")) => {
                        Resposta::com(201, ENVIADA_COMO_RESPOSTA)
                    }
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        let enviada = enviar_mensagem("ch1".into(), "concordo".into(), Some("m1".into()), None)
            .await
            .unwrap();
        assert_eq!(
            enviada.responde_a,
            referencia("m1", "Pessoa de Teste", "bom dia")
        );
        assert_eq!(
            corpo_enviado(&servidor.recebidos()[0]),
            json!({ "content": "concordo", "replyToId": "m1" })
        );
    }

    #[tokio::test]
    async fn resposta_a_original_com_id_estranho_nem_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        for original in ["", "a/b", "m 1", "../x", "m1?x=1"] {
            assert_eq!(
                enviar_mensagem("ch1".into(), "olá".into(), Some(original.into()), None).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{original:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn referencia_da_lista_traz_autor_e_resumo_e_aguenta_original_apagado_e_autor_sem_nome() {
        let (_serie, _servidor) = preparar(|_| {
            Resposta::com(
                200,
                r#"{"data":{"items":[
                    {"id":"m3","content":"a","createdAt":"2026-12-06T09:00:00.000Z",
                     "author":{"id":"u1","username":"pessoa","displayName":null},
                     "replyTo":{"id":"m1","content":"","authorId":"u2","authorName":"Outra","authorAvatar":null,"authorFont":null}},
                    {"id":"m4","content":"b","createdAt":"2026-12-06T09:01:00.000Z",
                     "author":{"id":"u1","username":"pessoa","displayName":null},
                     "replyTo":{"id":"m2","content":"oi","authorId":"u2","authorName":null}},
                    {"id":"m5","content":"c","createdAt":"2026-12-06T09:02:00.000Z",
                     "author":{"id":"u1","username":"pessoa","displayName":null},"replyTo":null}
                ],"nextCursor":null,"hasMore":false}}"#,
            )
        })
        .await;
        let referencias: Vec<_> = listar_mensagens("ch1".into(), None)
            .await
            .unwrap()
            .mensagens
            .into_iter()
            .map(|m| m.responde_a)
            .collect();
        assert_eq!(
            referencias,
            vec![
                referencia("m1", "Outra", ""),
                referencia("m2", "Usuário", "oi"),
                None
            ]
        );
    }

    #[tokio::test]
    async fn referencia_diz_o_tipo_do_anexo_do_original_e_tipo_desconhecido_conta_como_arquivo() {
        let (_serie, _servidor) = preparar(|_| {
            Resposta::com(
                200,
                r#"{"data":{"items":[
                    {"id":"m3","content":"a","createdAt":"2026-12-06T09:00:00.000Z",
                     "author":{"id":"u1","username":"pessoa","displayName":null},
                     "replyTo":{"id":"m1","content":"","authorName":"Outra","anexoDoOriginal":"image"}},
                    {"id":"m4","content":"b","createdAt":"2026-12-06T09:01:00.000Z",
                     "author":{"id":"u1","username":"pessoa","displayName":null},
                     "replyTo":{"id":"m2","content":"","authorName":"Outra","anexoDoOriginal":"gif"}},
                    {"id":"m5","content":"c","createdAt":"2026-12-06T09:02:00.000Z",
                     "author":{"id":"u1","username":"pessoa","displayName":null},
                     "replyTo":{"id":"m6","content":"","authorName":"Outra","anexoDoOriginal":"file"}},
                    {"id":"m7","content":"d","createdAt":"2026-12-06T09:03:00.000Z",
                     "author":{"id":"u1","username":"pessoa","displayName":null},
                     "replyTo":{"id":"m8","content":"","authorName":"Outra","anexoDoOriginal":"video"}}
                ],"nextCursor":null,"hasMore":false}}"#,
            )
        })
        .await;
        let tipos: Vec<_> = listar_mensagens("ch1".into(), None)
            .await
            .unwrap()
            .mensagens
            .into_iter()
            .map(|m| m.responde_a.and_then(|r| r.anexo_do_original))
            .collect();
        assert_eq!(
            tipos,
            vec![
                Some(AnexoDoOriginal::Imagem),
                Some(AnexoDoOriginal::Gif),
                Some(AnexoDoOriginal::Arquivo),
                Some(AnexoDoOriginal::Arquivo)
            ]
        );
    }

    #[tokio::test]
    async fn envio_com_acesso_vencido_renova_e_repete_o_pedido_com_o_mesmo_texto() {
        let (_serie, servidor) = preparar(|recebido| {
            match (
                recebido.metodo.as_str(),
                recebido.caminho.as_str(),
                recebido.portador(),
            ) {
                ("POST", "/api/channels/ch1/messages", Some("novo")) => Resposta::com(201, ENVIADA),
                ("POST", "/api/auth/refresh", Some("renovacao-velha")) => {
                    Resposta::com(200, RENOVADOS)
                }
                _ => Resposta::com(401, RECUSADO),
            }
        })
        .await;
        assert!(enviar_mensagem("ch1".into(), "olá".into(), None, None)
            .await
            .is_ok());
        assert_eq!(servidor.quantos("POST", "/api/channels/ch1/messages"), 2);
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
        let envios: Vec<_> = servidor
            .recebidos()
            .into_iter()
            .filter(|recebido| recebido.caminho == "/api/channels/ch1/messages")
            .map(|recebido| corpo_enviado(&recebido))
            .collect();
        assert_eq!(envios, vec![json!({ "content": "olá" }); 2]);
    }

    #[tokio::test]
    async fn envio_vazio_comprido_demais_ou_para_canal_estranho_nem_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let comprido = "a".repeat(4001);
        let emojis = "😀".repeat(2001);
        for (canal, texto) in [
            ("ch1", ""),
            ("ch1", "   \n\t "),
            ("ch1", comprido.as_str()),
            ("ch1", emojis.as_str()),
            ("", "olá"),
            ("a/b", "olá"),
            ("../servers", "olá"),
            ("ch1?x=1", "olá"),
        ] {
            assert_eq!(
                enviar_mensagem(canal.into(), texto.into(), None, None).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{canal:?} com {} bytes",
                texto.len()
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn envio_no_limite_de_4000_unidades_vai_ao_servidor_com_letras_e_com_emojis() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        for texto in ["a".repeat(4000), "😀".repeat(2000)] {
            assert!(enviar_mensagem("ch1".into(), texto, None, None)
                .await
                .is_ok());
        }
        assert_eq!(servidor.quantos("POST", "/api/channels/ch1/messages"), 2);
    }

    #[tokio::test]
    async fn envio_aceita_id_de_canal_com_hifen_e_sublinhado() {
        let (_serie, servidor) = preparar(|recebido| {
            if recebido.caminho == "/api/channels/ch-1_a/messages" {
                Resposta::com(201, ENVIADA)
            } else {
                Resposta::com(404, "{}")
            }
        })
        .await;
        assert!(enviar_mensagem("ch-1_a".into(), "olá".into(), None, None)
            .await
            .is_ok());
        assert_eq!(servidor.quantos("POST", "/api/channels/ch-1_a/messages"), 1);
    }

    #[tokio::test]
    async fn envio_rapido_demais_vira_muitas_tentativas_e_mantem_a_sessao() {
        let (_serie, servidor) =
            preparar(|_| Resposta::com(429, r#"{"error":"rápido demais"}"#)).await;
        assert_eq!(
            enviar_mensagem("ch1".into(), "olá".into(), None, None).await,
            Err(ErroDeAcesso::MuitasTentativas)
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn envio_em_canal_negado_vira_erro_do_servidor_e_mantem_a_sessao() {
        let (_serie, servidor) =
            preparar(|_| Resposta::com(403, r#"{"error":"Acesso negado"}"#)).await;
        assert_eq!(
            enviar_mensagem("ch1".into(), "olá".into(), None, None).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn envio_sem_mensagem_na_resposta_vira_erro_do_servidor() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(201, r#"{"data":{}}"#)).await;
        assert_eq!(
            enviar_mensagem("ch1".into(), "olá".into(), None, None).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    const EDITADA: &str = r#"{"data":{"id":"m9","channelId":"ch1","authorId":"u","content":"novo texto",
        "edited":true,"createdAt":"2026-12-06T10:00:00.000Z"}}"#;
    const REMOVIDA: &str = r#"{"message":"Mensagem removida"}"#;

    fn api_de_edicao(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("PATCH", "/api/channels/ch1/messages/m9", Some("velho")) => {
                Resposta::com(200, EDITADA)
            }
            ("DELETE", "/api/channels/ch1/messages/m9", Some("velho")) => {
                Resposta::com(200, REMOVIDA)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn mensagem_editada_vai_em_patch_sem_espacos_nas_pontas_e_volta_o_texto_salvo() {
        let (_serie, servidor) = preparar(api_de_edicao).await;
        assert_eq!(
            editar_mensagem("ch1".into(), "m9".into(), "  novo texto \n".into()).await,
            Ok("novo texto".to_owned())
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("PATCH", "/api/channels/ch1/messages/m9")
        );
        assert_eq!(
            corpo_enviado(&recebidos[0]),
            json!({ "content": "novo texto" })
        );
    }

    #[tokio::test]
    async fn edicao_com_acesso_vencido_renova_e_repete_o_pedido_com_o_mesmo_texto() {
        let (_serie, servidor) = preparar(|recebido| {
            match (
                recebido.metodo.as_str(),
                recebido.caminho.as_str(),
                recebido.portador(),
            ) {
                ("PATCH", "/api/channels/ch1/messages/m9", Some("novo")) => {
                    Resposta::com(200, EDITADA)
                }
                ("POST", "/api/auth/refresh", Some("renovacao-velha")) => {
                    Resposta::com(200, RENOVADOS)
                }
                _ => Resposta::com(401, RECUSADO),
            }
        })
        .await;
        assert!(
            editar_mensagem("ch1".into(), "m9".into(), "novo texto".into())
                .await
                .is_ok()
        );
        assert_eq!(
            servidor.quantos("PATCH", "/api/channels/ch1/messages/m9"),
            2
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
        let edicoes: Vec<_> = servidor
            .recebidos()
            .into_iter()
            .filter(|recebido| recebido.metodo == "PATCH")
            .map(|recebido| corpo_enviado(&recebido))
            .collect();
        assert_eq!(edicoes, vec![json!({ "content": "novo texto" }); 2]);
    }

    #[tokio::test]
    async fn edicao_vazia_comprida_ou_com_id_estranho_nem_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_edicao).await;
        let comprido = "a".repeat(4001);
        let emojis = "😀".repeat(2001);
        for (canal, mensagem, texto) in [
            ("ch1", "m9", ""),
            ("ch1", "m9", "   \n\t "),
            ("ch1", "m9", comprido.as_str()),
            ("ch1", "m9", emojis.as_str()),
            ("", "m9", "olá"),
            ("ch1", "", "olá"),
            ("a/b", "m9", "olá"),
            ("ch1", "../m9", "olá"),
            ("ch1", "m9?x=1", "olá"),
            ("ch1", "m9/pin", "olá"),
        ] {
            assert_eq!(
                editar_mensagem(canal.into(), mensagem.into(), texto.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{canal:?} {mensagem:?} com {} bytes",
                texto.len()
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn edicao_no_limite_de_4000_unidades_vai_ao_servidor_com_letras_e_com_emojis() {
        let (_serie, servidor) = preparar(api_de_edicao).await;
        for texto in ["a".repeat(4000), "😀".repeat(2000)] {
            assert!(editar_mensagem("ch1".into(), "m9".into(), texto)
                .await
                .is_ok());
        }
        assert_eq!(
            servidor.quantos("PATCH", "/api/channels/ch1/messages/m9"),
            2
        );
    }

    #[tokio::test]
    async fn edicao_de_mensagem_alheia_vira_recusado_e_mantem_a_sessao() {
        let (_serie, servidor) =
            preparar(|_| Resposta::com(403, r#"{"error":"Sem permissão"}"#)).await;
        assert_eq!(
            editar_mensagem("ch1".into(), "m9".into(), "olá".into()).await,
            Err(ErroDeAcesso::Recusado)
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn edicao_sem_texto_na_resposta_vira_erro_do_servidor() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(200, r#"{"data":{}}"#)).await;
        assert_eq!(
            editar_mensagem("ch1".into(), "m9".into(), "olá".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[tokio::test]
    async fn mensagem_apagada_vai_em_delete_e_aceita_resposta_sem_data() {
        let (_serie, servidor) = preparar(api_de_edicao).await;
        assert_eq!(apagar_mensagem("ch1".into(), "m9".into()).await, Ok(()));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("DELETE", "/api/channels/ch1/messages/m9")
        );
        assert!(recebidos[0].corpo.is_empty());
    }

    #[tokio::test]
    async fn remocao_com_acesso_vencido_renova_e_repete_o_pedido() {
        let (_serie, servidor) = preparar(|recebido| {
            match (
                recebido.metodo.as_str(),
                recebido.caminho.as_str(),
                recebido.portador(),
            ) {
                ("DELETE", "/api/channels/ch1/messages/m9", Some("novo")) => {
                    Resposta::com(200, REMOVIDA)
                }
                ("POST", "/api/auth/refresh", Some("renovacao-velha")) => {
                    Resposta::com(200, RENOVADOS)
                }
                _ => Resposta::com(401, RECUSADO),
            }
        })
        .await;
        assert_eq!(apagar_mensagem("ch1".into(), "m9".into()).await, Ok(()));
        assert_eq!(
            servidor.quantos("DELETE", "/api/channels/ch1/messages/m9"),
            2
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn remocao_com_id_estranho_nem_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_edicao).await;
        for (canal, mensagem) in [
            ("", "m9"),
            ("ch1", ""),
            ("a/b", "m9"),
            ("ch1", "../m9"),
            ("ch1", "m9?x=1"),
            ("ch1", "m9/pin"),
        ] {
            assert_eq!(
                apagar_mensagem(canal.into(), mensagem.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{canal:?} {mensagem:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn remocao_negada_e_recusada_e_a_de_mensagem_que_ja_saiu_conta_como_feita() {
        for (status, esperado) in [(403, Err(ErroDeAcesso::Recusado)), (404, Ok(()))] {
            let (_serie, servidor) =
                preparar(move |_| Resposta::com(status, r#"{"error":"não"}"#)).await;
            assert_eq!(
                apagar_mensagem("ch1".into(), "m9".into()).await,
                esperado,
                "status {status}"
            );
            assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
            assert!(usuario_atual().is_some());
        }
    }

    #[tokio::test]
    async fn mensagem_sem_id_do_autor_nem_marca_de_editada_chega_com_valores_vazios() {
        let (_serie, _servidor) = preparar(|_| {
            Resposta::com(
                200,
                r#"{"data":{"items":[{"id":"b","content":"x","createdAt":"2026-12-06T09:00:00.000Z",
                    "author":{"username":"astra_bot","displayName":"Astra"}}],"nextCursor":null}}"#,
            )
        })
        .await;
        let pagina = listar_mensagens("ch1".into(), None).await.unwrap();
        assert_eq!(pagina.mensagens[0].autor_id, "");
        assert!(!pagina.mensagens[0].editada);
    }
}
