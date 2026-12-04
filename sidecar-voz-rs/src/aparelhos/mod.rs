#[cfg_attr(not(windows), path = "lista_sem_windows.rs")]
mod lista;
mod tipos;
#[cfg_attr(not(windows), path = "vigia_sem_windows.rs")]
mod vigia;

pub use lista::{listar, padrao};
pub use tipos::{Aparelho, Sentido};
pub use vigia::vigiar;
