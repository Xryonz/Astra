use crate::{Canal, GrupoDeCanais, Presente};
use slint::{Model, ModelRc, VecModel};
use std::rc::Rc;

pub struct Categoria {
    pub nome: String,
    pub recolhida: bool,
    pub canais: Vec<Canal>,
}

pub struct Lista {
    pub categorias: Vec<Categoria>,
    visiveis: Vec<Rc<VecModel<Canal>>>,
    grupos: Rc<VecModel<GrupoDeCanais>>,
}

impl Lista {
    pub fn nova(categorias: Vec<Categoria>) -> Self {
        let visiveis: Vec<Rc<VecModel<Canal>>> = categorias.iter().map(|_| Rc::default()).collect();
        let grupos = categorias
            .iter()
            .zip(&visiveis)
            .map(|(categoria, canais)| GrupoDeCanais {
                categoria: categoria.nome.as_str().into(),
                recolhida: categoria.recolhida,
                canais: ModelRc::from(canais.clone()),
            })
            .collect::<Vec<_>>();
        Self {
            categorias,
            visiveis,
            grupos: Rc::new(VecModel::from(grupos)),
        }
    }

    pub fn modelo(&self) -> ModelRc<GrupoDeCanais> {
        ModelRc::from(self.grupos.clone())
    }

    pub fn canal(&self, id: &str) -> Option<&Canal> {
        self.categorias
            .iter()
            .flat_map(|categoria| &categoria.canais)
            .find(|canal| canal.id == id)
    }

    pub fn definir_presentes(&self, id: &str, presentes: Vec<Presente>) {
        let modelo = self.canal(id).and_then(|canal| {
            canal
                .presentes
                .as_any()
                .downcast_ref::<VecModel<Presente>>()
        });
        if let Some(modelo) = modelo {
            espelhar(modelo, presentes);
        }
    }

    pub fn atualizar(&self, aberto: &str) {
        for (linha, categoria) in self.categorias.iter().enumerate() {
            sincronizar(&self.visiveis[linha], canais_visiveis(categoria, aberto));
            if let Some(mut grupo) = self.grupos.row_data(linha) {
                grupo.recolhida = categoria.recolhida;
                self.grupos.set_row_data(linha, grupo);
            }
        }
    }
}

pub fn espelhar<T: Clone + PartialEq + 'static>(modelo: &VecModel<T>, desejados: Vec<T>) {
    let total = desejados.len();
    for (linha, item) in desejados.into_iter().enumerate() {
        match modelo.row_data(linha) {
            Some(atual) if atual == item => {}
            Some(_) => modelo.set_row_data(linha, item),
            None => modelo.push(item),
        }
    }
    while modelo.row_count() > total {
        modelo.remove(total);
    }
}

fn canais_visiveis(categoria: &Categoria, aberto: &str) -> Vec<Canal> {
    categoria
        .canais
        .iter()
        .filter(|canal| {
            !categoria.recolhida
                || canal.id == aberto
                || canal.nao_lidas > 0
                || canal.presentes.row_count() > 0
        })
        .cloned()
        .collect()
}

fn sincronizar(modelo: &VecModel<Canal>, desejados: Vec<Canal>) {
    let total = desejados.len();
    for (linha, canal) in desejados.into_iter().enumerate() {
        let atual = (linha..modelo.row_count())
            .find(|&i| modelo.row_data(i).is_some_and(|c| c.id == canal.id));
        match atual {
            Some(atual) => {
                for _ in linha..atual {
                    modelo.remove(linha);
                }
                if modelo.row_data(linha).as_ref() != Some(&canal) {
                    modelo.set_row_data(linha, canal);
                }
            }
            None => modelo.insert(linha, canal),
        }
    }
    while modelo.row_count() > total {
        modelo.remove(total);
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    fn canal(id: &str, nao_lidas: i32, na_sala: usize) -> Canal {
        Canal {
            id: id.into(),
            nao_lidas,
            presentes: ModelRc::new(VecModel::from(vec![Presente::default(); na_sala])),
            ..Default::default()
        }
    }

    fn visiveis(lista: &Lista) -> Vec<String> {
        lista
            .modelo()
            .iter()
            .flat_map(|grupo| grupo.canais.iter().collect::<Vec<_>>())
            .map(|canal| canal.id.to_string())
            .collect()
    }

    #[test]
    fn recolher_deixa_o_aberto_as_nao_lidas_e_a_sala_com_gente_e_abrir_devolve_a_ordem() {
        let todos = ["lido", "aberto", "sala vazia", "sala cheia", "pendente"];
        let mut lista = Lista::nova(vec![Categoria {
            nome: "Conversas".into(),
            recolhida: false,
            canais: vec![
                canal("lido", 0, 0),
                canal("aberto", 0, 0),
                canal("sala vazia", 0, 0),
                canal("sala cheia", 0, 2),
                canal("pendente", 3, 0),
            ],
        }]);
        lista.atualizar("aberto");
        assert_eq!(visiveis(&lista), todos);

        lista.categorias[0].recolhida = true;
        lista.atualizar("aberto");
        assert_eq!(visiveis(&lista), ["aberto", "sala cheia", "pendente"]);

        lista.categorias[0].recolhida = false;
        lista.atualizar("aberto");
        assert_eq!(visiveis(&lista), todos);
    }
}
