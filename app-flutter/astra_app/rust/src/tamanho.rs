use std::fs;
use std::path::{Path, PathBuf};

const LIMITE_DE_PRODUCAO: usize = 500;
const GERADOS: [&str; 1] = ["frb_generated.rs"];

fn arquivos_rs(pasta: &Path, achados: &mut Vec<PathBuf>) {
    for entrada in fs::read_dir(pasta).unwrap() {
        let caminho = entrada.unwrap().path();
        if caminho.is_dir() {
            arquivos_rs(&caminho, achados);
        } else if caminho.extension().is_some_and(|ext| ext == "rs") {
            achados.push(caminho);
        }
    }
}

fn abre_modulo_de_teste(linha: &str) -> bool {
    let linha = linha.trim_start();
    linha.starts_with("mod ") || linha.starts_with("pub(crate) mod ")
}

fn linhas_de_producao(fonte: &str) -> usize {
    let linhas: Vec<&str> = fonte.lines().collect();
    linhas
        .windows(2)
        .position(|par| par[0].trim() == "#[cfg(test)]" && abre_modulo_de_teste(par[1]))
        .unwrap_or(linhas.len())
}

#[test]
fn producao_termina_onde_comeca_o_modulo_de_teste() {
    let fonte = "fn a() {}\n\n#[cfg(test)]\nmod testes {\n    fn b() {}\n}\n";
    assert_eq!(linhas_de_producao(fonte), 2);
}

#[test]
fn cfg_de_teste_em_funcao_no_meio_da_producao_nao_corta_a_conta() {
    let fonte = "#[cfg(test)]\nasync fn a() {}\n#[cfg(not(test))]\nasync fn a() {}\nfn b() {}\n";
    assert_eq!(linhas_de_producao(fonte), 5);
}

#[test]
fn modulo_de_apoio_de_teste_com_visibilidade_tambem_corta() {
    let fonte = "fn a() {}\n#[cfg(test)]\npub(crate) mod apoio {\n}\n";
    assert_eq!(linhas_de_producao(fonte), 1);
}

#[test]
fn nenhum_modulo_passa_do_limite_de_producao() {
    let mut achados = Vec::new();
    arquivos_rs(
        &Path::new(env!("CARGO_MANIFEST_DIR")).join("src"),
        &mut achados,
    );
    assert!(!achados.is_empty());
    let acima: Vec<String> = achados
        .iter()
        .filter(|caminho| {
            let nome = caminho.file_name().unwrap().to_string_lossy();
            !GERADOS.contains(&nome.as_ref())
        })
        .filter_map(|caminho| {
            let linhas = linhas_de_producao(&fs::read_to_string(caminho).unwrap());
            (linhas > LIMITE_DE_PRODUCAO).then(|| format!("{}: {linhas} linhas", caminho.display()))
        })
        .collect();
    assert!(
        acima.is_empty(),
        "módulos acima de {LIMITE_DE_PRODUCAO} linhas de produção: {acima:?}"
    );
}
