use crate::canais::Categoria;
use crate::{fala, Canal, Constelacao, LinhaDeMensagem, Membro, Presente, Usuario};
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

pub fn categorias() -> Vec<Categoria> {
    let canal = |nome: &str, nao_lidas: i32| Canal {
        id: nome.into(),
        nome: nome.into(),
        nao_lidas,
        ..Default::default()
    };
    let presente = |nome: &str, eu: bool| Presente {
        nome: nome.into(),
        inicial: inicial(nome).into(),
        eu,
    };
    let sala = Canal {
        id: "Sala de estar".into(),
        nome: "Sala de estar".into(),
        voz: true,
        presentes: ModelRc::new(VecModel::from(vec![
            presente("Outra Pessoa", false),
            presente("Pessoa de Teste", true),
        ])),
        ..Default::default()
    };
    let bastidores = Canal {
        privado: true,
        ..canal("bastidores", 0)
    };
    let categoria = |nome: &str, canais: Vec<Canal>| Categoria {
        nome: nome.into(),
        recolhida: false,
        canais,
    };
    vec![
        categoria("", vec![canal("geral", 0)]),
        categoria("Encontros", vec![sala]),
        categoria(
            "Conversas",
            vec![canal("papo", 0), canal("avisos", 3), bastidores],
        ),
    ]
}

pub fn eu() -> Usuario {
    Usuario {
        nome: "Pessoa de Teste".into(),
        inicial: "P".into(),
        status: "brilhando".into(),
    }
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
