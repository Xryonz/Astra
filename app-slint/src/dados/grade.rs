use crate::fonte::Fonte;
use crate::miniaturas::{self, Miniaturas};
use crate::tocador::{self, Tocador};
use crate::{ItemDaGrade, Miniatura, Principal, Tema};
use slint::{ComponentHandle, Image, Model, ModelRc, VecModel};
use std::rc::Rc;

pub struct Saida {
    pub caixa: (u32, u32),
    pub previa: miniaturas::Entrega,
    pub quadro: tocador::Entrega,
}

pub struct Item {
    pub titulo: String,
    pub endereco: String,
}

#[derive(Default)]
pub struct Grade {
    pedido: u32,
    enderecos: Vec<String>,
    modelo: Rc<VecModel<ItemDaGrade>>,
    miniaturas: Option<Miniaturas>,
    tocador: Option<Tocador>,
}

impl Grade {
    pub fn modelo(&self) -> ModelRc<ItemDaGrade> {
        ModelRc::from(self.modelo.clone())
    }

    pub fn pedido(&self) -> u32 {
        self.pedido
    }

    pub fn vazia(&self) -> bool {
        self.enderecos.is_empty()
    }

    pub fn preencher(&mut self, tela: &Principal, itens: Vec<Item>, saida: &Saida) {
        self.nova_pagina(itens);
        let pedidos: Vec<(String, String)> = self
            .enderecos
            .iter()
            .enumerate()
            .map(|(indice, endereco)| (self.chave(indice), endereco.clone()))
            .collect();
        let miniaturas = self
            .miniaturas
            .get_or_insert_with(|| Miniaturas::new(tela.as_weak(), saida.previa));
        for (chave, endereco) in pedidos {
            miniaturas.pedir(&chave, Fonte::Rede(endereco), saida.caixa);
        }
    }

    pub fn esvaziar(&mut self) {
        self.nova_pagina(Vec::new());
    }

    pub fn largar(&mut self) {
        self.esvaziar();
        self.miniaturas = None;
    }

    pub fn mostrar_previa(&self, chave: &str, miniatura: Miniatura) {
        let Some(indice) = self.indice_da_chave(chave) else {
            return;
        };
        if let Some(mut linha) = self.modelo.row_data(indice) {
            linha.figura = miniatura.figura;
            self.modelo.set_row_data(indice, linha);
        }
    }

    pub fn animar(&mut self, tela: &Principal, indice: i32, saida: &Saida) -> bool {
        let parado = tela.global::<Tema>().get_movimento_reduzido();
        let escolhido = usize::try_from(indice)
            .ok()
            .filter(|indice| !parado && *indice < self.enderecos.len());
        let chave = escolhido.map(|indice| self.chave(indice));
        if self.tocador.as_ref().map(|tocador| &tocador.chave) == chave.as_ref() {
            return false;
        }
        self.tocador = escolhido.zip(chave).map(|(indice, chave)| {
            Tocador::ligar(
                tela.as_weak(),
                &chave,
                Fonte::Rede(self.enderecos[indice].clone()),
                Some(saida.caixa),
                saida.quadro,
            )
        });
        true
    }

    pub fn do_quadro(&self, chave: &str) -> Option<i32> {
        self.tocador
            .as_ref()
            .filter(|tocador| tocador.chave == chave)?;
        self.indice_da_chave(chave)
            .and_then(|indice| indice.try_into().ok())
    }

    fn nova_pagina(&mut self, itens: Vec<Item>) {
        self.pedido = self.pedido.wrapping_add(1);
        self.tocador = None;
        self.modelo.set_vec(
            itens
                .iter()
                .map(|item| ItemDaGrade {
                    titulo: item.titulo.as_str().into(),
                    figura: Image::default(),
                })
                .collect::<Vec<_>>(),
        );
        self.enderecos = itens.into_iter().map(|item| item.endereco).collect();
    }

    fn chave(&self, indice: usize) -> String {
        format!("{}:{indice}", self.pedido)
    }

    fn indice_da_chave(&self, chave: &str) -> Option<usize> {
        let (pedido, indice) = chave.split_once(':')?;
        let indice = indice.parse().ok()?;
        (pedido.parse() == Ok(self.pedido) && indice < self.enderecos.len()).then_some(indice)
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    fn item(nome: &str) -> Item {
        Item {
            titulo: nome.into(),
            endereco: format!("https://exemplo.invalido/{nome}.gif"),
        }
    }

    #[test]
    fn previa_de_uma_pagina_antiga_e_ignorada() {
        let mut grade = Grade::default();
        grade.nova_pagina(vec![item("a"), item("b")]);
        let antiga = grade.chave(1);
        assert_eq!(grade.indice_da_chave(&antiga), Some(1));

        grade.nova_pagina(vec![item("c"), item("d")]);

        assert_eq!(grade.indice_da_chave(&antiga), None);
        assert_eq!(grade.indice_da_chave(&grade.chave(2)), None);
        assert_eq!(grade.indice_da_chave(&grade.chave(0)), Some(0));
        assert_eq!(grade.modelo.row_count(), 2);
    }
}
