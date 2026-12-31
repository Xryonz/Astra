use std::process::Stdio;
use std::time::Duration;

use tokio::io::AsyncWriteExt;
use tokio::process::Command;
use tokio::time::timeout;

use super::{Cofre, SERVICO};

const LIMITE_DE_ESPERA: Duration = Duration::from_secs(10);

struct Saida {
    deu_certo: bool,
    texto: String,
}

impl Cofre {
    pub async fn guardar(&self, valor: &str) -> bool {
        let argumentos = [
            "store",
            "--label=Astra",
            "service",
            SERVICO,
            "account",
            &self.conta,
        ];
        self.executar(&argumentos, Some(valor))
            .await
            .is_some_and(|saida| saida.deu_certo)
    }

    pub async fn ler(&self) -> Option<String> {
        let argumentos = ["lookup", "service", SERVICO, "account", &self.conta];
        let saida = self.executar(&argumentos, None).await?;
        let valor = saida.texto.trim();
        (saida.deu_certo && !valor.is_empty()).then(|| valor.to_string())
    }

    pub async fn apagar(&self) {
        let argumentos = ["clear", "service", SERVICO, "account", &self.conta];
        self.executar(&argumentos, None).await;
    }

    async fn executar(&self, argumentos: &[&str], entrada: Option<&str>) -> Option<Saida> {
        let mut processo = Command::new("secret-tool")
            .args(argumentos)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .kill_on_drop(true)
            .spawn()
            .ok()?;
        let mut entrada_padrao = processo.stdin.take()?;
        if let Some(valor) = entrada {
            entrada_padrao.write_all(valor.as_bytes()).await.ok()?;
        }
        drop(entrada_padrao);
        let resultado = timeout(LIMITE_DE_ESPERA, processo.wait_with_output())
            .await
            .ok()?
            .ok()?;
        Some(Saida {
            deu_certo: resultado.status.success(),
            texto: String::from_utf8_lossy(&resultado.stdout).into_owned(),
        })
    }
}
