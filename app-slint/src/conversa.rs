use crate::{LinhaDeMensagem, Opcao};
use slint::{Model, ModelRc, VecModel};
use std::rc::Rc;

const JANELA_DO_GRUPO_MIN: u32 = 5;
const LIMITE_DE_CARACTERES: usize = 4000;

#[derive(Clone)]
pub struct Mensagem {
    pub id: String,
    pub autor: String,
    pub minha: bool,
    pub dia: String,
    pub minuto: u32,
    pub texto: String,
    pub editada: bool,
    pub mencao: bool,
    pub nova: bool,
    pub fixada: bool,
    pub resposta: Option<String>,
}

pub struct Conversa {
    historico: Vec<Mensagem>,
    linhas: Rc<VecModel<LinhaDeMensagem>>,
}

impl Conversa {
    pub fn nova(historico: Vec<Mensagem>) -> Self {
        let conversa = Self {
            historico,
            linhas: Rc::new(VecModel::default()),
        };
        conversa.sincronizar();
        conversa
    }

    pub fn modelo(&self) -> ModelRc<LinhaDeMensagem> {
        ModelRc::from(self.linhas.clone())
    }

    pub fn ultima(&self) -> Option<&Mensagem> {
        self.historico.last()
    }

    pub fn posicao(&self, id: &str) -> Option<usize> {
        self.historico.iter().position(|mensagem| mensagem.id == id)
    }

    pub fn mensagem(&self, id: &str) -> Option<&Mensagem> {
        self.historico.iter().find(|mensagem| mensagem.id == id)
    }

    pub fn enviar(&mut self, mensagem: Mensagem) {
        self.historico.push(mensagem);
        self.sincronizar();
    }

    pub fn editar(&mut self, id: &str, texto: &str) {
        let texto = texto.trim();
        let Some(indice) = self.posicao(id) else {
            return;
        };
        let mensagem = &mut self.historico[indice];
        if texto.is_empty() || mensagem.texto == texto {
            return;
        }
        mensagem.texto = texto.into();
        mensagem.editada = true;
        self.sincronizar();
    }

    pub fn alternar_fixada(&mut self, id: &str) {
        if let Some(indice) = self.posicao(id) {
            self.historico[indice].fixada = !self.historico[indice].fixada;
            self.sincronizar();
        }
    }

    pub fn apagar(&mut self, id: &str) {
        let Some(indice) = self.posicao(id) else {
            return;
        };
        let apagada = self.historico.remove(indice);
        if let Some(seguinte) = self.historico.get_mut(indice) {
            seguinte.nova |= apagada.nova;
        }
        self.linhas.remove(indice);
        self.sincronizar();
    }

    pub fn fixadas(&self) -> Vec<LinhaDeMensagem> {
        self.linhas.iter().filter(|linha| linha.fixada).collect()
    }

    pub fn opcoes(&self, id: &str) -> Vec<Opcao> {
        let Some(mensagem) = self.mensagem(id) else {
            return Vec::new();
        };
        let tem_texto = !mensagem.texto.is_empty();
        let tem_original = mensagem
            .resposta
            .as_deref()
            .is_some_and(|id| self.mensagem(id).is_some());
        let alfinete = if mensagem.fixada {
            "Desafixar mensagem"
        } else {
            "Fixar mensagem"
        };
        [
            (true, "responder", "Responder"),
            (tem_original, "original", "Ir para a original"),
            (tem_texto, "copiar-texto", "Copiar texto"),
            (true, "copiar-id", "Copiar ID"),
            (true, "fixar", alfinete),
            (mensagem.minha && tem_texto, "editar", "Editar"),
            (mensagem.minha, "excluir", "Excluir"),
        ]
        .into_iter()
        .filter(|(cabe, _, _)| *cabe)
        .map(|(_, acao, rotulo)| Opcao {
            acao: acao.into(),
            rotulo: rotulo.into(),
            perigo: acao == "excluir",
        })
        .collect()
    }

    fn sincronizar(&self) {
        let anteriores = std::iter::once(None).chain(self.historico.iter().map(Some));
        for (indice, (anterior, atual)) in anteriores.zip(&self.historico).enumerate() {
            let respondida = atual.resposta.as_deref().and_then(|id| self.mensagem(id));
            let linha = linha(anterior, atual, respondida);
            match self.linhas.row_data(indice) {
                None => self.linhas.push(linha),
                Some(antiga) if antiga != linha => self.linhas.set_row_data(indice, linha),
                Some(_) => {}
            }
        }
    }
}

fn linha(
    anterior: Option<&Mensagem>,
    atual: &Mensagem,
    respondida: Option<&Mensagem>,
) -> LinhaDeMensagem {
    let mesmo_dia = anterior.is_some_and(|antes| antes.dia == atual.dia);
    let continua = !atual.nova
        && atual.resposta.is_none()
        && anterior.is_some_and(|antes| {
            mesmo_dia
                && antes.autor == atual.autor
                && atual.minuto.saturating_sub(antes.minuto) < JANELA_DO_GRUPO_MIN
        });
    let hora = format!("{:02}:{:02}", atual.minuto / 60, atual.minuto % 60);
    let editado = if atual.editada { ", editado" } else { "" };
    let (resposta_autor, resposta_texto) = match respondida {
        Some(original) => (original.autor.as_str(), original.texto.as_str()),
        None => ("", "Mensagem apagada"),
    };
    LinhaDeMensagem {
        id: atual.id.as_str().into(),
        dia: if mesmo_dia {
            Default::default()
        } else {
            atual.dia.as_str().into()
        },
        nova: atual.nova,
        abre_grupo: !continua,
        mencao: atual.mencao,
        minha: atual.minha,
        fixada: atual.fixada,
        resposta: atual.resposta.is_some(),
        resposta_autor: resposta_autor.into(),
        resposta_texto: resposta_texto.replace('\n', " ").into(),
        autor: atual.autor.as_str().into(),
        inicial: atual.autor.chars().take(1).collect::<String>().into(),
        falado: format!("{}, {hora}{editado}: {}", atual.autor, atual.texto).into(),
        hora: hora.into(),
        texto: atual.texto.as_str().into(),
        editada: atual.editada,
    }
}

pub fn limitar(texto: &str) -> String {
    texto.chars().take(LIMITE_DE_CARACTERES).collect()
}

#[cfg(test)]
mod testes {
    use super::*;

    fn escrita(id: &str, autor: &str, dia: &str, minuto: u32) -> Mensagem {
        Mensagem {
            id: id.into(),
            autor: autor.into(),
            minha: false,
            dia: dia.into(),
            minuto,
            texto: "oi".into(),
            editada: false,
            mencao: false,
            nova: false,
            fixada: false,
            resposta: None,
        }
    }

    fn abrem_grupo(conversa: &Conversa) -> Vec<bool> {
        conversa
            .linhas
            .iter()
            .map(|linha| linha.abre_grupo)
            .collect()
    }

    #[test]
    fn junta_o_mesmo_autor_em_ate_cinco_minutos_e_abre_de_novo_em_dia_resposta_ou_nao_lida() {
        let resposta = Mensagem {
            resposta: Some("a".into()),
            ..escrita("g", "ana", "Hoje", 16)
        };
        let nao_lida = Mensagem {
            nova: true,
            ..escrita("h", "ana", "Hoje", 17)
        };
        let conversa = Conversa::nova(vec![
            escrita("a", "ana", "Ontem", 1),
            escrita("b", "ana", "Hoje", 2),
            escrita("c", "ana", "Hoje", 6),
            escrita("d", "bia", "Hoje", 7),
            escrita("e", "bia", "Hoje", 12),
            escrita("f", "ana", "Hoje", 15),
            resposta,
            nao_lida,
        ]);

        assert_eq!(
            abrem_grupo(&conversa),
            [true, true, false, true, true, true, true, true]
        );
    }

    #[test]
    fn apagar_passa_o_dia_o_grupo_e_a_marca_para_a_seguinte_e_avisa_quem_respondeu() {
        let primeira = Mensagem {
            nova: true,
            ..escrita("a", "ana", "Hoje", 1)
        };
        let resposta = Mensagem {
            resposta: Some("a".into()),
            ..escrita("c", "bia", "Hoje", 3)
        };
        let mut conversa = Conversa::nova(vec![primeira, escrita("b", "ana", "Hoje", 2), resposta]);
        assert_eq!(abrem_grupo(&conversa), [true, false, true]);

        conversa.apagar("a");

        assert_eq!(abrem_grupo(&conversa), [true, true]);
        let primeira = conversa.linhas.row_data(0).unwrap();
        assert_eq!(primeira.dia, "Hoje");
        assert!(primeira.nova);
        let citando = conversa.linhas.row_data(1).unwrap();
        assert_eq!(citando.resposta_texto, "Mensagem apagada");
    }
}
