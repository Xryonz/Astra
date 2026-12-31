use super::Leitura;
use crate::{Principal, Voz};
use astra_nucleo::api::leituras;
use slint::{ComponentHandle, Model};
use std::rc::Rc;

impl Leitura {
    pub(super) fn e_direta(&self, id: &str) -> bool {
        !id.is_empty()
            && !self
                .constelacoes
                .borrow()
                .iter()
                .flat_map(|constelacao| &constelacao.grupos)
                .flat_map(|grupo| &grupo.canais)
                .any(|canal| canal.id == id)
    }

    pub(super) fn carregar_nao_lidas(self: &Rc<Self>) {
        self.buscar(
            leituras::nao_lidas_dos_canais(),
            |leitura, tela, resposta| {
                let Ok(mut contagens) = resposta else {
                    return;
                };
                contagens.remove(leitura.canal_na_tela.borrow().as_str());
                *leitura.nao_lidas.borrow_mut() = contagens;
                leitura.pintar_nao_lidas(tela);
            },
        );
    }

    pub(super) fn anotar_atividade(&self, tela: &Principal, canal: &str) {
        if *self.canal_na_tela.borrow() == canal {
            return;
        }
        *self.nao_lidas.borrow_mut().entry(canal.into()).or_default() += 1;
        self.pintar_nao_lidas(tela);
    }

    pub(super) fn ler(&self, tela: &Principal, conversa: &str) {
        if conversa.is_empty() {
            return;
        }
        if self.e_direta(conversa) {
            self.diretas.borrow_mut().marcar_lida(conversa);
            self.pintar_diretas(tela);
        } else {
            self.nao_lidas.borrow_mut().remove(conversa);
            self.pintar_nao_lidas(tela);
        }
        self.marcar_lida(conversa);
    }

    pub(super) fn marcar_lida(&self, conversa: &str) {
        let id = conversa.to_string();
        if self.e_direta(conversa) {
            self.motor.spawn(leituras::marcar_sussurro_lido(id));
        } else {
            self.motor.spawn(leituras::marcar_canal_lido(id));
        }
    }

    pub(super) fn pintar_nao_lidas(&self, tela: &Principal) {
        let contagens = self.nao_lidas.borrow();
        let palco = tela.global::<Voz>().get_palco();
        let aberto = if palco.is_empty() {
            tela.get_canal()
        } else {
            palco
        };
        {
            let mut lista = self.lista.borrow_mut();
            for canal in lista
                .categorias
                .iter_mut()
                .flat_map(|categoria| categoria.canais.iter_mut())
            {
                canal.nao_lidas = contagens
                    .get(canal.id.as_str())
                    .map_or(0, |&total| total.try_into().unwrap_or(i32::MAX));
            }
            lista.atualizar(&aberto);
        }
        let trilho = tela.get_constelacoes();
        for (indice, constelacao) in self.constelacoes.borrow().iter().enumerate() {
            let novidade = constelacao
                .grupos
                .iter()
                .flat_map(|grupo| &grupo.canais)
                .any(|canal| contagens.contains_key(&canal.id));
            if let Some(mut estrela) = trilho.row_data(indice) {
                if estrela.novidade != novidade {
                    estrela.novidade = novidade;
                    trilho.set_row_data(indice, estrela);
                }
            }
        }
    }
}
