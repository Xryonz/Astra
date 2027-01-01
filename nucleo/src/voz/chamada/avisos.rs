use std::time::Duration;

use tokio::time::Instant;

use super::{Chamada, Credenciais, Fabrica};
use crate::api::voz::FaseDaVoz;
use crate::som::Som;

const SOSSEGO_AO_ENTRAR: Duration = Duration::from_secs(1);
const INTERVALO_DO_MESMO_TOM: Duration = Duration::from_millis(300);

impl<F: Fabrica, C: Credenciais> Chamada<F, C> {
    pub(super) fn sossegar(&mut self) {
        self.sossego = Some(Instant::now() + SOSSEGO_AO_ENTRAR);
    }

    pub(super) fn avisar_dos_outros(&mut self, som: Som) {
        let agora = Instant::now();
        let ouvindo = self.estado.fase == FaseDaVoz::NaSala && !self.instavel && !self.estado.surdo;
        let lista_chegando = self.sossego.is_some_and(|ate| agora < ate);
        let repetido = self
            .ultimo_aviso
            .is_some_and(|(anterior, ate)| anterior == som && agora < ate);
        if !ouvindo || lista_chegando || repetido {
            return;
        }
        self.ultimo_aviso = Some((som, agora + INTERVALO_DO_MESMO_TOM));
        (self.tocar)(som);
    }
}
