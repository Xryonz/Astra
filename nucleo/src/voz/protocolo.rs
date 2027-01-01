use std::fmt;

use serde::Deserialize;
use serde_json::json;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Sentido {
    Entrada,
    Saida,
}

impl Sentido {
    fn nome(self) -> &'static str {
        match self {
            Self::Entrada => "entrada",
            Self::Saida => "saida",
        }
    }
}

#[derive(Clone, PartialEq, Eq)]
pub enum Comando {
    Sala { url: String, token: String },
    Deixar,
    Mudo(bool),
    Surdo(bool),
    Silenciar { pessoa: String, silenciado: bool },
    Aparelhos,
    Usar { sentido: Sentido, nome: String },
    Sair,
}

impl Comando {
    pub fn linha(&self) -> String {
        match self {
            Self::Sala { url, token } => json!({ "cmd": "sala", "url": url, "token": token }),
            Self::Deixar => json!({ "cmd": "deixar" }),
            Self::Mudo(ligado) => json!({ "cmd": "mudo", "ligado": ligado }),
            Self::Surdo(ligado) => json!({ "cmd": "surdo", "ligado": ligado }),
            Self::Silenciar { pessoa, silenciado } => {
                let volume = if *silenciado { 0 } else { 100 };
                json!({ "cmd": "volume", "par": pessoa, "volume": volume })
            }
            Self::Aparelhos => json!({ "cmd": "aparelhos" }),
            Self::Usar { sentido, nome } => {
                json!({ "cmd": "usar", "sentido": sentido.nome(), "id": nome })
            }
            Self::Sair => json!({ "cmd": "sair" }),
        }
        .to_string()
    }
}

impl fmt::Debug for Comando {
    fn fmt(&self, formato: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Sala { url, .. } => formato
                .debug_struct("Sala")
                .field("url", url)
                .finish_non_exhaustive(),
            Self::Deixar => formato.write_str("Deixar"),
            Self::Mudo(ligado) => formato.debug_tuple("Mudo").field(ligado).finish(),
            Self::Surdo(ligado) => formato.debug_tuple("Surdo").field(ligado).finish(),
            Self::Silenciar { silenciado, .. } => formato
                .debug_struct("Silenciar")
                .field("silenciado", silenciado)
                .finish_non_exhaustive(),
            Self::Aparelhos => formato.write_str("Aparelhos"),
            Self::Usar { sentido, .. } => formato
                .debug_struct("Usar")
                .field("sentido", sentido)
                .finish_non_exhaustive(),
            Self::Sair => formato.write_str("Sair"),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Sinal {
    Mudo,
    Surdo,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Evento {
    Pronto,
    NaSala,
    Reconectando,
    Reconectou,
    CaiuDaSala {
        queda: bool,
        motivo: String,
    },
    Chegou(String),
    Saiu(String),
    Falando {
        par: Option<String>,
        falando: bool,
    },
    SinalDoPar {
        par: String,
        sinal: Sinal,
        ligado: bool,
    },
    Aparelhos {
        sentido: Sentido,
        nomes: Vec<String>,
    },
    Erro(String),
    MotorCaiu(String),
    SemMotor(String),
}

#[derive(Deserialize)]
struct Linha {
    ev: String,
    par: Option<String>,
    tipo: Option<String>,
    v: Option<String>,
    msg: Option<String>,
    #[serde(default)]
    aparelhos: Vec<AparelhoDoMotor>,
}

#[derive(Deserialize)]
struct AparelhoDoMotor {
    nome: String,
}

fn lista_de_aparelhos(tipo: &str, aparelhos: Vec<AparelhoDoMotor>) -> Option<Evento> {
    let sentido = match tipo {
        "entrada" => Sentido::Entrada,
        "saida" => Sentido::Saida,
        _ => return None,
    };
    let nomes = aparelhos
        .into_iter()
        .map(|aparelho| aparelho.nome)
        .collect();
    Some(Evento::Aparelhos { sentido, nomes })
}

pub fn interpretar(texto: &str) -> Option<Evento> {
    let linha: Linha = serde_json::from_str(texto.trim()).ok()?;
    let par = linha.par.filter(|par| !par.is_empty());
    let ligado = linha.v.as_deref() == Some("1");
    match linha.ev.as_str() {
        "pronto" => Some(Evento::Pronto),
        "estado" => estado(par, linha.v.as_deref()?, linha.tipo.as_deref(), linha.msg),
        "fala" => Some(Evento::Falando {
            par,
            falando: ligado,
        }),
        "estado-da-voz" => sinal_do_par(par?, linha.tipo.as_deref()?, ligado),
        "aparelhos" => lista_de_aparelhos(linha.tipo.as_deref()?, linha.aparelhos),
        "erro" => Some(Evento::Erro(linha.msg.unwrap_or_default())),
        _ => None,
    }
}

fn estado(
    par: Option<String>,
    valor: &str,
    tipo: Option<&str>,
    msg: Option<String>,
) -> Option<Evento> {
    match (par, valor) {
        (None, "connected") => Some(Evento::NaSala),
        (None, "reconnecting") => Some(Evento::Reconectando),
        (None, "reconnected") => Some(Evento::Reconectou),
        (None, "disconnected") => Some(Evento::CaiuDaSala {
            queda: tipo == Some("queda"),
            motivo: msg.unwrap_or_default(),
        }),
        (Some(par), "connected") => Some(Evento::Chegou(par)),
        (Some(par), _) => Some(Evento::Saiu(par)),
        (None, _) => None,
    }
}

fn sinal_do_par(par: String, tipo: &str, ligado: bool) -> Option<Evento> {
    let sinal = match tipo {
        "mudo" => Sinal::Mudo,
        "surdo" => Sinal::Surdo,
        _ => return None,
    };
    Some(Evento::SinalDoPar { par, sinal, ligado })
}

#[cfg(test)]
mod testes {
    use super::*;
    use serde_json::Value;

    fn como_json(comando: &Comando) -> Value {
        serde_json::from_str(&comando.linha()).expect("a linha deveria ser JSON")
    }

    #[test]
    fn comando_de_sala_leva_endereco_e_credencial() {
        let comando = Comando::Sala {
            url: "wss://voz.exemplo.test".into(),
            token: "credencial".into(),
        };
        assert_eq!(
            como_json(&comando),
            json!({"cmd":"sala","url":"wss://voz.exemplo.test","token":"credencial"})
        );
    }

    #[test]
    fn comandos_simples_levam_so_o_nome_e_o_estado() {
        assert_eq!(como_json(&Comando::Deixar), json!({"cmd":"deixar"}));
        assert_eq!(
            como_json(&Comando::Mudo(true)),
            json!({"cmd":"mudo","ligado":true})
        );
        assert_eq!(
            como_json(&Comando::Surdo(false)),
            json!({"cmd":"surdo","ligado":false})
        );
        assert_eq!(como_json(&Comando::Sair), json!({"cmd":"sair"}));
    }

    #[test]
    fn comando_de_mudo_desligado_leva_o_estado_pedido() {
        assert_eq!(
            como_json(&Comando::Mudo(false)),
            json!({"cmd":"mudo","ligado":false})
        );
    }

    #[test]
    fn fala_com_par_vazio_e_a_propria_pessoa() {
        assert_eq!(
            interpretar(r#"{"ev":"fala","par":"","v":"1"}"#),
            Some(Evento::Falando {
                par: None,
                falando: true
            })
        );
    }

    #[test]
    fn linha_de_comando_nao_tem_quebra_de_linha_no_meio() {
        let comando = Comando::Sala {
            url: "wss://a\nb".into(),
            token: "x\ny".into(),
        };
        assert!(!comando.linha().contains('\n'));
    }

    #[test]
    fn depuracao_do_comando_de_sala_esconde_a_credencial() {
        let comando = Comando::Sala {
            url: "wss://voz.exemplo.test".into(),
            token: "segredo-da-sala".into(),
        };
        let texto = format!("{comando:?}");
        assert!(texto.contains("wss://voz.exemplo.test"));
        assert!(!texto.contains("segredo-da-sala"));
    }

    #[test]
    fn motor_pronto_vira_pronto() {
        assert_eq!(interpretar(r#"{"ev":"pronto"}"#), Some(Evento::Pronto));
    }

    #[test]
    fn estado_sem_par_conectado_e_a_propria_entrada_na_sala() {
        assert_eq!(
            interpretar(r#"{"ev":"estado","v":"connected"}"#),
            Some(Evento::NaSala)
        );
    }

    #[test]
    fn queda_da_sala_leva_o_tipo_e_o_motivo() {
        let queda = r#"{"ev":"estado","tipo":"queda","v":"disconnected","msg":"SIGNAL_CLOSE"}"#;
        assert_eq!(
            interpretar(queda),
            Some(Evento::CaiuDaSala {
                queda: true,
                motivo: "SIGNAL_CLOSE".into()
            })
        );
        let saida = r#"{"ev":"estado","v":"disconnected"}"#;
        assert_eq!(
            interpretar(saida),
            Some(Evento::CaiuDaSala {
                queda: false,
                motivo: String::new()
            })
        );
    }

    #[test]
    fn estado_com_par_conectado_e_chegada_e_qualquer_outro_e_saida() {
        assert_eq!(
            interpretar(r#"{"ev":"estado","par":"ana","v":"connected"}"#),
            Some(Evento::Chegou("ana".into()))
        );
        assert_eq!(
            interpretar(r#"{"ev":"estado","par":"ana","v":"closed"}"#),
            Some(Evento::Saiu("ana".into()))
        );
    }

    #[test]
    fn estado_sem_valor_ou_de_valor_desconhecido_sem_par_e_ignorado() {
        assert_eq!(interpretar(r#"{"ev":"estado"}"#), None);
        assert_eq!(interpretar(r#"{"ev":"estado","v":"migrating"}"#), None);
    }

    #[test]
    fn reconexao_do_motor_vira_reconectando_e_reconectou() {
        assert_eq!(
            interpretar(r#"{"ev":"estado","v":"reconnecting"}"#),
            Some(Evento::Reconectando)
        );
        assert_eq!(
            interpretar(r#"{"ev":"estado","v":"reconnected"}"#),
            Some(Evento::Reconectou)
        );
    }

    #[test]
    fn fala_sem_par_e_a_propria_pessoa() {
        assert_eq!(
            interpretar(r#"{"ev":"fala","v":"1"}"#),
            Some(Evento::Falando {
                par: None,
                falando: true
            })
        );
        assert_eq!(
            interpretar(r#"{"ev":"fala","par":"ana","v":"0"}"#),
            Some(Evento::Falando {
                par: Some("ana".into()),
                falando: false
            })
        );
    }

    #[test]
    fn mudo_e_surdo_do_par_viram_sinal() {
        assert_eq!(
            interpretar(r#"{"ev":"estado-da-voz","par":"ana","tipo":"mudo","v":"1"}"#),
            Some(Evento::SinalDoPar {
                par: "ana".into(),
                sinal: Sinal::Mudo,
                ligado: true
            })
        );
        assert_eq!(
            interpretar(r#"{"ev":"estado-da-voz","par":"ana","tipo":"surdo","v":"0"}"#),
            Some(Evento::SinalDoPar {
                par: "ana".into(),
                sinal: Sinal::Surdo,
                ligado: false
            })
        );
    }

    #[test]
    fn sinal_de_tipo_desconhecido_ou_sem_par_e_ignorado() {
        assert_eq!(
            interpretar(r#"{"ev":"estado-da-voz","par":"ana","tipo":"video","v":"1"}"#),
            None
        );
        assert_eq!(
            interpretar(r#"{"ev":"estado-da-voz","tipo":"mudo","v":"1"}"#),
            None
        );
    }

    #[test]
    fn erro_do_motor_leva_a_mensagem() {
        assert_eq!(
            interpretar(r#"{"ev":"erro","msg":"entrar na sala: tempo esgotado"}"#),
            Some(Evento::Erro("entrar na sala: tempo esgotado".into()))
        );
    }

    #[test]
    fn lista_de_aparelhos_traz_os_nomes_e_lista_omitida_vem_vazia() {
        assert_eq!(
            interpretar(
                r#"{"ev":"aparelhos","tipo":"saida","aparelhos":[{"id":"index:1","nome":"Caixa"}]}"#
            ),
            Some(Evento::Aparelhos {
                sentido: Sentido::Saida,
                nomes: vec!["Caixa".into()]
            })
        );
        assert_eq!(
            interpretar(r#"{"ev":"aparelhos","tipo":"entrada"}"#),
            Some(Evento::Aparelhos {
                sentido: Sentido::Entrada,
                nomes: Vec::new()
            })
        );
    }

    #[test]
    fn trocar_de_aparelho_leva_o_sentido_e_o_nome() {
        assert_eq!(
            como_json(&Comando::Usar {
                sentido: Sentido::Entrada,
                nome: "Fone".into()
            }),
            json!({"cmd":"usar","sentido":"entrada","id":"Fone"})
        );
    }

    #[test]
    fn eventos_de_tela_e_de_caminho_ficam_de_fora_desta_fatia() {
        assert_eq!(
            interpretar(r#"{"ev":"caminho","tipo":"voz","caminho":{"ida":42}}"#),
            None
        );
        assert_eq!(
            interpretar(r#"{"ev":"tela","par":"ana","tipo":"faixa","v":"1"}"#),
            None
        );
    }

    #[test]
    fn linha_ilegivel_ou_vazia_nao_vira_evento() {
        assert_eq!(interpretar("isto não é json"), None);
        assert_eq!(interpretar(""), None);
        assert_eq!(interpretar("   "), None);
    }

    #[test]
    fn linha_com_espaco_e_fim_de_linha_do_windows_ainda_le() {
        assert_eq!(
            interpretar("  {\"ev\":\"pronto\"}\r\n"),
            Some(Evento::Pronto)
        );
    }
}
