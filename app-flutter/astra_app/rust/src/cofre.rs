use crate::aparelho::vaga_de_teste;

#[cfg(not(windows))]
mod secret_tool;
#[cfg(windows)]
mod windows;

const SERVICO: &str = "astra";

pub struct Cofre {
    conta: String,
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
}

#[cfg(test)]
mod testes {
    use super::*;

    fn conta_do_teste(nome: &str) -> String {
        format!("teste-cofre-{}-{nome}", std::process::id())
    }

    #[tokio::test]
    #[ignore = "precisa do cofre do sistema destravado (secret-tool no Linux, Gerenciador de Credenciais no Windows)"]
    async fn valor_guardado_volta_igual_e_some_depois_de_apagado() {
        let cofre = Cofre::da_conta(&conta_do_teste("volta"));
        assert!(cofre.guardar("segredo-de-teste").await);
        assert_eq!(cofre.ler().await.as_deref(), Some("segredo-de-teste"));
        cofre.apagar().await;
        assert_eq!(cofre.ler().await, None);
    }

    #[tokio::test]
    #[ignore = "precisa do cofre do sistema destravado (secret-tool no Linux, Gerenciador de Credenciais no Windows)"]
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
