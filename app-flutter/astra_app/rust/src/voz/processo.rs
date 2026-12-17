use std::path::PathBuf;
use std::process::Stdio;

use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::process::{Child, ChildStdin, ChildStdout, Command};
use tokio::sync::{mpsc, oneshot};

use super::motor::{Filho, Lancador};

pub struct ProcessoDoMotor {
    caminho: PathBuf,
}

impl ProcessoDoMotor {
    pub fn novo(caminho: PathBuf) -> Self {
        Self { caminho }
    }
}

impl Lancador for ProcessoDoMotor {
    fn lancar(&mut self) -> Result<Filho, String> {
        let mut processo = Command::new(&self.caminho)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::inherit())
            .kill_on_drop(true)
            .spawn()
            .map_err(|erro| format!("abrir o motor de voz: {erro}"))?;
        let entrada = processo
            .stdin
            .take()
            .ok_or("o motor de voz abriu sem entrada")?;
        let saida = processo
            .stdout
            .take()
            .ok_or("o motor de voz abriu sem saída")?;
        let (escrever, linhas_a_escrever) = mpsc::unbounded_channel();
        let (ler, linhas_lidas) = mpsc::unbounded_channel();
        let (informar_o_fim, fim) = oneshot::channel();
        let (pedir_a_morte, morte_pedida) = oneshot::channel::<()>();
        tokio::spawn(escrever_linhas(entrada, linhas_a_escrever));
        tokio::spawn(ler_linhas(saida, ler));
        tokio::spawn(esperar_o_fim(processo, morte_pedida, informar_o_fim));
        Ok(Filho {
            entrada: escrever,
            saida: linhas_lidas,
            fim,
            matar: Box::new(move || {
                let _ = pedir_a_morte.send(());
            }),
        })
    }
}

async fn escrever_linhas(mut entrada: ChildStdin, mut linhas: mpsc::UnboundedReceiver<String>) {
    while let Some(linha) = linhas.recv().await {
        let texto = format!("{linha}\n");
        let gravou = entrada.write_all(texto.as_bytes()).await.is_ok();
        if !gravou || entrada.flush().await.is_err() {
            break;
        }
    }
}

async fn ler_linhas(saida: ChildStdout, destino: mpsc::UnboundedSender<String>) {
    let mut linhas = BufReader::new(saida).lines();
    while let Ok(Some(linha)) = linhas.next_line().await {
        if destino.send(linha).is_err() {
            break;
        }
    }
}

async fn esperar_o_fim(
    mut processo: Child,
    morte_pedida: oneshot::Receiver<()>,
    informar_o_fim: oneshot::Sender<i32>,
) {
    let estado = tokio::select! {
        estado = processo.wait() => estado,
        Ok(()) = morte_pedida => {
            let _ = processo.start_kill();
            processo.wait().await
        }
    };
    let codigo = estado.ok().and_then(|estado| estado.code()).unwrap_or(-1);
    let _ = informar_o_fim.send(codigo);
}

#[cfg(unix)]
#[cfg(test)]
mod testes {
    use std::time::Duration;

    use tokio::time::timeout;

    use super::*;

    fn abrir(programa: &str) -> Filho {
        ProcessoDoMotor::novo(PathBuf::from(programa))
            .lancar()
            .expect("o programa deveria abrir")
    }

    async fn dentro_do_prazo<T>(futuro: impl std::future::Future<Output = T>) -> T {
        timeout(Duration::from_secs(5), futuro)
            .await
            .expect("deveria terminar a tempo")
    }

    #[tokio::test]
    async fn linha_escrita_volta_pela_saida_do_processo() {
        let mut filho = abrir("cat");
        filho.entrada.send("{\"ev\":\"pronto\"}".into()).unwrap();
        let volta = dentro_do_prazo(filho.saida.recv()).await;
        assert_eq!(volta.as_deref(), Some("{\"ev\":\"pronto\"}"));
    }

    #[tokio::test]
    async fn fechar_a_entrada_faz_o_processo_sair_com_zero() {
        let Filho {
            entrada,
            mut saida,
            fim,
            ..
        } = abrir("cat");
        drop(entrada);
        assert_eq!(dentro_do_prazo(saida.recv()).await, None);
        assert_eq!(dentro_do_prazo(fim).await, Ok(0));
    }

    #[tokio::test]
    async fn codigo_de_saida_do_processo_chega_ao_fim() {
        let filho = abrir("false");
        assert_eq!(dentro_do_prazo(filho.fim).await, Ok(1));
    }

    #[tokio::test]
    async fn matar_derruba_o_processo_que_nao_sai() {
        let filho = abrir("cat");
        (filho.matar)();
        assert_eq!(dentro_do_prazo(filho.fim).await, Ok(-1));
    }

    #[tokio::test]
    async fn programa_que_nao_existe_vira_erro_de_abertura() {
        let erro = ProcessoDoMotor::novo(PathBuf::from("astra-voz-que-nao-existe"))
            .lancar()
            .err()
            .expect("não deveria abrir");
        assert!(erro.starts_with("abrir o motor de voz:"), "{erro}");
    }
}
