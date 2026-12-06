use std::collections::HashMap;
use std::sync::Once;

use keyring_core::{Entry, Result};
use windows_native_keyring_store::Store;

use super::{Cofre, SERVICO};

impl Cofre {
    pub async fn guardar(&self, valor: &str) -> bool {
        let valor = valor.to_string();
        self.na_entrada(move |entrada| entrada.set_password(&valor).is_ok())
            .await
            .unwrap_or(false)
    }

    pub async fn ler(&self) -> Option<String> {
        let guardado = self
            .na_entrada(|entrada| entrada.get_password().ok())
            .await
            .flatten()?;
        (!guardado.is_empty()).then_some(guardado)
    }

    pub async fn apagar(&self) {
        let _ = self.na_entrada(|entrada| entrada.delete_credential()).await;
    }

    async fn na_entrada<T: Send + 'static>(
        &self,
        acao: impl FnOnce(Entry) -> T + Send + 'static,
    ) -> Option<T> {
        let entrada = nova_entrada(&self.conta).ok()?;
        tokio::task::spawn_blocking(move || acao(entrada))
            .await
            .ok()
    }
}

fn nova_entrada(conta: &str) -> Result<Entry> {
    static LOJA_PADRAO: Once = Once::new();
    LOJA_PADRAO.call_once(|| {
        if let Ok(loja) = Store::new() {
            keyring_core::set_default_store(loja);
        }
    });
    Entry::new_with_modifiers(SERVICO, conta, &HashMap::from([("persistence", "Local")]))
}
