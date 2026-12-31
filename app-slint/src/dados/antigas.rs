use super::{na_tela, Leitura};
use astra_nucleo::api::mensagens::{self, PaginaDeMensagens};
use astra_nucleo::api::sessao::ErroDeAcesso;
use astra_nucleo::api::sussurros;
use std::rc::Rc;

#[derive(Default)]
pub struct Antigas {
    cursor: Option<String>,
    buscando: bool,
    pedido: u32,
}

impl Antigas {
    pub fn recomecar(&mut self, cursor: Option<String>) {
        self.cursor = cursor;
        self.buscando = false;
        self.pedido = self.pedido.wrapping_add(1);
    }

    fn pedir(&mut self) -> Option<(u32, String)> {
        if self.buscando {
            return None;
        }
        let cursor = self.cursor.clone()?;
        self.buscando = true;
        self.pedido = self.pedido.wrapping_add(1);
        Some((self.pedido, cursor))
    }

    fn concluir(&mut self, pedido: u32) -> bool {
        if pedido != self.pedido {
            return false;
        }
        self.buscando = false;
        true
    }
}

pub(super) async fn buscar_pagina(
    conversa: String,
    direta: bool,
    antes: Option<String>,
) -> Result<PaginaDeMensagens, ErroDeAcesso> {
    if direta {
        sussurros::listar_mensagens_do_sussurro(conversa, antes).await
    } else {
        mensagens::listar_mensagens(conversa, antes).await
    }
}

impl Leitura {
    pub(super) fn pedir_antigas(self: &Rc<Self>) {
        let Some((pedido, cursor)) = self.antigas.borrow_mut().pedir() else {
            return;
        };
        let conversa = self.canal_na_tela.borrow().clone();
        let direta = self.e_direta(&conversa);
        self.buscar(
            buscar_pagina(conversa, direta, Some(cursor)),
            move |leitura, tela, resposta| {
                if !leitura.antigas.borrow_mut().concluir(pedido) {
                    return;
                }
                let Ok(pagina) = resposta else {
                    return;
                };
                let antigas = na_tela(pagina.mensagens);
                leitura.antigas.borrow_mut().cursor =
                    pagina.proxima.filter(|_| !antigas.is_empty());
                let (no_fim, no_topo) = (tela.get_no_fim(), tela.get_no_topo());
                let quantas = leitura.conversa.borrow_mut().antepor(antigas);
                tela.invoke_antepostas(i32::try_from(quantas).unwrap_or(0), no_fim, no_topo);
            },
        );
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn pede_uma_pagina_por_vez_e_descarta_a_resposta_de_antes_da_troca() {
        let mut antigas = Antigas::default();
        assert_eq!(antigas.pedir(), None);

        antigas.recomecar(Some("c1".into()));
        let primeiro = antigas.pedir();
        assert_eq!(primeiro.as_ref().map(|(_, c)| c.as_str()), Some("c1"));
        assert_eq!(antigas.pedir(), None);

        antigas.recomecar(Some("c2".into()));
        assert!(!antigas.concluir(primeiro.map_or(0, |(pedido, _)| pedido)));

        let segundo = antigas.pedir();
        assert!(antigas.concluir(segundo.map_or(0, |(pedido, _)| pedido)));
        assert!(antigas.pedir().is_some());
    }
}
