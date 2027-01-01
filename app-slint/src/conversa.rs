use crate::anexos::{Anexo, Anexos};
use crate::{LinhaDeMensagem, Opcao};
use slint::{Model, ModelRc, SharedString, VecModel};
use std::collections::HashSet;
use std::rc::Rc;

const JANELA_DO_GRUPO_MIN: u32 = 5;
const LIMITE_DE_CARACTERES: usize = 4000;
const EMOJIS_EM_TAMANHO_GRANDE: usize = 12;

#[derive(Clone)]
pub struct Mensagem {
    pub id: String,
    pub autor: String,
    pub autor_id: String,
    pub foto: String,
    pub minha: bool,
    pub dia: String,
    pub minuto: u32,
    pub texto: String,
    pub editada: bool,
    pub mencao: bool,
    pub nova: bool,
    pub fixada: bool,
    pub resposta: Option<String>,
    pub citacao: Option<(String, String)>,
    pub anexos: Anexos,
}

pub struct Conversa {
    pub ao_servidor: bool,
    pub direta: bool,
    pub modera: bool,
    historico: Vec<Mensagem>,
    nao_vistas: HashSet<String>,
    proprios: HashSet<String>,
    linhas: Rc<VecModel<LinhaDeMensagem>>,
}

impl Conversa {
    pub fn nova(historico: Vec<Mensagem>) -> Self {
        let conversa = Self {
            ao_servidor: false,
            direta: false,
            modera: false,
            historico,
            nao_vistas: HashSet::new(),
            proprios: HashSet::new(),
            linhas: Rc::new(VecModel::default()),
        };
        conversa.sincronizar();
        conversa
    }

    pub fn modelo(&self) -> ModelRc<LinhaDeMensagem> {
        ModelRc::from(self.linhas.clone())
    }

    pub fn primeira(&self) -> Option<&Mensagem> {
        self.historico.first()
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

    pub fn anexo(&self, chave: &str) -> Option<&Anexo> {
        self.historico
            .iter()
            .flat_map(|mensagem| &mensagem.anexos.itens)
            .find(|anexo| anexo.chave == chave)
    }

    pub fn substituir(&mut self, historico: Vec<Mensagem>) {
        self.linhas.set_vec(Vec::new());
        self.nao_vistas.clear();
        self.historico = historico;
        self.sincronizar();
    }

    pub fn definir_proprios(&mut self, proprios: HashSet<String>) {
        if self.proprios != proprios {
            self.proprios = proprios;
            self.sincronizar();
        }
    }

    pub fn mudar_perfil(&mut self, pessoa: &str, nome: &str, foto: &str) {
        for mensagem in &mut self.historico {
            if mensagem.autor_id == pessoa {
                mensagem.autor = nome.into();
                mensagem.foto = foto.into();
            }
        }
        self.sincronizar();
    }

    pub fn marcar_nao_vista(&mut self, id: &str) {
        self.nao_vistas.insert(id.into());
    }

    pub fn ver_tudo(&mut self) {
        self.nao_vistas.clear();
    }

    pub fn nao_vistas(&self) -> usize {
        self.historico
            .iter()
            .filter(|mensagem| self.nao_vistas.contains(&mensagem.id))
            .count()
    }

    pub fn reconciliar(&mut self, pagina: Vec<Mensagem>) {
        let comum = pagina
            .iter()
            .enumerate()
            .find_map(|(indice, mensagem)| Some((indice, self.posicao(&mensagem.id)?)));
        let Some((na_pagina, no_historico)) = comum else {
            let ineditas: Vec<String> = pagina
                .iter()
                .filter(|mensagem| !mensagem.minha && !self.historico.is_empty())
                .map(|mensagem| mensagem.id.clone())
                .collect();
            self.substituir(pagina);
            self.nao_vistas.extend(ineditas);
            return;
        };
        let atualizadas: Vec<Mensagem> = pagina
            .into_iter()
            .enumerate()
            .map(|(indice, mensagem)| match self.mensagem(&mensagem.id) {
                Some(atual) => Mensagem {
                    nova: atual.nova,
                    ..mensagem
                },
                None => {
                    if indice > na_pagina && !mensagem.minha {
                        self.nao_vistas.insert(mensagem.id.clone());
                    }
                    mensagem
                }
            })
            .collect();
        self.historico
            .truncate(if na_pagina == 0 { no_historico } else { 0 });
        self.historico.extend(atualizadas);
        while self.linhas.row_count() > self.historico.len() {
            self.linhas.remove(self.historico.len());
        }
        self.sincronizar();
    }

    pub fn antepor(&mut self, antigas: Vec<Mensagem>) -> usize {
        let mut novas: Vec<Mensagem> = antigas
            .into_iter()
            .filter(|mensagem| self.posicao(&mensagem.id).is_none())
            .collect();
        let quantas = novas.len();
        for indice in 0..quantas {
            self.linhas.insert(indice, LinhaDeMensagem::default());
        }
        novas.append(&mut self.historico);
        self.historico = novas;
        self.sincronizar();
        quantas
    }

    pub fn receber(&mut self, mensagem: Mensagem) {
        match self.posicao(&mensagem.id) {
            Some(indice) => {
                let nova = self.historico[indice].nova;
                self.historico[indice] = Mensagem { nova, ..mensagem };
            }
            None => self.historico.push(mensagem),
        }
        self.sincronizar();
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
        if let Some(atual) = self.mensagem(id) {
            self.definir_fixada(id, !atual.fixada);
        }
    }

    pub fn definir_fixada(&mut self, id: &str, fixada: bool) {
        if let Some(indice) = self.posicao(id) {
            self.historico[indice].fixada = fixada;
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
        let sozinho = mensagem.anexos.itens.len() == 1;
        let abrir = mensagem.anexos.itens.iter().map(|anexo| Opcao {
            acao: if anexo.imagem() {
                "abrir-imagem".into()
            } else {
                "abrir-arquivo".into()
            },
            rotulo: match (sozinho, anexo.imagem()) {
                (true, true) => "Abrir imagem".into(),
                (true, false) => "Abrir arquivo".into(),
                (false, _) => format!("Abrir {}", anexo.nome).into(),
            },
            perigo: false,
            chave: anexo.chave.as_str().into(),
        });
        let da_mensagem = [
            (true, "responder", "Responder"),
            (tem_original, "original", "Ir para a original"),
            (true, "perfil", "Ver perfil"),
            (tem_texto, "copiar-texto", "Copiar texto"),
            (true, "copiar-id", "Copiar ID"),
            (
                !self.direta && (!self.ao_servidor || mensagem.minha || self.modera),
                "fixar",
                alfinete,
            ),
            (
                !self.direta && mensagem.minha && tem_texto,
                "editar",
                "Editar",
            ),
            (mensagem.minha || self.modera, "excluir", "Excluir"),
        ]
        .into_iter()
        .filter(|(cabe, _, _)| *cabe)
        .map(|(_, acao, rotulo)| Opcao {
            acao: acao.into(),
            rotulo: rotulo.into(),
            perigo: acao == "excluir",
            chave: Default::default(),
        });
        abrir.chain(da_mensagem).collect()
    }

    fn sincronizar(&self) {
        let anteriores = std::iter::once(None).chain(self.historico.iter().map(Some));
        let mut grupo = "";
        let sem_proprios = HashSet::new();
        let proprios = if self.direta {
            &sem_proprios
        } else {
            &self.proprios
        };
        for (indice, (anterior, atual)) in anteriores.zip(&self.historico).enumerate() {
            let respondida = atual.resposta.as_deref().and_then(|id| self.mensagem(id));
            if !continua(anterior, atual) {
                grupo = &atual.id;
            }
            let seguinte = self.historico.get(indice + 1);
            let antiga = self.linhas.row_data(indice);
            let realce = realcar(&atual.texto, proprios);
            let linha = LinhaDeMensagem {
                grupo: grupo.into(),
                grande: realce.grande,
                pecas: modelo_das_pecas(antiga.as_ref(), realce.pecas),
                fecha_grupo: !seguinte.is_some_and(|seguinte| continua(Some(atual), seguinte)),
                ..linha(anterior, atual, respondida)
            };
            match antiga {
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
    let hora = format!("{:02}:{:02}", atual.minuto / 60, atual.minuto % 60);
    let editado = if atual.editada { ", editado" } else { "" };
    let (resposta_autor, resposta_texto) = match respondida {
        Some(original) if original.texto.is_empty() => (original.autor.as_str(), "anexo"),
        Some(original) => (original.autor.as_str(), original.texto.as_str()),
        None => atual
            .citacao
            .as_ref()
            .map_or(("", "Mensagem apagada"), |(autor, texto)| {
                (autor.as_str(), texto.as_str())
            }),
    };
    LinhaDeMensagem {
        id: atual.id.as_str().into(),
        dia: if mesmo_dia {
            Default::default()
        } else {
            atual.dia.as_str().into()
        },
        nova: atual.nova,
        abre_grupo: !continua(anterior, atual),
        mencao: atual.mencao,
        minha: atual.minha,
        fixada: atual.fixada,
        resposta: atual.resposta.is_some(),
        resposta_autor: resposta_autor.into(),
        resposta_texto: resposta_texto.replace('\n', " ").into(),
        autor: atual.autor.as_str().into(),
        autor_id: atual.autor_id.as_str().into(),
        inicial: inicial(&atual.autor).into(),
        foto: atual.foto.as_str().into(),
        falado: format!(
            "{}, {hora}{editado}: {}{}",
            atual.autor,
            atual.texto,
            atual.anexos.falados()
        )
        .into(),
        hora: hora.into(),
        texto: atual.texto.as_str().into(),
        editada: atual.editada,
        anexos: atual.anexos.linhas.clone(),
        ..Default::default()
    }
}

fn continua(anterior: Option<&Mensagem>, atual: &Mensagem) -> bool {
    !atual.nova
        && !atual.mencao
        && atual.resposta.is_none()
        && anterior.is_some_and(|antes| {
            !antes.mencao
                && antes.dia == atual.dia
                && antes.autor_id == atual.autor_id
                && atual.minuto.saturating_sub(antes.minuto) < JANELA_DO_GRUPO_MIN
        })
}

#[derive(Default)]
struct Realce {
    grande: bool,
    pecas: Vec<SharedString>,
}

fn realcar(texto: &str, proprios: &HashSet<String>) -> Realce {
    let mut pecas = Vec::new();
    let mut trecho = String::new();
    let (mut quantos, mut tem_proprio) = (0, false);
    let mut resto = texto;
    while let Some(letra) = resto.chars().next() {
        let mut tamanho = letra.len_utf8();
        if let Some(marca) = marca_no_comeco(resto, proprios) {
            fechar_trecho(&mut pecas, &mut trecho);
            tamanho = marca.len();
            pecas.push(marca.into());
            quantos += 1;
            tem_proprio = true;
        } else if letra.is_whitespace() {
            fechar_trecho(&mut pecas, &mut trecho);
        } else {
            match letra {
                '\u{200D}' | '\u{FE0F}' | '\u{FE0E}' | '\u{20E3}' => {}
                '\u{2300}'..='\u{23FF}'
                | '\u{25A0}'..='\u{27BF}'
                | '\u{2B00}'..='\u{2BFF}'
                | '\u{1F000}'..='\u{1FAFF}' => quantos += 1,
                _ => return Realce::default(),
            }
            trecho.push(letra);
        }
        resto = &resto[tamanho..];
    }
    fechar_trecho(&mut pecas, &mut trecho);
    if !(1..=EMOJIS_EM_TAMANHO_GRANDE).contains(&quantos) {
        return Realce::default();
    }
    if !tem_proprio {
        pecas.clear();
    }
    Realce {
        grande: true,
        pecas,
    }
}

fn marca_no_comeco(texto: &str, proprios: &HashSet<String>) -> Option<String> {
    let fim = texto.strip_prefix(':')?.find(':')? + 2;
    let marca = texto[..fim].to_lowercase();
    (proprios.contains(&marca) && marca.len() == fim).then_some(marca)
}

fn fechar_trecho(pecas: &mut Vec<SharedString>, trecho: &mut String) {
    if !trecho.is_empty() {
        pecas.push(std::mem::take(trecho).into());
    }
}

fn modelo_das_pecas(
    antiga: Option<&LinhaDeMensagem>,
    pecas: Vec<SharedString>,
) -> ModelRc<SharedString> {
    if pecas.is_empty() {
        return ModelRc::default();
    }
    match antiga {
        Some(antiga) if antiga.pecas.iter().eq(pecas.iter().cloned()) => antiga.pecas.clone(),
        _ => ModelRc::new(VecModel::from(pecas)),
    }
}

pub fn inicial(nome: &str) -> String {
    nome.chars()
        .next()
        .map(|letra| letra.to_uppercase().to_string())
        .unwrap_or_default()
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
            autor_id: autor.into(),
            foto: String::new(),
            minha: false,
            dia: dia.into(),
            minuto,
            texto: "oi".into(),
            editada: false,
            mencao: false,
            nova: false,
            fixada: false,
            resposta: None,
            citacao: None,
            anexos: Anexos::default(),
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
    fn o_perfil_novo_troca_nome_e_foto_da_pessoa_e_o_nome_na_resposta_a_ela() {
        let mut resposta = escrita("2", "bia", "Hoje", 1);
        resposta.resposta = Some("1".into());
        let mut conversa = Conversa::nova(vec![escrita("1", "ana", "Hoje", 0), resposta]);

        conversa.mudar_perfil("ana", "Ana Souza", "nova");

        let linhas: Vec<_> = conversa.linhas.iter().collect();
        assert_eq!(linhas[0].autor, "Ana Souza");
        assert_eq!(linhas[0].foto, "nova");
        assert_eq!(linhas[1].autor, "bia");
        assert_eq!(linhas[1].foto, "");
        assert_eq!(linhas[1].resposta_autor, "Ana Souza");
    }

    #[test]
    fn a_pagina_antiga_entra_antes_sem_repetir_e_o_dia_passa_para_a_primeira() {
        let mut conversa = Conversa::nova(vec![escrita("c", "ana", "Hoje", 10)]);
        let quantas = conversa.antepor(vec![
            escrita("a", "ana", "Hoje", 8),
            escrita("b", "ana", "Hoje", 9),
            escrita("c", "ana", "Hoje", 10),
        ]);
        assert_eq!(quantas, 2);
        assert_eq!(abrem_grupo(&conversa), [true, false, false]);
        let dias: Vec<String> = conversa.linhas.iter().map(|l| l.dia.to_string()).collect();
        assert_eq!(dias, ["Hoje", "", ""]);
    }

    #[test]
    fn a_recarga_mantem_o_mais_antigo_tira_o_apagado_e_conta_so_o_que_chegou() {
        let pagina = |ids: &[&str]| -> Vec<Mensagem> {
            ids.iter().map(|id| escrita(id, "ana", "Hoje", 1)).collect()
        };
        let ids = |conversa: &Conversa| -> Vec<String> {
            conversa
                .linhas
                .iter()
                .map(|linha| linha.id.to_string())
                .collect()
        };
        let mut conversa = Conversa::nova(pagina(&["a", "b", "c", "d"]));

        conversa.reconciliar(pagina(&["b", "d", "e", "f"]));
        assert_eq!(ids(&conversa), ["a", "b", "d", "e", "f"]);
        assert_eq!(conversa.nao_vistas(), 2);

        conversa.apagar("e");
        assert_eq!(conversa.nao_vistas(), 1);

        conversa.reconciliar(pagina(&["z", "a", "b", "d"]));
        assert_eq!(ids(&conversa), ["z", "a", "b", "d"]);
        assert_eq!(conversa.nao_vistas(), 0);

        let mut minha = pagina(&["m", "n"]);
        minha[0].minha = true;
        conversa.reconciliar(minha);
        assert_eq!(ids(&conversa), ["m", "n"]);
        assert_eq!(conversa.nao_vistas(), 1);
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
    fn mencao_fica_num_bloco_proprio_e_cada_bloco_leva_o_id_da_primeira() {
        let mencionado = Mensagem {
            mencao: true,
            ..escrita("c", "ana", "Hoje", 3)
        };
        let conversa = Conversa::nova(vec![
            escrita("a", "ana", "Hoje", 1),
            escrita("b", "ana", "Hoje", 2),
            mencionado,
            escrita("d", "ana", "Hoje", 4),
            escrita("e", "ana", "Hoje", 5),
        ]);

        let blocos: Vec<(String, bool)> = conversa
            .linhas
            .iter()
            .map(|linha| (linha.grupo.to_string(), linha.fecha_grupo))
            .collect();
        let esperado = [
            ("a", false),
            ("a", true),
            ("c", true),
            ("d", false),
            ("d", true),
        ];
        assert_eq!(
            blocos,
            esperado.map(|(grupo, fecha)| (grupo.to_string(), fecha))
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

    #[test]
    fn nomes_iguais_de_pessoas_diferentes_nao_juntam() {
        let homonima = Mensagem {
            autor_id: "outra".into(),
            ..escrita("b", "ana", "Hoje", 2)
        };
        let conversa = Conversa::nova(vec![escrita("a", "ana", "Hoje", 1), homonima]);

        assert_eq!(abrem_grupo(&conversa), [true, true]);
    }

    #[test]
    fn ao_servidor_o_menu_segue_o_cargo_nas_mensagens_dos_outros() {
        let minha = Mensagem {
            minha: true,
            ..escrita("a", "ana", "Hoje", 1)
        };
        let mut conversa = Conversa::nova(vec![minha, escrita("b", "bia", "Hoje", 2)]);
        conversa.ao_servidor = true;
        let menu = |conversa: &Conversa, id: &str| -> Vec<String> {
            conversa
                .opcoes(id)
                .iter()
                .map(|opcao| opcao.acao.to_string())
                .collect()
        };

        assert_eq!(
            menu(&conversa, "a"),
            [
                "responder",
                "perfil",
                "copiar-texto",
                "copiar-id",
                "fixar",
                "editar",
                "excluir"
            ]
        );
        assert_eq!(
            menu(&conversa, "b"),
            ["responder", "perfil", "copiar-texto", "copiar-id"]
        );

        conversa.modera = true;

        assert_eq!(
            menu(&conversa, "b"),
            [
                "responder",
                "perfil",
                "copiar-texto",
                "copiar-id",
                "fixar",
                "excluir"
            ]
        );
    }

    #[test]
    fn na_mensagem_direta_nao_ha_fixar_nem_editar_e_so_a_minha_se_exclui() {
        let minha = Mensagem {
            minha: true,
            ..escrita("a", "ana", "Hoje", 1)
        };
        let mut conversa = Conversa::nova(vec![minha, escrita("b", "bia", "Hoje", 2)]);
        conversa.ao_servidor = true;
        conversa.direta = true;
        let menu = |id: &str| -> Vec<String> {
            conversa
                .opcoes(id)
                .iter()
                .map(|opcao| opcao.acao.to_string())
                .collect()
        };

        assert_eq!(
            menu("a"),
            [
                "responder",
                "perfil",
                "copiar-texto",
                "copiar-id",
                "excluir"
            ]
        );
        assert_eq!(
            menu("b"),
            ["responder", "perfil", "copiar-texto", "copiar-id"]
        );
    }

    #[test]
    fn mensagem_que_chega_entra_no_fim_e_a_repetida_troca_no_lugar() {
        let mut conversa = Conversa::nova(vec![escrita("a", "ana", "Hoje", 1)]);

        conversa.receber(escrita("b", "bia", "Hoje", 2));
        conversa.receber(Mensagem {
            texto: "corrigido".into(),
            ..escrita("a", "ana", "Hoje", 1)
        });

        let textos: Vec<String> = conversa
            .linhas
            .iter()
            .map(|linha| linha.texto.to_string())
            .collect();
        assert_eq!(textos, ["corrigido", "oi"]);
    }

    #[test]
    fn mensagem_so_de_emojis_cresce_e_vira_pecas_quando_ha_um_da_constelacao() {
        let dizendo = |id: &str, texto: &str| Mensagem {
            texto: texto.into(),
            ..escrita(id, "ana", "Hoje", 1)
        };
        let mut conversa = Conversa::nova(vec![
            dizendo("a", ":Festa: 🎉❤️\n:festa:"),
            dizendo("b", "🎉 🎉"),
            dizendo("c", "oi :festa:"),
            dizendo("d", ":outra: 🎉"),
            dizendo("e", &"🎉".repeat(13)),
        ]);
        let pecas = |conversa: &Conversa, indice: usize| -> Vec<String> {
            let linha = conversa.linhas.row_data(indice).unwrap();
            linha.pecas.iter().map(String::from).collect()
        };
        let grandes = |conversa: &Conversa| -> Vec<bool> {
            conversa.linhas.iter().map(|linha| linha.grande).collect()
        };
        assert_eq!(grandes(&conversa), [false, true, false, false, false]);

        conversa.definir_proprios(HashSet::from([":festa:".to_owned()]));

        assert_eq!(grandes(&conversa), [true, true, false, false, false]);
        assert_eq!(pecas(&conversa, 0), [":festa:", "🎉❤️", ":festa:"]);
        assert!((1..5).all(|indice| pecas(&conversa, indice).is_empty()));
        let antes = conversa.linhas.row_data(0).unwrap();
        conversa.receber(dizendo("f", "oi"));
        assert!(conversa.linhas.row_data(0).unwrap().pecas == antes.pecas);

        conversa.direta = true;
        conversa.receber(dizendo("g", "oi"));
        assert!(pecas(&conversa, 0).is_empty());
    }
}
