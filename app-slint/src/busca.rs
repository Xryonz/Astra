use crate::conversa::inicial;
use crate::LinhaDaBusca;
use astra_nucleo::api::busca::{Achados, Alcance, PessoaAchada, ResultadoDeBusca};

const LETRAS_ANTES: usize = 24;
const MINIMO: usize = 2;
const MAXIMO: usize = 100;
const ALTURA_DO_GRUPO: f32 = 24.0;
const ALTURA_DA_LINHA: f32 = 34.0;
const ALTURA_DA_MENSAGEM: f32 = 52.0;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Filtro {
    Tudo,
    Canais,
    Pessoas,
    Mensagens,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CanalAchado {
    pub constelacao: String,
    pub nome_da_constelacao: String,
    pub id: String,
    pub nome: String,
    pub voz: bool,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Item {
    Canal(CanalAchado),
    Pessoa(PessoaAchada),
    Mensagem(ResultadoDeBusca),
}

pub fn separar(texto: &str) -> (Filtro, &str) {
    let texto = texto.trim();
    let filtro = match texto.chars().next() {
        Some('#') => Filtro::Canais,
        Some('@') => Filtro::Pessoas,
        Some('?') => Filtro::Mensagens,
        _ => return (Filtro::Tudo, texto),
    };
    (filtro, texto[1..].trim_start())
}

fn letras(termo: &str) -> usize {
    termo.encode_utf16().count()
}

pub fn alcance_no_servidor(filtro: Filtro, termo: &str) -> Option<Alcance> {
    if !(MINIMO..=MAXIMO).contains(&letras(termo)) {
        return None;
    }
    match filtro {
        Filtro::Tudo => Some(Alcance::Tudo),
        Filtro::Pessoas => Some(Alcance::Pessoas),
        Filtro::Mensagens => Some(Alcance::Mensagens),
        Filtro::Canais => None,
    }
}

pub fn aviso(filtro: Filtro, termo: &str, buscando: bool, sem_linhas: bool) -> &'static str {
    let so_do_servidor = matches!(filtro, Filtro::Pessoas | Filtro::Mensagens);
    match letras(termo) {
        0 if filtro == Filtro::Tudo => {
            "Canais (#), pessoas (@) e mensagens nos canais (?). Sem prefixo, tudo."
        }
        tamanho if tamanho > MAXIMO => "A busca aceita até 100 caracteres.",
        tamanho if tamanho < MINIMO && so_do_servidor => "Digite ao menos 2 letras.",
        1 if filtro == Filtro::Tudo => "Com 2 letras, a busca inclui pessoas e mensagens.",
        _ if buscando => "Buscando…",
        _ if sem_linhas => "Nada encontrado.",
        _ => "",
    }
}

fn minusculas(texto: impl Iterator<Item = char>) -> Vec<char> {
    texto
        .map(|letra| letra.to_lowercase().next().unwrap_or(letra))
        .collect()
}

fn posicao(texto: &[char], termo: &str) -> Option<usize> {
    let termo = minusculas(termo.chars());
    if termo.is_empty() {
        return None;
    }
    minusculas(texto.iter().copied())
        .windows(termo.len())
        .position(|janela| janela == termo)
}

pub fn casa(nome: &str, termo: &str) -> bool {
    let nome: Vec<char> = nome.chars().collect();
    termo.is_empty() || posicao(&nome, termo).is_some()
}

pub fn trecho(conteudo: &str, termo: &str) -> [String; 3] {
    let plano: Vec<char> = conteudo
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .collect();
    let juntar = |letras: &[char]| letras.iter().collect::<String>();
    let Some(inicio) = posicao(&plano, termo) else {
        return [juntar(&plano), String::new(), String::new()];
    };
    let fim = inicio + termo.chars().count();
    let de = inicio.saturating_sub(LETRAS_ANTES);
    let reticencias = if de > 0 { "…" } else { "" };
    [
        format!("{reticencias}{}", juntar(&plano[de..inicio])),
        juntar(&plano[inicio..fim]),
        juntar(&plano[fim..]),
    ]
}

fn linha_do_item(item: &Item, termo: &str, quando: &impl Fn(&str) -> String) -> LinhaDaBusca {
    match item {
        Item::Canal(canal) => LinhaDaBusca {
            tipo: "canal".into(),
            nome: canal.nome.as_str().into(),
            detalhe: canal.nome_da_constelacao.as_str().into(),
            voz: canal.voz,
            falado: format!(
                "Canal{} {}, {}",
                if canal.voz { " de voz" } else { "" },
                canal.nome,
                canal.nome_da_constelacao
            )
            .into(),
            altura: ALTURA_DA_LINHA,
            ..Default::default()
        },
        Item::Pessoa(pessoa) => LinhaDaBusca {
            tipo: "pessoa".into(),
            nome: pessoa.nome.as_str().into(),
            detalhe: format!("@{}", pessoa.usuario).into(),
            inicial: inicial(&pessoa.nome).into(),
            foto: pessoa.avatar.as_deref().unwrap_or_default().into(),
            falado: format!("Pessoa {}, @{}", pessoa.nome, pessoa.usuario).into(),
            altura: ALTURA_DA_LINHA,
            ..Default::default()
        },
        Item::Mensagem(achado) => {
            let [antes, no_termo, depois] = trecho(&achado.conteudo, termo);
            let momento = quando(&achado.criada_em);
            LinhaDaBusca {
                tipo: "mensagem".into(),
                nome: achado.autor.as_str().into(),
                detalhe: format!(
                    "#{} · {} · {momento}",
                    achado.nome_do_canal, achado.nome_da_constelacao
                )
                .into(),
                antes: antes.into(),
                achado: no_termo.into(),
                depois: depois.into(),
                inicial: inicial(&achado.autor).into(),
                foto: achado.avatar.as_deref().unwrap_or_default().into(),
                falado: format!(
                    "Mensagem de {} em {}, {momento}: {}",
                    achado.autor, achado.nome_do_canal, achado.conteudo
                )
                .into(),
                altura: ALTURA_DA_MENSAGEM,
                ..Default::default()
            }
        }
    }
}

pub fn montar(
    canais: Vec<CanalAchado>,
    remotos: &Achados,
    termo: &str,
    quando: impl Fn(&str) -> String,
) -> (Vec<LinhaDaBusca>, Vec<Item>) {
    let grupos = [
        ("Canais", canais.into_iter().map(Item::Canal).collect()),
        (
            "Pessoas",
            remotos.pessoas.iter().cloned().map(Item::Pessoa).collect(),
        ),
        (
            "Mensagens nos canais",
            remotos
                .mensagens
                .iter()
                .cloned()
                .map(Item::Mensagem)
                .collect::<Vec<_>>(),
        ),
    ];
    let mut linhas = Vec::new();
    let mut itens = Vec::new();
    let mut topo = 0.0;
    for (grupo, do_grupo) in grupos {
        for (posicao, item) in do_grupo.into_iter().enumerate() {
            let mut linha = linha_do_item(&item, termo, &quando);
            if posicao == 0 {
                linha.grupo = grupo.into();
                linha.altura += ALTURA_DO_GRUPO;
            }
            linha.topo = topo;
            topo += linha.altura;
            linhas.push(linha);
            itens.push(item);
        }
    }
    (linhas, itens)
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn o_prefixo_escolhe_o_filtro_e_sai_do_termo() {
        assert_eq!(separar("  café "), (Filtro::Tudo, "café"));
        assert_eq!(separar("#geral"), (Filtro::Canais, "geral"));
        assert_eq!(separar("@ ana"), (Filtro::Pessoas, "ana"));
        assert_eq!(separar("?"), (Filtro::Mensagens, ""));
        assert_eq!(separar(""), (Filtro::Tudo, ""));
    }

    #[test]
    fn o_servidor_so_entra_com_duas_letras_e_nunca_para_canais() {
        assert_eq!(alcance_no_servidor(Filtro::Tudo, "a"), None);
        assert_eq!(alcance_no_servidor(Filtro::Tudo, "ab"), Some(Alcance::Tudo));
        assert_eq!(alcance_no_servidor(Filtro::Canais, "geral"), None);
        assert_eq!(
            alcance_no_servidor(Filtro::Mensagens, &"a".repeat(101)),
            None
        );
    }

    #[test]
    fn o_trecho_marca_o_termo_sem_olhar_maiusculas_e_corta_o_que_vem_antes() {
        assert_eq!(trecho("Um CAFÉ\nagora", "café"), ["Um ", "CAFÉ", " agora"]);
        let longo = format!("{} alvo fim", "a".repeat(40));
        let [antes, achado, depois] = trecho(&longo, "alvo");
        assert_eq!(antes, format!("…{} ", "a".repeat(23)));
        assert_eq!((achado.as_str(), depois.as_str()), ("alvo", " fim"));
        assert_eq!(trecho("nada aqui", "outro"), ["nada aqui", "", ""]);
    }

    #[test]
    fn cada_grupo_abre_com_titulo_e_as_linhas_empilham() {
        let canal = |nome: &str| CanalAchado {
            constelacao: "s1".into(),
            nome_da_constelacao: "Casa".into(),
            id: nome.into(),
            nome: nome.into(),
            voz: false,
        };
        let remotos = Achados {
            pessoas: vec![PessoaAchada {
                id: "u1".into(),
                nome: "Ana".into(),
                usuario: "ana".into(),
                avatar: None,
            }],
            mensagens: Vec::new(),
        };
        let (linhas, itens) = montar(vec![canal("a"), canal("b")], &remotos, "a", |_| "x".into());
        let medidas: Vec<(&str, f32, f32)> = linhas
            .iter()
            .map(|linha| (linha.grupo.as_str(), linha.topo, linha.altura))
            .collect();
        assert_eq!(
            medidas,
            [
                ("Canais", 0.0, 58.0),
                ("", 58.0, 34.0),
                ("Pessoas", 92.0, 58.0)
            ]
        );
        assert_eq!(itens.len(), 3);
    }
}
