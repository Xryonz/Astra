use std::time::Duration;

use futures_util::SinkExt;
use serde::Deserialize;
use serde_json::{json, Value};
use tokio::net::TcpStream;
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::{MaybeTlsStream, WebSocketStream};

pub(crate) const PONG: &str = "3";
pub(crate) const PRESENCA: &str = r#"42["heartbeat"]"#;

#[derive(Debug, PartialEq)]
pub(crate) enum Quadro {
    Abertura(Duration),
    Ping,
    Conectado,
    Recusado,
    Desconexao,
    Evento(String, Value),
    Ignorado,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct AberturaRemota {
    ping_interval: u64,
    ping_timeout: u64,
}

pub(crate) fn interpretar(texto: &str) -> Quadro {
    if let Some(abertura) = texto.strip_prefix('0') {
        return interpretar_abertura(abertura);
    }
    if let Some(evento) = texto.strip_prefix("42") {
        return interpretar_evento(evento);
    }
    match texto {
        "2" => Quadro::Ping,
        _ if texto.starts_with("40") => Quadro::Conectado,
        _ if texto.starts_with("41") => Quadro::Desconexao,
        _ if texto.starts_with("44") => Quadro::Recusado,
        _ => Quadro::Ignorado,
    }
}

fn interpretar_abertura(json: &str) -> Quadro {
    match serde_json::from_str::<AberturaRemota>(json) {
        Ok(abertura) => Quadro::Abertura(Duration::from_millis(
            abertura.ping_interval + abertura.ping_timeout,
        )),
        Err(_) => Quadro::Ignorado,
    }
}

fn interpretar_evento(texto: &str) -> Quadro {
    let argumentos = texto.trim_start_matches(|c: char| c.is_ascii_digit());
    let Ok(partes) = serde_json::from_str::<Vec<Value>>(argumentos) else {
        return Quadro::Ignorado;
    };
    let mut partes = partes.into_iter();
    match (partes.next(), partes.next()) {
        (Some(Value::String(nome)), dados) => Quadro::Evento(nome, dados.unwrap_or(Value::Null)),
        _ => Quadro::Ignorado,
    }
}

pub(crate) fn quadro_de_conexao(acesso: &str) -> String {
    format!("40{}", json!({ "token": acesso }))
}

pub(crate) fn quadro_de_evento(nome: &str, argumento: &str) -> String {
    format!("42{}", json!([nome, argumento]))
}

pub(crate) fn recuar(espera: Duration, maxima: Duration) -> Duration {
    (espera * 2).min(maxima)
}

pub(crate) type Soquete = WebSocketStream<MaybeTlsStream<TcpStream>>;

pub(crate) async fn enviar(soquete: &mut Soquete, texto: &str) -> bool {
    soquete.send(Message::text(texto)).await.is_ok()
}

pub(crate) async fn pulsar(soquete: &mut Soquete, sala_de_voz: Option<&str>) -> bool {
    if !enviar(soquete, PRESENCA).await {
        return false;
    }
    match sala_de_voz {
        Some(sala) => enviar(soquete, &quadro_de_evento("voice_keepalive", sala)).await,
        None => true,
    }
}

pub(crate) async fn sincronizar_sala(
    soquete: &mut Soquete,
    entrado: &mut Option<String>,
    desejado: Option<String>,
    sair: &str,
    entrar: &str,
) -> bool {
    if *entrado == desejado {
        return true;
    }
    if let Some(antigo) = entrado.take() {
        if !enviar(soquete, &quadro_de_evento(sair, &antigo)).await {
            return false;
        }
    }
    if let Some(novo) = desejado {
        if !enviar(soquete, &quadro_de_evento(entrar, &novo)).await {
            return false;
        }
        *entrado = Some(novo);
    }
    true
}

#[cfg(test)]
mod testes {
    use super::*;

    const ABERTURA: &str = r#"0{"sid":"s1","upgrades":[],"pingInterval":25000,"pingTimeout":20000,"maxPayload":1000000}"#;
    const ADMITIDO: &str = r#"40{"sid":"s1"}"#;
    const NEGADO: &str = r#"44{"message":"INVALID_TOKEN"}"#;

    #[test]
    fn abertura_do_servidor_vira_o_silencio_tolerado() {
        assert_eq!(
            interpretar(ABERTURA),
            Quadro::Abertura(Duration::from_millis(45_000))
        );
    }

    #[test]
    fn abertura_ilegivel_e_ignorada() {
        assert_eq!(interpretar("0{}"), Quadro::Ignorado);
        assert_eq!(interpretar("0"), Quadro::Ignorado);
    }

    #[test]
    fn ping_conexao_desconexao_e_recusa_viram_quadros() {
        assert_eq!(interpretar("2"), Quadro::Ping);
        assert_eq!(interpretar(ADMITIDO), Quadro::Conectado);
        assert_eq!(interpretar("41"), Quadro::Desconexao);
        assert_eq!(interpretar(NEGADO), Quadro::Recusado);
    }

    #[test]
    fn evento_vira_nome_e_primeiro_argumento() {
        assert_eq!(
            interpretar(r#"42["new_message",{"id":"m1"}]"#),
            Quadro::Evento("new_message".into(), json!({ "id": "m1" }))
        );
    }

    #[test]
    fn evento_com_numero_de_confirmacao_e_lido_do_mesmo_jeito() {
        assert_eq!(
            interpretar(r#"42137["x",1]"#),
            Quadro::Evento("x".into(), json!(1))
        );
    }

    #[test]
    fn evento_sem_argumento_leva_nulo() {
        assert_eq!(
            interpretar(r#"42["x"]"#),
            Quadro::Evento("x".into(), Value::Null)
        );
    }

    #[test]
    fn binario_e_lixo_sao_ignorados() {
        for texto in [
            r#"451-["x",{"_placeholder":true,"num":0}]"#,
            "",
            "4",
            "9",
            "42nao-json",
            "42[1,2]",
            r#"42/chat,["x"]"#,
        ] {
            assert_eq!(interpretar(texto), Quadro::Ignorado, "{texto}");
        }
    }

    #[test]
    fn quadro_de_conexao_leva_o_token_escapado() {
        assert_eq!(quadro_de_conexao(r#"a"b"#), r#"40{"token":"a\"b"}"#);
    }

    #[test]
    fn quadro_de_evento_leva_nome_e_argumento() {
        assert_eq!(
            quadro_de_evento("join_channel", "c1"),
            r#"42["join_channel","c1"]"#
        );
    }

    #[test]
    fn recuo_dobra_a_espera_ate_o_maximo() {
        let maxima = Duration::from_secs(30);
        assert_eq!(
            recuar(Duration::from_secs(1), maxima),
            Duration::from_secs(2)
        );
        assert_eq!(recuar(Duration::from_secs(16), maxima), maxima);
        assert_eq!(recuar(maxima, maxima), maxima);
    }
}
