use crate::canais::Categoria;
use crate::conversa::Mensagem;
use crate::{Canal, Constelacao, Membro, Presente, Usuario};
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

pub fn mensagens() -> Vec<Mensagem> {
    let escrita = |autor: &str, dia: &str, minuto: u32, texto: &str| Mensagem {
        autor: autor.into(),
        dia: dia.into(),
        minuto,
        texto: texto.into(),
        editada: false,
        mencao: false,
        nova: false,
    };
    let as_horas = |horas: u32, minutos: u32| horas * 60 + minutos;
    vec![
        escrita(
            "Outra Pessoa",
            "Ontem",
            as_horas(21, 12),
            "Alguém topa revisar o roteiro da apresentação amanhã?",
        ),
        escrita(
            "Pessoa de Teste",
            "Ontem",
            as_horas(21, 15),
            "Topo. Às nove, na sala de estar.",
        ),
        Mensagem {
            editada: true,
            ..escrita(
                "Outra Pessoa",
                "Hoje",
                as_horas(8, 58),
                "Abri a sala. Os três pontos que anotei estão no canal de avisos.",
            )
        },
        escrita(
            "Outra Pessoa",
            "Hoje",
            as_horas(8, 59),
            "O primeiro é a ordem dos slides.",
        ),
        escrita("Pessoa de Teste", "Hoje", as_horas(9, 1), "Entrando 👍"),
        Mensagem {
            nova: true,
            ..escrita(
                "Terceira Pessoa",
                "Hoje",
                as_horas(9, 3),
                "Chego em cinco minutos, podem começar pela demonstração.",
            )
        },
        Mensagem {
            mencao: true,
            ..escrita(
                "Terceira Pessoa",
                "Hoje",
                as_horas(9, 4),
                "@Pessoa de Teste, você abre a chamada?",
            )
        },
        escrita(
            "Outra Pessoa",
            "Hoje",
            as_horas(9, 6),
            "O roteiro ficou assim: primeiro a tela de entrada, depois a lista de canais e, por último, a chamada \
             com a tela compartilhada. Se sobrar tempo, mostramos as configurações de aparência e os temas, que \
             foi o que mais deu trabalho nas últimas semanas e o que mais muda de um computador para outro.",
        ),
    ]
}

pub fn digitando() -> &'static str {
    "Outra Pessoa está digitando…"
}

pub fn enviada(anterior: Option<&Mensagem>, texto: &str) -> Mensagem {
    Mensagem {
        autor: eu().nome.into(),
        dia: "Hoje".into(),
        minuto: anterior.map_or(0, |antes| antes.minuto + 1),
        texto: texto.into(),
        editada: false,
        mencao: false,
        nova: false,
    }
}

fn inicial(nome: &str) -> String {
    nome.chars().take(1).collect()
}
