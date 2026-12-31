use crate::LinhaDeMensagem;

const JANELA_DO_GRUPO_MIN: u32 = 5;
const LIMITE_DE_CARACTERES: usize = 4000;

#[derive(Clone)]
pub struct Mensagem {
    pub autor: String,
    pub dia: String,
    pub minuto: u32,
    pub texto: String,
    pub editada: bool,
    pub mencao: bool,
    pub nova: bool,
}

pub fn linhas(mensagens: &[Mensagem]) -> Vec<LinhaDeMensagem> {
    std::iter::once(None)
        .chain(mensagens.iter().map(Some))
        .zip(mensagens)
        .map(|(anterior, atual)| linha(anterior, atual))
        .collect()
}

pub fn linha(anterior: Option<&Mensagem>, atual: &Mensagem) -> LinhaDeMensagem {
    let mesmo_dia = anterior.is_some_and(|antes| antes.dia == atual.dia);
    let continua = !atual.nova
        && anterior.is_some_and(|antes| {
            mesmo_dia
                && antes.autor == atual.autor
                && atual.minuto.saturating_sub(antes.minuto) < JANELA_DO_GRUPO_MIN
        });
    let hora = format!("{:02}:{:02}", atual.minuto / 60, atual.minuto % 60);
    let editado = if atual.editada { ", editado" } else { "" };
    LinhaDeMensagem {
        dia: if mesmo_dia {
            Default::default()
        } else {
            atual.dia.as_str().into()
        },
        nova: atual.nova,
        abre_grupo: !continua,
        mencao: atual.mencao,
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

    fn escrita(autor: &str, dia: &str, minuto: u32) -> Mensagem {
        Mensagem {
            autor: autor.into(),
            dia: dia.into(),
            minuto,
            texto: "oi".into(),
            editada: false,
            mencao: false,
            nova: false,
        }
    }

    #[test]
    fn junta_o_mesmo_autor_em_ate_cinco_minutos_e_abre_de_novo_em_dia_ou_marca_de_nao_lida() {
        let nao_lida = Mensagem {
            nova: true,
            ..escrita("ana", "Hoje", 16)
        };
        let abre: Vec<bool> = linhas(&[
            escrita("ana", "Ontem", 1),
            escrita("ana", "Hoje", 2),
            escrita("ana", "Hoje", 6),
            escrita("bia", "Hoje", 7),
            escrita("bia", "Hoje", 12),
            escrita("ana", "Hoje", 15),
            nao_lida,
        ])
        .iter()
        .map(|linha| linha.abre_grupo)
        .collect();

        assert_eq!(abre, [true, true, false, true, true, true, true]);
    }
}
