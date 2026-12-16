use std::fs;
use std::io;
use std::path::Path;
use std::sync::{Mutex, PoisonError};

use serde::{Deserialize, Serialize};

use crate::aparelho;

const ARQUIVO: &str = "preferencias.json";
const EXTENSAO_DO_ARQUIVO_RUIM: &str = "json.bak";
const EXTENSAO_DO_TEMPORARIO: &str = "json.tmp";

static GRAVACAO: Mutex<()> = Mutex::new(());

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Preferencias {
    #[serde(default)]
    pub reduzir_movimento: bool,
}

fn padrao() -> Preferencias {
    Preferencias {
        reduzir_movimento: false,
    }
}

fn ler(arquivo: &Path) -> Preferencias {
    let Ok(bytes) = fs::read(arquivo) else {
        return padrao();
    };
    serde_json::from_slice(&bytes).unwrap_or_else(|_| {
        let _ = fs::rename(arquivo, arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM));
        padrao()
    })
}

fn gravar(arquivo: &Path, preferencias: &Preferencias) -> io::Result<()> {
    if let Some(pasta) = arquivo.parent() {
        fs::create_dir_all(pasta)?;
    }
    let temporario = arquivo.with_extension(EXTENSAO_DO_TEMPORARIO);
    fs::write(&temporario, serde_json::to_vec_pretty(preferencias)?)?;
    fs::rename(&temporario, arquivo)
}

fn alterar(arquivo: &Path, mudanca: impl FnOnce(&mut Preferencias)) -> io::Result<()> {
    let _trava = GRAVACAO.lock().unwrap_or_else(PoisonError::into_inner);
    let mut preferencias = ler(arquivo);
    mudanca(&mut preferencias);
    gravar(arquivo, &preferencias)
}

#[flutter_rust_bridge::frb(sync)]
pub fn carregar_preferencias() -> Preferencias {
    ler(&aparelho::pasta_do_aplicativo().join(ARQUIVO))
}

pub fn definir_reduzir_movimento(valor: bool) -> Result<(), String> {
    alterar(
        &aparelho::pasta_do_aplicativo().join(ARQUIVO),
        |preferencias| {
            preferencias.reduzir_movimento = valor;
        },
    )
    .map_err(|erro| erro.to_string())
}

#[cfg(test)]
mod testes {
    use std::env;
    use std::path::PathBuf;

    use super::*;

    fn arquivo_do_teste(nome: &str) -> PathBuf {
        env::temp_dir()
            .join(format!("astra-preferencias-{}-{nome}", std::process::id()))
            .join(ARQUIVO)
    }

    fn limpar(arquivo: &Path) {
        if let Some(pasta) = arquivo.parent() {
            let _ = fs::remove_dir_all(pasta);
        }
    }

    fn escrever(arquivo: &Path, conteudo: &[u8]) {
        fs::create_dir_all(arquivo.parent().unwrap()).unwrap();
        fs::write(arquivo, conteudo).unwrap();
    }

    #[test]
    fn sem_arquivo_valem_os_padroes() {
        let arquivo = arquivo_do_teste("sem-arquivo");
        assert_eq!(ler(&arquivo), padrao());
        assert!(!padrao().reduzir_movimento);
    }

    #[test]
    fn o_que_foi_gravado_volta_na_leitura() {
        let arquivo = arquivo_do_teste("volta");
        alterar(&arquivo, |p| p.reduzir_movimento = true).unwrap();
        assert!(ler(&arquivo).reduzir_movimento);
        alterar(&arquivo, |p| p.reduzir_movimento = false).unwrap();
        assert!(!ler(&arquivo).reduzir_movimento);
        limpar(&arquivo);
    }

    #[test]
    fn gravar_cria_a_pasta_que_faltar() {
        let arquivo = arquivo_do_teste("pasta-nova");
        limpar(&arquivo);
        assert!(!arquivo.parent().unwrap().exists());
        alterar(&arquivo, |p| p.reduzir_movimento = true).unwrap();
        assert!(arquivo.exists());
        limpar(&arquivo);
    }

    #[test]
    fn a_gravacao_nao_deixa_o_temporario_para_tras() {
        let arquivo = arquivo_do_teste("temporario");
        alterar(&arquivo, |p| p.reduzir_movimento = true).unwrap();
        assert!(!arquivo.with_extension(EXTENSAO_DO_TEMPORARIO).exists());
        limpar(&arquivo);
    }

    #[test]
    fn campo_ausente_no_arquivo_cai_no_padrao() {
        let arquivo = arquivo_do_teste("campo-ausente");
        escrever(&arquivo, b"{}");
        assert_eq!(ler(&arquivo), padrao());
        assert!(!arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn campo_desconhecido_e_ignorado_sem_perder_o_conhecido() {
        let arquivo = arquivo_do_teste("campo-desconhecido");
        escrever(&arquivo, br#"{"reduzir_movimento": true, "tema": "solar"}"#);
        assert!(ler(&arquivo).reduzir_movimento);
        limpar(&arquivo);
    }

    #[test]
    fn json_quebrado_vira_bak_e_parte_dos_padroes() {
        let arquivo = arquivo_do_teste("quebrado");
        escrever(&arquivo, b"{\"reduzir_movimento\": tr");
        assert_eq!(ler(&arquivo), padrao());
        let guardado = arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM);
        assert_eq!(fs::read(&guardado).unwrap(), b"{\"reduzir_movimento\": tr");
        assert!(!arquivo.exists());
        limpar(&arquivo);
    }

    #[test]
    fn arquivo_com_bytes_invalidos_tambem_vira_bak() {
        let arquivo = arquivo_do_teste("bytes-invalidos");
        escrever(&arquivo, &[0xff, 0xfe, 0x00]);
        assert_eq!(ler(&arquivo), padrao());
        assert!(arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn tipo_errado_num_campo_vira_bak() {
        let arquivo = arquivo_do_teste("tipo-errado");
        escrever(&arquivo, br#"{"reduzir_movimento": "sim"}"#);
        assert_eq!(ler(&arquivo), padrao());
        assert!(arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn depois_do_bak_a_proxima_gravacao_recria_o_arquivo() {
        let arquivo = arquivo_do_teste("recria");
        escrever(&arquivo, b"lixo");
        alterar(&arquivo, |p| p.reduzir_movimento = true).unwrap();
        assert!(ler(&arquivo).reduzir_movimento);
        assert!(arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn a_alteracao_parte_do_que_ja_esta_no_arquivo() {
        let arquivo = arquivo_do_teste("parte-do-arquivo");
        escrever(&arquivo, br#"{"reduzir_movimento": true}"#);
        alterar(&arquivo, |_| {}).unwrap();
        assert!(ler(&arquivo).reduzir_movimento);
        limpar(&arquivo);
    }

    #[test]
    fn gravacoes_ao_mesmo_tempo_nao_corrompem_o_arquivo() {
        let arquivo = arquivo_do_teste("concorrente");
        let fios: Vec<_> = (0..16)
            .map(|indice| {
                let alvo = arquivo.clone();
                std::thread::spawn(move || {
                    alterar(&alvo, |p| p.reduzir_movimento = indice % 2 == 0).unwrap();
                })
            })
            .collect();
        for fio in fios {
            fio.join().unwrap();
        }
        assert!(serde_json::from_slice::<Preferencias>(&fs::read(&arquivo).unwrap()).is_ok());
        assert!(!arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn gravar_numa_pasta_impossivel_devolve_erro() {
        let ocupado = arquivo_do_teste("impossivel");
        escrever(&ocupado, b"x");
        let dentro_de_arquivo = ocupado.join("filho").join(ARQUIVO);
        assert!(alterar(&dentro_de_arquivo, |p| p.reduzir_movimento = true).is_err());
        limpar(&ocupado);
    }
}
