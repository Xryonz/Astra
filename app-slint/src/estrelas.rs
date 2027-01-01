use crate::canais::espelhar;
use crate::conversa::inicial;
use crate::{Dados, LinhaDeEstrela, Principal};
use astra_nucleo::api::membros::{
    aplicar_perfil_nos_membros, aplicar_presenca, GrupoDeMembros, Membro,
};
use astra_nucleo::api::perfil_ao_vivo::PerfilAoVivo;
use slint::{ComponentHandle, ModelRc, VecModel};
use std::cell::RefCell;
use std::rc::Rc;

#[derive(Default)]
pub struct Estrelas {
    grupos: Vec<GrupoDeMembros>,
    eu: Option<String>,
    linhas: Rc<VecModel<LinhaDeEstrela>>,
}

pub fn ligar(tela: &Principal) -> Rc<RefCell<Estrelas>> {
    let estrelas = Rc::new(RefCell::new(Estrelas::default()));
    tela.set_estrelas(estrelas.borrow().modelo());
    let da_posicao = estrelas.clone();
    tela.global::<Dados>()
        .on_posicao_da_estrela(move |pessoa| da_posicao.borrow().posicao(&pessoa));
    estrelas
}

impl Estrelas {
    pub fn modelo(&self) -> ModelRc<LinhaDeEstrela> {
        self.linhas.clone().into()
    }

    pub fn receber(&mut self, grupos: Vec<GrupoDeMembros>, eu: Option<String>) {
        self.grupos = grupos;
        self.eu = eu;
        self.pintar();
    }

    pub fn esquecer(&mut self) {
        self.receber(Vec::new(), None);
    }

    pub fn mudar_presenca(&mut self, pessoa: String, online: bool) {
        self.grupos = aplicar_presenca(std::mem::take(&mut self.grupos), pessoa, online);
        self.pintar();
    }

    pub fn mudar_perfil(&mut self, perfil: PerfilAoVivo) {
        self.grupos = aplicar_perfil_nos_membros(std::mem::take(&mut self.grupos), perfil);
        self.pintar();
    }

    pub fn fichas(&self) -> impl Iterator<Item = (String, String, String)> + '_ {
        self.pessoas().map(|pessoa| {
            (
                pessoa.id.clone(),
                pessoa.nome.clone(),
                pessoa.avatar.clone().unwrap_or_default(),
            )
        })
    }

    pub fn esta_online(&self, id: &str) -> bool {
        self.pessoas()
            .any(|pessoa| pessoa.id == id && pessoa.online)
    }

    pub fn cargos_de(&self, id: &str) -> Vec<String> {
        self.pessoas()
            .find(|pessoa| pessoa.id == id)
            .map(|pessoa| pessoa.cargos.clone())
            .unwrap_or_default()
    }

    pub fn mostrar_contagem(&self, tela: &Principal) {
        let total = self.pessoas().count();
        let acesas = self.pessoas().filter(|pessoa| pessoa.online).count();
        tela.set_total_de_estrelas(total as i32);
        tela.set_online(acesas as i32);
    }

    fn posicao(&self, pessoa: &str) -> i32 {
        slint::Model::iter(&*self.linhas)
            .position(|linha| !pessoa.is_empty() && linha.pessoa == pessoa)
            .and_then(|indice| i32::try_from(indice).ok())
            .unwrap_or(-1)
    }

    fn pessoas(&self) -> impl Iterator<Item = &Membro> {
        self.grupos.iter().flat_map(|grupo| &grupo.membros)
    }

    fn pintar(&self) {
        let eu = self.eu.as_deref();
        let linhas = self
            .grupos
            .iter()
            .flat_map(|grupo| linhas_do_grupo(grupo, eu))
            .collect();
        espelhar(&self.linhas, linhas);
    }
}

fn linhas_do_grupo(grupo: &GrupoDeMembros, eu: Option<&str>) -> Vec<LinhaDeEstrela> {
    let titulo = LinhaDeEstrela {
        titulo: format!("{} · {}", grupo.titulo, grupo.membros.len()).into(),
        ..Default::default()
    };
    let ultima = grupo.membros.len().saturating_sub(1);
    let pessoas = grupo
        .membros
        .iter()
        .enumerate()
        .map(|(posicao, pessoa)| LinhaDeEstrela {
            pessoa: pessoa.id.as_str().into(),
            nome: pessoa.nome.as_str().into(),
            inicial: inicial(&pessoa.nome).into(),
            foto: pessoa.avatar.as_deref().unwrap_or_default().into(),
            online: pessoa.online,
            eu: eu == Some(pessoa.id.as_str()),
            primeira: posicao == 0,
            ultima: posicao == ultima,
            ..Default::default()
        });
    std::iter::once(titulo).chain(pessoas).collect()
}

#[cfg(test)]
mod testes {
    use super::*;
    use slint::Model;

    fn pessoa(nome: &str, online: bool) -> Membro {
        Membro {
            id: nome.into(),
            nome: nome.into(),
            online,
            cargos: Vec::new(),
            avatar: None,
        }
    }

    fn resumo(estrelas: &Estrelas) -> Vec<String> {
        estrelas
            .linhas
            .iter()
            .map(|linha| {
                if linha.pessoa.is_empty() {
                    linha.titulo.to_string()
                } else {
                    format!(
                        "{}{}{}{}",
                        linha.nome,
                        if linha.online { "+" } else { "-" },
                        if linha.primeira { "^" } else { "" },
                        if linha.ultima { "$" } else { "" },
                    )
                }
            })
            .collect()
    }

    #[test]
    fn a_presenca_reordena_dentro_do_grupo_e_a_pessoa_segue_encontrada() {
        let mut estrelas = Estrelas::default();
        estrelas.receber(
            vec![
                GrupoDeMembros {
                    titulo: "Moderação".into(),
                    membros: vec![pessoa("ana", true)],
                },
                GrupoDeMembros {
                    titulo: "Estrelas".into(),
                    membros: vec![pessoa("beto", true), pessoa("caio", false)],
                },
            ],
            None,
        );
        assert_eq!(
            resumo(&estrelas),
            [
                "Moderação · 1",
                "ana+^$",
                "Estrelas · 2",
                "beto+^",
                "caio-$"
            ]
        );
        assert_eq!(estrelas.posicao("caio"), 4);

        estrelas.mudar_presenca("beto".into(), false);
        estrelas.mudar_presenca("caio".into(), true);

        assert_eq!(
            resumo(&estrelas),
            [
                "Moderação · 1",
                "ana+^$",
                "Estrelas · 2",
                "caio+^",
                "beto-$"
            ]
        );
        assert_eq!(estrelas.posicao("caio"), 3);
        assert_eq!(estrelas.posicao("ninguém"), -1);
        assert_eq!(estrelas.posicao(""), -1);

        estrelas.esquecer();
        assert!(resumo(&estrelas).is_empty());
    }
}
