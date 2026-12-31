use crate::{fala, Canal, Constelacao, GrupoDeCanais, LinhaDeMensagem, Membro};
use slint::{ModelRc, VecModel};

pub fn constelacoes() -> Vec<Constelacao> {
    [
        ("Turma de sexta", false),
        ("Estudos", true),
        ("Jogos", false),
        ("Família", false),
    ]
    .into_iter()
    .map(|(nome, novidade)| Constelacao {
        nome: nome.into(),
        inicial: inicial(nome).into(),
        novidade,
    })
    .collect()
}

pub fn grupos() -> Vec<GrupoDeCanais> {
    let canal = |nome: &str| Canal {
        id: nome.into(),
        nome: nome.into(),
        voz: false,
    };
    let sala = |nome: &str| Canal {
        id: nome.into(),
        nome: nome.into(),
        voz: true,
    };
    let grupo = |categoria: &str, canais: Vec<Canal>| GrupoDeCanais {
        categoria: categoria.into(),
        canais: ModelRc::new(VecModel::from(canais)),
    };
    vec![
        grupo("", vec![canal("geral")]),
        grupo("Encontros", vec![sala("Sala de estar")]),
        grupo("Conversas", vec![canal("papo"), canal("avisos")]),
    ]
}

pub fn membros() -> Vec<Membro> {
    [
        ("Outra Pessoa", true),
        ("Pessoa de Teste", true),
        ("Terceira Pessoa", false),
    ]
    .into_iter()
    .map(|(nome, online)| Membro {
        nome: nome.into(),
        inicial: inicial(nome).into(),
        online,
    })
    .collect()
}

pub fn mensagens() -> Vec<LinhaDeMensagem> {
    [
        (
            "Ontem",
            "Outra Pessoa",
            "21:12",
            "Alguém topa revisar o roteiro da apresentação amanhã?",
            false,
        ),
        (
            "",
            "Pessoa de Teste",
            "21:15",
            "Topo. Às nove, na sala de estar.",
            false,
        ),
        (
            "Hoje",
            "Outra Pessoa",
            "08:58",
            "Abri a sala. Os três pontos que anotei estão no canal de avisos.",
            true,
        ),
        ("", "Pessoa de Teste", "09:01", "Entrando 👍", false),
        (
            "",
            "Terceira Pessoa",
            "09:03",
            "Chego em cinco minutos, podem começar pela demonstração.",
            false,
        ),
    ]
    .into_iter()
    .map(|(dia, autor, hora, texto, editada)| mensagem(dia, autor, hora, texto, editada))
    .collect()
}

pub fn mensagem(dia: &str, autor: &str, hora: &str, texto: &str, editada: bool) -> LinhaDeMensagem {
    let mut linha = LinhaDeMensagem {
        dia: dia.into(),
        autor: autor.into(),
        inicial: inicial(autor).into(),
        hora: hora.into(),
        texto: texto.into(),
        editada,
        falado: Default::default(),
    };
    linha.falado = fala::falado(&linha).into();
    linha
}

fn inicial(nome: &str) -> String {
    nome.chars().take(1).collect()
}
