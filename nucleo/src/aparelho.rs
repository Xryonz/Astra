use std::env;
use std::ffi::OsString;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::OnceLock;

use uuid::Uuid;

const PASTA: &str = "astra-flutter";
const ARQUIVO: &str = "aparelho";

pub fn vaga_de_teste() -> Option<String> {
    env::var("ASTRA_MULTI").ok().filter(|vaga| !vaga.is_empty())
}

pub fn identificador() -> &'static str {
    static IDENTIFICADOR: OnceLock<String> = OnceLock::new();
    IDENTIFICADOR.get_or_init(|| carregar_ou_criar(&caminho()))
}

fn caminho() -> PathBuf {
    pasta_do_aplicativo().join(ARQUIVO)
}

pub fn pasta_do_aplicativo() -> PathBuf {
    let pasta = match vaga_de_teste() {
        Some(vaga) => format!("{PASTA}-teste{vaga}"),
        None => PASTA.to_string(),
    };
    pasta_de_dados().join(pasta)
}

fn pasta_de_dados() -> PathBuf {
    let base = if cfg!(windows) {
        variavel("APPDATA")
    } else {
        variavel("XDG_DATA_HOME").or_else(|| {
            variavel("HOME").map(|casa| Path::new(&casa).join(".local/share").into_os_string())
        })
    };
    base.map_or_else(env::temp_dir, PathBuf::from)
}

fn variavel(nome: &str) -> Option<OsString> {
    env::var_os(nome).filter(|valor| !valor.is_empty())
}

fn carregar_ou_criar(arquivo: &Path) -> String {
    let guardado = fs::read_to_string(arquivo)
        .ok()
        .map(|texto| texto.trim().to_string())
        .filter(|texto| Uuid::parse_str(texto).is_ok());
    if let Some(existente) = guardado {
        return existente;
    }
    let novo = Uuid::new_v4().to_string();
    if let Some(pasta) = arquivo.parent() {
        let _ = fs::create_dir_all(pasta);
    }
    let _ = fs::write(arquivo, &novo);
    novo
}

#[cfg(test)]
mod testes {
    use super::*;

    fn arquivo_do_teste(nome: &str) -> PathBuf {
        env::temp_dir()
            .join(format!("astra-aparelho-{}-{nome}", std::process::id()))
            .join(ARQUIVO)
    }

    fn limpar(arquivo: &Path) {
        if let Some(pasta) = arquivo.parent() {
            let _ = fs::remove_dir_all(pasta);
        }
    }

    #[test]
    fn criado_na_primeira_vez_e_igual_nas_seguintes() {
        let arquivo = arquivo_do_teste("persiste");
        let primeiro = carregar_ou_criar(&arquivo);
        assert!(Uuid::parse_str(&primeiro).is_ok());
        assert_eq!(carregar_ou_criar(&arquivo), primeiro);
        limpar(&arquivo);
    }

    #[test]
    fn arquivo_corrompido_e_trocado_por_um_identificador_valido() {
        let arquivo = arquivo_do_teste("corrompido");
        fs::create_dir_all(arquivo.parent().unwrap()).unwrap();
        fs::write(&arquivo, "isto-nao-e-um-uuid").unwrap();
        let novo = carregar_ou_criar(&arquivo);
        assert!(Uuid::parse_str(&novo).is_ok());
        assert_eq!(fs::read_to_string(&arquivo).unwrap(), novo);
        limpar(&arquivo);
    }

    #[test]
    fn identificadores_de_aparelhos_diferentes_nao_se_repetem() {
        let a = arquivo_do_teste("a");
        let b = arquivo_do_teste("b");
        assert_ne!(carregar_ou_criar(&a), carregar_ou_criar(&b));
        limpar(&a);
        limpar(&b);
    }
}
