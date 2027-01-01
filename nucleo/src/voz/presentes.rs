use std::collections::BTreeSet;

use super::protocolo::Sinal;
use crate::api::voz::ParticipanteDaVoz;

#[derive(Default)]
pub(super) struct Presentes {
    na_sala: BTreeSet<String>,
    falando: BTreeSet<String>,
    mudos: BTreeSet<String>,
    surdos: BTreeSet<String>,
}

impl Presentes {
    pub(super) fn lista(&self) -> Vec<ParticipanteDaVoz> {
        self.na_sala
            .iter()
            .map(|id| ParticipanteDaVoz {
                id: id.clone(),
                falando: self.falando.contains(id),
                mudo: self.mudos.contains(id),
                surdo: self.surdos.contains(id),
                silenciado: false,
            })
            .collect()
    }

    pub(super) fn chegou(&mut self, par: String) {
        self.na_sala.insert(par);
    }

    pub(super) fn esquecer(&mut self, par: &str) {
        for conjunto in [
            &mut self.na_sala,
            &mut self.falando,
            &mut self.mudos,
            &mut self.surdos,
        ] {
            conjunto.remove(par);
        }
    }

    pub(super) fn marcar_fala(&mut self, par: String, falando: bool) {
        marcar(&mut self.falando, par, falando);
    }

    pub(super) fn marcar_sinal(&mut self, par: String, sinal: Sinal, ligado: bool) {
        let conjunto = match sinal {
            Sinal::Mudo => &mut self.mudos,
            Sinal::Surdo => &mut self.surdos,
        };
        marcar(conjunto, par, ligado);
    }

    pub(super) fn calar_todos(&mut self) {
        self.falando.clear();
    }
}

fn marcar(conjunto: &mut BTreeSet<String>, par: String, ligado: bool) {
    if ligado {
        conjunto.insert(par);
    } else {
        conjunto.remove(&par);
    }
}
