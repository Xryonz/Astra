use astra_nucleo::api::anexos::{baixar_foto, baixar_imagem};
use std::collections::VecDeque;
use std::path::PathBuf;
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use tokio::runtime::Handle;

const MAXIMO_GUARDADO: usize = 64 * 1024 * 1024;

static REDE: OnceLock<Handle> = OnceLock::new();
static GUARDADOS: Mutex<Guardados> = Mutex::new(Guardados::vazio());

#[derive(Clone, Debug, PartialEq)]
pub enum Fonte {
    Disco(PathBuf),
    Rede(String),
    Memoria(Arc<[u8]>),
    Retrato(String),
    Emblema(String),
    Capa(String),
}

pub fn ligar_rede(motor: Handle) {
    let _ = REDE.set(motor);
}

pub fn esquecer() {
    *guardados() = Guardados::vazio();
}

fn guardados() -> MutexGuard<'static, Guardados> {
    GUARDADOS.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Fonte {
    pub fn ler(&self) -> Option<Arc<[u8]>> {
        match self {
            Self::Memoria(bytes) => Some(bytes.clone()),
            Self::Disco(caminho) => std::fs::read(caminho).ok().map(Into::into),
            Self::Retrato(endereco) | Self::Emblema(endereco) | Self::Capa(endereco) => REDE
                .get()?
                .block_on(baixar_foto(endereco))
                .ok()
                .map(Into::into),
            Self::Rede(endereco) => {
                if let Some(bytes) = guardados().buscar(endereco) {
                    return Some(bytes);
                }
                let bytes: Arc<[u8]> = REDE.get()?.block_on(baixar_imagem(endereco)).ok()?.into();
                guardados().guardar(endereco, bytes.clone(), MAXIMO_GUARDADO);
                Some(bytes)
            }
        }
    }
}

struct Guardados {
    itens: VecDeque<(String, Arc<[u8]>)>,
    total: usize,
}

impl Guardados {
    const fn vazio() -> Self {
        Self {
            itens: VecDeque::new(),
            total: 0,
        }
    }

    fn buscar(&self, endereco: &str) -> Option<Arc<[u8]>> {
        self.itens
            .iter()
            .find(|(de, _)| de == endereco)
            .map(|(_, bytes)| bytes.clone())
    }

    fn guardar(&mut self, endereco: &str, bytes: Arc<[u8]>, maximo: usize) {
        if bytes.len() > maximo || self.buscar(endereco).is_some() {
            return;
        }
        self.total += bytes.len();
        self.itens.push_back((endereco.into(), bytes));
        while self.total > maximo {
            let Some((_, antigo)) = self.itens.pop_front() else {
                break;
            };
            self.total -= antigo.len();
        }
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn guarda_ate_o_limite_e_larga_o_mais_antigo() {
        let mut guardados = Guardados::vazio();
        guardados.guardar("a", vec![0; 4].into(), 10);
        guardados.guardar("b", vec![0; 4].into(), 10);
        guardados.guardar("a", vec![0; 4].into(), 10);
        assert_eq!(guardados.total, 8);

        guardados.guardar("c", vec![0; 4].into(), 10);
        assert!(guardados.buscar("a").is_none());
        assert!(guardados.buscar("b").is_some() && guardados.buscar("c").is_some());

        guardados.guardar("enorme", vec![0; 11].into(), 10);
        assert!(guardados.buscar("enorme").is_none());
        assert_eq!(guardados.total, 8);
    }
}
