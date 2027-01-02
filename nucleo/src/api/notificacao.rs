use std::collections::HashMap;
use std::process::Stdio;
use std::sync::LazyLock;
use std::time::{Duration, Instant};

use tokio::process::Command;
use tokio::sync::Mutex;
use tokio::time::timeout;

use super::membros::ler_presenca;
use crate::som::{tocar, Som};

const NAO_PERTURBE: &str = "DND";
const VALIDADE_DA_PRESENCA: Duration = Duration::from_secs(30);
const INTERVALO_DO_SOM: Duration = Duration::from_millis(1200);
const ESPERA_DO_ENVIO: Duration = Duration::from_secs(5);
const LIMITE_DO_TITULO: usize = 80;
const LIMITE_DO_CORPO: usize = 140;

#[derive(Clone, Debug, PartialEq)]
pub struct Notificacao {
    pub conversa: String,
    pub titulo: String,
    pub corpo: String,
}

#[derive(Default)]
struct Estado {
    numeros: HashMap<String, u32>,
    presenca: Option<(Instant, bool)>,
    ultimo_som: Option<Instant>,
}

static ESTADO: LazyLock<Mutex<Estado>> = LazyLock::new(Default::default);

impl Estado {
    async fn nao_perturbe(&mut self, eu: &str) -> bool {
        if let Some((quando, calado)) = self.presenca {
            if quando.elapsed() < VALIDADE_DA_PRESENCA {
                return calado;
            }
        }
        let calado = ler_presenca(&[eu]).await.is_ok_and(|presenca| {
            presenca
                .get(eu)
                .is_some_and(|estado| estado == NAO_PERTURBE)
        });
        self.presenca = Some((Instant::now(), calado));
        calado
    }

    async fn mostrar(&mut self, comando: &[&str], aviso: &Notificacao) {
        let anterior = self.numeros.get(&aviso.conversa).copied();
        let envio = Command::new(comando[0])
            .args(&comando[1..])
            .args(argumentos(aviso, anterior))
            .stdin(Stdio::null())
            .kill_on_drop(true)
            .output();
        let Ok(Ok(saida)) = timeout(ESPERA_DO_ENVIO, envio).await else {
            return;
        };
        if let Ok(numero) = String::from_utf8_lossy(&saida.stdout).trim().parse() {
            self.numeros.insert(aviso.conversa.clone(), numero);
        }
    }

    fn pode_tocar(&mut self, agora: Instant) -> bool {
        let cedo = self
            .ultimo_som
            .is_some_and(|antes| agora.duration_since(antes) < INTERVALO_DO_SOM);
        if !cedo {
            self.ultimo_som = Some(agora);
        }
        !cedo
    }
}

pub(crate) fn limpo(texto: &str, limite: usize) -> String {
    texto
        .chars()
        .filter(|letra| !matches!(letra, '\u{200e}' | '\u{200f}' | '\u{202a}'..='\u{202e}' | '\u{2066}'..='\u{2069}'))
        .map(|letra| if letra.is_control() { ' ' } else { letra })
        .take(limite)
        .collect::<String>()
        .trim()
        .to_owned()
}

fn sem_marcacao(texto: &str) -> String {
    texto
        .replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}

fn argumentos(aviso: &Notificacao, anterior: Option<u32>) -> Vec<String> {
    let titulo = limpo(&aviso.titulo, LIMITE_DO_TITULO);
    let corpo = limpo(&aviso.corpo, LIMITE_DO_CORPO);
    let mut lista = vec![
        "--app-name=Astra".to_owned(),
        "--icon=astra".to_owned(),
        "--print-id".to_owned(),
    ];
    lista.extend(anterior.map(|numero| format!("--replace-id={numero}")));
    lista.push("--".to_owned());
    lista.push(if titulo.is_empty() {
        "Astra".to_owned()
    } else {
        titulo
    });
    lista.push(if corpo.is_empty() {
        "enviou um anexo".to_owned()
    } else {
        sem_marcacao(&corpo)
    });
    lista
}

pub async fn notificar(eu: String, aviso: Notificacao) {
    let mut estado = ESTADO.lock().await;
    if estado.nao_perturbe(&eu).await {
        return;
    }
    estado.mostrar(&["notify-send"], &aviso).await;
    if estado.pode_tocar(Instant::now()) {
        tocar(Som::Mensagem);
    }
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    fn aviso_de(titulo: &str, corpo: &str) -> Notificacao {
        Notificacao {
            conversa: "d1".into(),
            titulo: titulo.into(),
            corpo: corpo.into(),
        }
    }

    #[test]
    fn o_texto_de_outra_pessoa_vai_depois_dos_tracos_e_sem_marcacao() {
        let lista = argumentos(
            &aviso_de("--urgency=critical", "<img src=x>\u{202e}\n\0 & fim"),
            None,
        );
        assert_eq!(
            lista,
            [
                "--app-name=Astra",
                "--icon=astra",
                "--print-id",
                "--",
                "--urgency=critical",
                "&lt;img src=x&gt;   &amp; fim",
            ]
        );
    }

    #[test]
    fn texto_longo_e_cortado_por_letra_e_vazio_vira_anexo() {
        let longo = argumentos(&aviso_de(&"é".repeat(200), &"ã".repeat(200)), None);
        assert_eq!(longo[4].chars().count(), LIMITE_DO_TITULO);
        assert_eq!(longo[5].chars().count(), LIMITE_DO_CORPO);
        let vazio = argumentos(&aviso_de(" ", "\n"), Some(7));
        assert_eq!(
            vazio[3..],
            ["--replace-id=7", "--", "Astra", "enviou um anexo"]
        );
    }

    #[test]
    fn o_som_nao_repete_dentro_do_intervalo() {
        let mut estado = Estado::default();
        let inicio = Instant::now();
        assert!(estado.pode_tocar(inicio));
        assert!(!estado.pode_tocar(inicio + Duration::from_millis(1199)));
        assert!(estado.pode_tocar(inicio + INTERVALO_DO_SOM));
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn a_mesma_conversa_substitui_a_notificacao_anterior() {
        let pasta = std::env::temp_dir().join(format!("astra-aviso-{}", uuid::Uuid::new_v4()));
        std::fs::create_dir_all(&pasta).unwrap();
        let roteiro = pasta.join("enviar.sh");
        std::fs::write(
            &roteiro,
            "printf '%s|' \"$@\" >> \"$0.log\"; echo >> \"$0.log\"; echo 41\n",
        )
        .unwrap();
        let comando = ["sh", roteiro.to_str().unwrap()];
        let mut estado = Estado::default();
        estado.mostrar(&comando, &aviso_de("Lia", "um")).await;
        estado.mostrar(&comando, &aviso_de("Lia", "dois")).await;
        let registro = std::fs::read_to_string(pasta.join("enviar.sh.log")).unwrap();
        let _ = std::fs::remove_dir_all(&pasta);
        let linhas: Vec<&str> = registro.lines().collect();
        assert!(!linhas[0].contains("--replace-id"));
        assert!(linhas[1].contains("|--replace-id=41|--|Lia|dois|"));
    }

    fn presenca_dnd(recebido: &Recebido) -> Resposta {
        match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/profile/presence?ids=u", Some("velho")) => {
                Resposta::com(200, r#"{"data":{"u":"DND"}}"#)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn nao_perturbar_vem_do_servidor_e_fica_guardado() {
        let (_serie, servidor) = preparar(presenca_dnd).await;
        let mut estado = Estado::default();
        assert!(estado.nao_perturbe("u").await);
        drop(servidor);
        assert!(estado.nao_perturbe("u").await);
    }
}
