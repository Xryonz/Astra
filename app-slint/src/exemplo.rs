use crate::anexos::{self, Anexos};
use crate::canais::Categoria;
use crate::conversa::{Conversa, Mensagem};
use crate::{Canal, Constelacao, Presente, Usuario};
use astra_nucleo::api::membros::{GrupoDeMembros, Membro};
use image::codecs::gif::{GifEncoder, Repeat};
use image::{Delay, Frame, Rgba, RgbaImage};
use slint::{ModelRc, VecModel};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU32, Ordering};
use std::time::Duration;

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
        foto: Default::default(),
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
        falando: false,
        mudo: false,
        surdo: false,
        silenciado: false,
        pessoa: nome.into(),
        nome: nome.into(),
        inicial: inicial(nome).into(),
        foto: Default::default(),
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

pub const EU: &str = "Pessoa de Teste";

pub fn eu() -> Usuario {
    Usuario {
        nome: EU.into(),
        inicial: "P".into(),
        foto: Default::default(),
        status: "brilhando".into(),
    }
}

pub fn grupos() -> Vec<GrupoDeMembros> {
    let estrela = |nome: &str, online: bool| Membro {
        id: nome.into(),
        nome: nome.into(),
        online,
        cargos: Vec::new(),
        avatar: None,
    };
    let grupo = |titulo: &str, membros: Vec<Membro>| GrupoDeMembros {
        titulo: titulo.into(),
        membros,
    };
    vec![
        grupo("Moderação", vec![estrela("Outra Pessoa", true)]),
        grupo(
            "Estrelas",
            vec![estrela(EU, true), estrela("Terceira Pessoa", false)],
        ),
    ]
}

pub fn mensagens() -> Vec<Mensagem> {
    let escrita = |id: &str, autor: &str, dia: &str, minuto: u32, texto: &str| Mensagem {
        id: id.into(),
        autor: autor.into(),
        autor_id: autor.into(),
        foto: String::new(),
        minha: eu().nome == autor,
        dia: dia.into(),
        minuto,
        texto: texto.into(),
        editada: false,
        mencao: false,
        nova: false,
        fixada: false,
        resposta: None,
        citacao: None,
        anexos: Anexos::default(),
    };
    let pasta = pasta_dos_arquivos();
    let com = |nomes: &[&str]| {
        let mut itens = Vec::new();
        let caminhos = nomes.iter().map(|nome| pasta.join(nome)).collect();
        anexos::juntar(&mut itens, caminhos);
        Anexos::new(itens)
    };
    let as_horas = |horas: u32, minutos: u32| horas * 60 + minutos;
    vec![
        escrita(
            "1",
            "Outra Pessoa",
            "Ontem",
            as_horas(21, 12),
            "Alguém topa revisar o roteiro da apresentação amanhã?",
        ),
        Mensagem {
            resposta: Some("1".into()),
            ..escrita(
                "2",
                "Pessoa de Teste",
                "Ontem",
                as_horas(21, 15),
                "Topo. Às nove, na sala de estar.",
            )
        },
        Mensagem {
            editada: true,
            ..escrita(
                "3",
                "Outra Pessoa",
                "Hoje",
                as_horas(8, 58),
                "Abri a sala. Os três pontos que anotei estão no canal de avisos.",
            )
        },
        escrita(
            "4",
            "Outra Pessoa",
            "Hoje",
            as_horas(8, 59),
            "O primeiro é a ordem dos slides.",
        ),
        Mensagem {
            anexos: com(&["tela-de-entrada.png", "canais.png"]),
            ..escrita(
                "4a",
                "Outra Pessoa",
                "Hoje",
                as_horas(8, 59),
                "Deixei o esboço das duas telas.",
            )
        },
        escrita("5", "Pessoa de Teste", "Hoje", as_horas(9, 1), "Entrando 👍"),
        Mensagem {
            nova: true,
            ..escrita(
                "6",
                "Terceira Pessoa",
                "Hoje",
                as_horas(9, 3),
                "Chego em cinco minutos, podem começar pela demonstração.",
            )
        },
        Mensagem {
            mencao: true,
            ..escrita(
                "7",
                "Terceira Pessoa",
                "Hoje",
                as_horas(9, 4),
                "@Pessoa de Teste, você abre a chamada?",
            )
        },
        Mensagem {
            anexos: com(&["roteiro.txt", "carregando.gif"]),
            ..escrita(
                "7a",
                "Terceira Pessoa",
                "Hoje",
                as_horas(9, 5),
                "",
            )
        },
        Mensagem {
            fixada: true,
            ..escrita(
                "8",
                "Outra Pessoa",
                "Hoje",
                as_horas(9, 6),
                "O roteiro ficou assim: primeiro a tela de entrada, depois a lista de canais e, por último, a chamada \
                 com a tela compartilhada. Se sobrar tempo, mostramos as configurações de aparência e os temas, que \
                 foi o que mais deu trabalho nas últimas semanas e o que mais muda de um computador para outro.",
            )
        },
    ]
}

pub fn digitando() -> &'static str {
    "Outra Pessoa está digitando…"
}

pub fn enviada(
    conversa: &Conversa,
    texto: &str,
    resposta: Option<String>,
    anexos: Anexos,
) -> Mensagem {
    static ENVIADAS: AtomicU32 = AtomicU32::new(0);
    Mensagem {
        id: format!("enviada-{}", ENVIADAS.fetch_add(1, Ordering::Relaxed)),
        autor: eu().nome.into(),
        autor_id: eu().nome.into(),
        foto: String::new(),
        minha: true,
        dia: "Hoje".into(),
        minuto: conversa.ultima().map_or(0, |antes| antes.minuto + 1),
        texto: texto.into(),
        editada: false,
        mencao: false,
        nova: false,
        fixada: false,
        resposta,
        citacao: None,
        anexos,
    }
}

fn pasta_dos_arquivos() -> PathBuf {
    let pasta = std::env::var_os("XDG_RUNTIME_DIR")
        .map_or_else(std::env::temp_dir, PathBuf::from)
        .join("astra-exemplo");
    if std::fs::create_dir_all(&pasta).is_ok() {
        let _ = desenhar_tela(1280, 720).save(pasta.join("tela-de-entrada.png"));
        let _ = desenhar_tela(600, 800).save(pasta.join("canais.png"));
        let _ = gravar_animacao(&pasta.join("carregando.gif"));
        let _ = std::fs::write(
            pasta.join("roteiro.txt"),
            "1. Tela de entrada\n2. Lista de canais\n3. Chamada com a tela compartilhada\n",
        );
    }
    pasta
}

fn desenhar_tela(largura: u32, altura: u32) -> RgbaImage {
    RgbaImage::from_fn(largura, altura, |x, y| {
        let coluna = x < largura / 4;
        let linha = y % (altura / 8) < altura / 24 && x > largura / 3 && x < largura * 4 / 5;
        let tom = if linha {
            120
        } else if coluna {
            44
        } else {
            24 + (y * 24 / altura) as u8
        };
        Rgba([tom, tom, tom, 255])
    })
}

fn gravar_animacao(caminho: &Path) -> image::ImageResult<()> {
    let mut gravador = GifEncoder::new(std::fs::File::create(caminho)?);
    gravador.set_repeat(Repeat::Infinite)?;
    for passo in 0..6u32 {
        let quadro = RgbaImage::from_fn(240, 135, |x, y| {
            let aceso = (60..75).contains(&y) && (passo * 30 + 30..passo * 30 + 60).contains(&x);
            let tom = if aceso { 216 } else { 32 };
            Rgba([tom, tom, tom, 255])
        });
        let espera = Delay::from_saturating_duration(Duration::from_millis(150));
        gravador.encode_frame(Frame::from_parts(quadro, 0, 0, espera))?;
    }
    Ok(())
}

fn inicial(nome: &str) -> String {
    nome.chars().take(1).collect()
}
