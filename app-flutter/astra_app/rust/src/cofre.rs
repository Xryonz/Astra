use std::process::Stdio;
use std::time::Duration;

use tokio::io::AsyncWriteExt;
use tokio::process::Command;
use tokio::time::timeout;

use crate::aparelho::vaga_de_teste;

const SERVICO: &str = "astra";
const LIMITE_DE_ESPERA: Duration = Duration::from_secs(10);

pub struct Cofre {
    conta: String,
}

struct Saida {
    deu_certo: bool,
    texto: String,
}

impl Cofre {
    pub fn da_sessao() -> Self {
        let conta = match vaga_de_teste() {
            Some(vaga) => format!("teste{vaga}"),
            None => "flutter".to_string(),
        };
        Self::da_conta(&conta)
    }

    pub fn da_conta(conta: &str) -> Self {
        Self {
            conta: conta.to_string(),
        }
    }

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

#[cfg(test)]
mod testes {
    use super::*;

    fn conta_do_teste(nome: &str) -> String {
        format!("teste-cofre-{}-{nome}", std::process::id())
    }

    #[tokio::test]
    #[ignore = "precisa de secret-tool e de um chaveiro destravado"]
    async fn valor_guardado_volta_igual_e_some_depois_de_apagado() {
        let cofre = Cofre::da_conta(&conta_do_teste("volta"));
        assert!(cofre.guardar("segredo-de-teste").await);
        assert_eq!(cofre.ler().await.as_deref(), Some("segredo-de-teste"));
        cofre.apagar().await;
        assert_eq!(cofre.ler().await, None);
    }

    #[tokio::test]
    #[ignore = "precisa de secret-tool e de um chaveiro destravado"]
    async fn guardar_de_novo_substitui_o_valor_anterior() {
        let cofre = Cofre::da_conta(&conta_do_teste("substitui"));
        cofre.guardar("primeiro").await;
        cofre.guardar("segundo").await;
        assert_eq!(cofre.ler().await.as_deref(), Some("segundo"));
        cofre.apagar().await;
    }

    #[tokio::test]
    async fn ler_conta_inexistente_devolve_nada() {
        let cofre = Cofre::da_conta("conta-que-nunca-foi-criada");
        assert_eq!(cofre.ler().await, None);
    }
}
