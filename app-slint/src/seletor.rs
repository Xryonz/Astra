use crate::{conversa, Dados, Escolhas, Insercao, LinhaDeEmojis, Passo, Principal};
use astra_nucleo::api::emojis_recentes::{listar_emojis_recentes, registrar_emoji_recente};
use slint::{ComponentHandle, Model, ModelRc, SharedString, VecModel};
use std::cell::RefCell;
use std::collections::HashSet;
use std::rc::Rc;
use std::sync::LazyLock;

const COLUNAS: usize = 8;

struct Categoria {
    nome: &'static str,
    itens: Vec<(&'static str, &'static str)>,
}

static CATALOGO: LazyLock<Vec<Categoria>> = LazyLock::new(|| {
    let mut categorias: Vec<Categoria> = Vec::new();
    for linha in include_str!("emojis.txt").lines() {
        let mut partes = linha.split('\t');
        match (partes.next(), partes.next(), partes.next()) {
            (Some("#"), Some(_), Some(nome)) => categorias.push(Categoria {
                nome,
                itens: Vec::new(),
            }),
            (Some(glifo), Some(palavras), None) => {
                if let Some(atual) = categorias.last_mut() {
                    atual.itens.push((glifo, palavras));
                }
            }
            _ => {}
        }
    }
    categorias
});

fn buscar(termo: &str) -> Vec<&'static str> {
    let termo = termo.trim().to_lowercase();
    if termo.is_empty() {
        return Vec::new();
    }
    let mut vistos = HashSet::new();
    let (comeca, contem): (Vec<_>, Vec<_>) = CATALOGO
        .iter()
        .flat_map(|categoria| categoria.itens.iter())
        .filter(|(glifo, palavras)| palavras.contains(&termo) && vistos.insert(*glifo))
        .partition(|(_, palavras)| palavras.split(' ').any(|parte| parte.starts_with(&termo)));
    comeca
        .into_iter()
        .chain(contem)
        .map(|(glifo, _)| glifo)
        .collect()
}

struct Fileira {
    titulo: String,
    itens: Vec<String>,
    inicio: usize,
}

#[derive(Default)]
struct Grade {
    fileiras: Vec<Fileira>,
    ancoras: Vec<usize>,
}

impl Grade {
    fn montar(termo: &str, recentes: &[String], proprios: &[String]) -> Self {
        let mut grade = Self::default();
        if !termo.trim().is_empty() {
            let procurado = termo.trim().to_lowercase();
            let meus = proprios.iter().filter(|marca| marca.contains(&procurado));
            let gerais = buscar(termo).into_iter().map(String::from);
            grade.secao("", meus.cloned().chain(gerais).collect());
            return grade;
        }
        if !proprios.is_empty() {
            grade.secao("ESTA CONSTELAÇÃO", proprios.to_vec());
        }
        if !recentes.is_empty() {
            grade.secao("RECENTES", recentes.to_vec());
        }
        for categoria in CATALOGO.iter() {
            grade.ancoras.push(grade.fileiras.len());
            let itens = categoria.itens.iter().map(|(glifo, _)| glifo.to_string());
            grade.secao(&categoria.nome.to_uppercase(), itens.collect());
        }
        grade
    }

    fn secao(&mut self, titulo: &str, itens: Vec<String>) {
        if !titulo.is_empty() {
            self.fileiras.push(Fileira {
                titulo: titulo.to_owned(),
                itens: Vec::new(),
                inicio: self.total(),
            });
        }
        for pedaco in itens.chunks(COLUNAS) {
            self.fileiras.push(Fileira {
                titulo: String::new(),
                itens: pedaco.to_vec(),
                inicio: self.total(),
            });
        }
    }

    fn total(&self) -> usize {
        self.fileiras
            .last()
            .map_or(0, |fileira| fileira.inicio + fileira.itens.len())
    }

    fn fileira_de(&self, indice: usize) -> Option<usize> {
        self.fileiras
            .iter()
            .position(|fileira| indice < fileira.inicio + fileira.itens.len())
    }

    fn glifo(&self, indice: usize) -> Option<&str> {
        let fileira = &self.fileiras[self.fileira_de(indice)?];
        fileira
            .itens
            .get(indice - fileira.inicio)
            .map(String::as_str)
    }

    fn vizinho(&self, atual: Option<usize>, passo: Passo) -> Option<usize> {
        let total = self.total();
        let Some(atual) = atual else {
            return (total > 0 && matches!(passo, Passo::Baixo | Passo::ProximaCategoria))
                .then_some(0);
        };
        match passo {
            Passo::Esquerda => Some(atual.saturating_sub(1)),
            Passo::Direita => Some((atual + 1).min(total.saturating_sub(1))),
            Passo::Cima | Passo::Baixo => {
                let cheias: Vec<&Fileira> = self
                    .fileiras
                    .iter()
                    .filter(|fileira| !fileira.itens.is_empty())
                    .collect();
                let linha = cheias
                    .iter()
                    .position(|fileira| atual < fileira.inicio + fileira.itens.len())?;
                let coluna = atual - cheias[linha].inicio;
                let destino = if passo == Passo::Baixo {
                    cheias[(linha + 1).min(cheias.len() - 1)]
                } else {
                    cheias[linha.checked_sub(1)?]
                };
                Some(destino.inicio + coluna.min(destino.itens.len() - 1))
            }
            Passo::CategoriaAnterior | Passo::ProximaCategoria => {
                let aqui = self.fileira_de(atual)?;
                let ancora = if passo == Passo::ProximaCategoria {
                    self.ancoras.iter().find(|ancora| **ancora > aqui)
                } else {
                    self.ancoras.iter().rev().find(|ancora| **ancora + 1 < aqui)
                };
                Some(ancora.map_or(atual, |ancora| self.fileiras[*ancora].inicio))
            }
        }
    }
}

fn inserir(texto: &str, posicao: usize, trecho: &str) -> Option<(String, usize)> {
    let mut posicao = posicao.min(texto.len());
    while !texto.is_char_boundary(posicao) {
        posicao -= 1;
    }
    let novo = format!("{}{trecho}{}", &texto[..posicao], &texto[posicao..]);
    (conversa::limitar(&novo) == novo).then_some((novo, posicao + trecho.len()))
}

fn mostrar(tela: &Principal, grade: &Grade) {
    let linhas: Vec<LinhaDeEmojis> = grade
        .fileiras
        .iter()
        .map(|fileira| LinhaDeEmojis {
            titulo: fileira.titulo.as_str().into(),
            itens: ModelRc::new(VecModel::from(
                fileira
                    .itens
                    .iter()
                    .map(SharedString::from)
                    .collect::<Vec<_>>(),
            )),
            inicio: fileira.inicio as i32,
        })
        .collect();
    tela.global::<Escolhas>()
        .set_linhas(ModelRc::new(VecModel::from(linhas)));
}

fn marcar(tela: &Principal, grade: &Grade, indice: Option<usize>, no_topo: bool) {
    let escolhas = tela.global::<Escolhas>();
    escolhas.set_escolhido(indice.map_or(-1, |indice| indice as i32));
    escolhas.set_glifo_escolhido(
        indice
            .and_then(|indice| grade.glifo(indice))
            .unwrap_or_default()
            .into(),
    );
    let fileira = indice.and_then(|indice| grade.fileira_de(indice));
    let fileira = match fileira {
        Some(fileira) if no_topo => fileira.saturating_sub(1),
        Some(fileira) => fileira,
        None => 0,
    };
    rolar(tela, fileira, no_topo || indice.is_none());
}

fn rolar(tela: &Principal, fileira: usize, no_topo: bool) {
    let escolhas = tela.global::<Escolhas>();
    escolhas.set_fileira(fileira as i32);
    escolhas.set_no_topo(no_topo);
    escolhas.set_pedir_rolagem(escolhas.get_pedir_rolagem().wrapping_add(1));
}

fn refazer(tela: &Principal, grade: &mut Grade, termo: &str) {
    let proprios: Vec<String> = if tela.global::<Dados>().get_nas_diretas() {
        Vec::new()
    } else {
        let marcas = tela.global::<Escolhas>().get_proprios();
        marcas.iter().map(String::from).collect()
    };
    *grade = Grade::montar(termo, &listar_emojis_recentes(), &proprios);
    mostrar(tela, grade);
    let primeiro = (!termo.trim().is_empty() && grade.total() > 0).then_some(0);
    marcar(tela, grade, primeiro, false);
}

pub fn ligar(tela: &Principal) {
    let grade = Rc::new(RefCell::new(Grade::default()));
    let escolhas = tela.global::<Escolhas>();

    let fraca = tela.as_weak();
    let da_grade = grade.clone();
    escolhas.on_abrir(move || {
        if let Some(tela) = fraca.upgrade() {
            tela.global::<Escolhas>().set_termo(Default::default());
            refazer(&tela, &mut da_grade.borrow_mut(), "");
        }
    });

    let fraca = tela.as_weak();
    let da_grade = grade.clone();
    escolhas.on_buscar(move |termo| {
        if let Some(tela) = fraca.upgrade() {
            refazer(&tela, &mut da_grade.borrow_mut(), &termo);
        }
    });

    let fraca = tela.as_weak();
    let da_grade = grade.clone();
    escolhas.on_mover(move |passo| {
        if let Some(tela) = fraca.upgrade() {
            let grade = da_grade.borrow();
            let atual = usize::try_from(tela.global::<Escolhas>().get_escolhido()).ok();
            let salto = matches!(passo, Passo::CategoriaAnterior | Passo::ProximaCategoria);
            marcar(&tela, &grade, grade.vizinho(atual, passo), salto);
        }
    });

    let fraca = tela.as_weak();
    let da_grade = grade.clone();
    escolhas.on_atalho(move |categoria| {
        let ancora = usize::try_from(categoria)
            .ok()
            .and_then(|categoria| da_grade.borrow().ancoras.get(categoria).copied());
        if let (Some(tela), Some(ancora)) = (fraca.upgrade(), ancora) {
            rolar(&tela, ancora, true);
        }
    });

    let fraca = tela.as_weak();
    escolhas.on_usar(move |trecho| {
        if let Some(tela) = fraca.upgrade() {
            if !trecho.starts_with(':') {
                let _ = registrar_emoji_recente(trecho.to_string());
            }
            let escolhas = tela.global::<Escolhas>();
            escolhas.set_trecho(trecho);
            escolhas.set_pedir_insercao(escolhas.get_pedir_insercao().wrapping_add(1));
        }
    });

    escolhas.on_inserir(|texto, posicao, trecho| {
        let posicao = usize::try_from(posicao).unwrap_or(0);
        match inserir(&texto, posicao, &trecho) {
            Some((novo, cursor)) => Insercao {
                texto: novo.into(),
                cursor: cursor as i32,
                coube: true,
            },
            None => Insercao::default(),
        }
    });
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn catalogo_completo_e_grade_de_oito_colunas() {
        assert_eq!(CATALOGO.len(), 8);
        assert!(CATALOGO.iter().all(|categoria| !categoria.itens.is_empty()));
        let grade = Grade::montar("", &["🎉".to_owned()], &[]);
        assert_eq!(grade.fileiras[0].titulo, "RECENTES");
        assert_eq!(grade.fileiras[1].itens, ["🎉"]);
        assert_eq!(grade.fileiras[grade.ancoras[0]].titulo, "ROSTOS");
        assert!(grade.total() > 1200);
        assert!(grade
            .fileiras
            .iter()
            .all(|fileira| fileira.itens.len() <= COLUNAS));
    }

    #[test]
    fn os_da_constelacao_vem_primeiro_na_grade_e_na_busca() {
        let meus = [":festa:".to_owned(), ":gato:".to_owned()];
        let grade = Grade::montar("", &["🎉".to_owned()], &meus);
        assert_eq!(grade.fileiras[0].titulo, "ESTA CONSTELAÇÃO");
        assert_eq!(grade.fileiras[1].itens, meus);
        assert_eq!(grade.fileiras[2].titulo, "RECENTES");
        assert_eq!(grade.fileiras[grade.ancoras[0]].titulo, "ROSTOS");
        let achados = Grade::montar(" Festa ", &[], &meus);
        assert_eq!(achados.glifo(0), Some(":festa:"));
        assert!(achados.total() > 1 && achados.glifo(1) != Some(":gato:"));
    }

    #[test]
    fn busca_por_apelido_acha_sem_repetir_e_comeco_de_palavra_vem_antes() {
        assert!(buscar(" Coração ").contains(&"❤️"));
        let festa = buscar("festa");
        let unicos: HashSet<_> = festa.iter().collect();
        assert!(festa.contains(&"🎈"));
        assert_eq!(unicos.len(), festa.len());
        let comeca = |glifo: &str| {
            let mut itens = CATALOGO.iter().flat_map(|categoria| categoria.itens.iter());
            let (_, palavras) = itens.find(|(outro, _)| *outro == glifo).unwrap();
            palavras.split(' ').any(|parte| parte.starts_with("at"))
        };
        let achados: Vec<bool> = buscar("at").into_iter().map(comeca).collect();
        assert!(achados[0] && !achados[achados.len() - 1]);
        assert!(achados.windows(2).filter(|par| par[0] != par[1]).count() == 1);
        assert!(buscar("xyzzy").is_empty());
    }

    #[test]
    fn setas_andam_pela_grade_pulando_os_titulos() {
        let mut grade = Grade::default();
        grade.secao("A", (0..10).map(|n| n.to_string()).collect());
        grade.secao("B", vec!["x".to_owned()]);
        assert_eq!(grade.vizinho(None, Passo::Baixo), Some(0));
        assert_eq!(grade.vizinho(None, Passo::Direita), None);
        assert_eq!(grade.vizinho(Some(5), Passo::Baixo), Some(9));
        assert_eq!(grade.vizinho(Some(9), Passo::Baixo), Some(10));
        assert_eq!(grade.vizinho(Some(10), Passo::Baixo), Some(10));
        assert_eq!(grade.vizinho(Some(10), Passo::Cima), Some(8));
        assert_eq!(grade.vizinho(Some(3), Passo::Cima), None);
        assert_eq!(grade.vizinho(Some(10), Passo::Direita), Some(10));
        assert_eq!(grade.glifo(10), Some("x"));
    }

    #[test]
    fn emoji_entra_no_cursor_sem_passar_do_limite() {
        assert_eq!(inserir("ação", 3, "🎉"), Some(("aç🎉ão".to_owned(), 7)));
        assert_eq!(inserir("ação", 2, "!"), Some(("a!ção".to_owned(), 2)));
        assert_eq!(inserir("oi", 99, "🎉"), Some(("oi🎉".to_owned(), 6)));
        assert_eq!(inserir(&"a".repeat(4000), 0, "🎉"), None);
    }
}
