use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, PoisonError};

use serde::{Deserialize, Serialize};

use crate::aparelho;

const ARQUIVO: &str = "preferencias.json";
const EXTENSAO_DO_ARQUIVO_RUIM: &str = "json.bak";
const EXTENSAO_DO_TEMPORARIO: &str = "json.tmp";

static GRAVACAO: Mutex<()> = Mutex::new(());

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TamanhoDaFonte {
    Pequena,
    Padrao,
    Grande,
    Maior,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Densidade {
    Compacta,
    Confortavel,
    Espacosa,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PlanoDeFundo {
    Liso,
    Estrelas,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Preferencias {
    #[serde(default)]
    pub reduzir_movimento: bool,
    #[serde(default)]
    pub alto_contraste: bool,
    #[serde(default = "tamanho_da_fonte_padrao")]
    pub tamanho_da_fonte: TamanhoDaFonte,
    #[serde(default = "densidade_padrao")]
    pub densidade: Densidade,
    #[serde(default = "destaque_padrao")]
    pub destaque: String,
    #[serde(default = "fundo_padrao")]
    pub fundo: String,
    #[serde(default = "plano_de_fundo_padrao")]
    pub plano_de_fundo: PlanoDeFundo,
    #[serde(default)]
    pub saida_de_voz: String,
    #[serde(default)]
    pub entrada_de_voz: String,
}

fn tamanho_da_fonte_padrao() -> TamanhoDaFonte {
    TamanhoDaFonte::Padrao
}

fn densidade_padrao() -> Densidade {
    Densidade::Confortavel
}

fn destaque_padrao() -> String {
    "neutral-white".to_string()
}

fn fundo_padrao() -> String {
    "neutral-black".to_string()
}

fn plano_de_fundo_padrao() -> PlanoDeFundo {
    PlanoDeFundo::Liso
}

fn padrao() -> Preferencias {
    Preferencias {
        reduzir_movimento: false,
        alto_contraste: false,
        tamanho_da_fonte: tamanho_da_fonte_padrao(),
        densidade: densidade_padrao(),
        destaque: destaque_padrao(),
        fundo: fundo_padrao(),
        plano_de_fundo: plano_de_fundo_padrao(),
        saida_de_voz: String::new(),
        entrada_de_voz: String::new(),
    }
}

pub(crate) fn ler(arquivo: &Path) -> Preferencias {
    let Ok(bytes) = fs::read(arquivo) else {
        return padrao();
    };
    serde_json::from_slice(&bytes).unwrap_or_else(|_| {
        let _ = fs::rename(arquivo, arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM));
        padrao()
    })
}

pub(crate) fn gravar<T: Serialize>(arquivo: &Path, valor: &T) -> io::Result<()> {
    let _trava = GRAVACAO.lock().unwrap_or_else(PoisonError::into_inner);
    if let Some(pasta) = arquivo.parent() {
        fs::create_dir_all(pasta)?;
    }
    let temporario = arquivo.with_extension(EXTENSAO_DO_TEMPORARIO);
    fs::write(&temporario, serde_json::to_vec_pretty(valor)?)?;
    fs::rename(&temporario, arquivo)
}

pub(crate) fn caminho_do_arquivo() -> PathBuf {
    aparelho::pasta_do_aplicativo().join(ARQUIVO)
}

#[flutter_rust_bridge::frb(sync)]
pub fn carregar_preferencias() -> Preferencias {
    ler(&caminho_do_arquivo())
}

pub fn definir_preferencias(novas: Preferencias) -> Result<(), String> {
    gravar(&caminho_do_arquivo(), &novas).map_err(|erro| erro.to_string())?;
    super::voz::aplicar_os_aparelhos(&novas);
    Ok(())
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

    fn com_movimento_reduzido(valor: bool) -> Preferencias {
        Preferencias {
            reduzir_movimento: valor,
            ..padrao()
        }
    }

    #[test]
    fn sem_arquivo_valem_os_padroes() {
        let arquivo = arquivo_do_teste("sem-arquivo");
        assert_eq!(ler(&arquivo), padrao());
    }

    #[test]
    fn os_padroes_sao_tamanho_padrao_densidade_confortavel_movimento_e_contraste_normais() {
        let esperado = Preferencias {
            reduzir_movimento: false,
            alto_contraste: false,
            tamanho_da_fonte: TamanhoDaFonte::Padrao,
            densidade: Densidade::Confortavel,
            destaque: "neutral-white".to_string(),
            fundo: "neutral-black".to_string(),
            plano_de_fundo: PlanoDeFundo::Liso,
            saida_de_voz: String::new(),
            entrada_de_voz: String::new(),
        };
        assert_eq!(padrao(), esperado);
    }

    #[test]
    fn o_que_foi_gravado_volta_na_leitura() {
        let arquivo = arquivo_do_teste("volta");
        gravar(&arquivo, &com_movimento_reduzido(true)).unwrap();
        assert!(ler(&arquivo).reduzir_movimento);
        gravar(&arquivo, &com_movimento_reduzido(false)).unwrap();
        assert!(!ler(&arquivo).reduzir_movimento);
        limpar(&arquivo);
    }

    #[test]
    fn todas_as_combinacoes_de_contraste_fonte_e_densidade_voltam_iguais() {
        let arquivo = arquivo_do_teste("combinacoes");
        let tamanhos = [
            TamanhoDaFonte::Pequena,
            TamanhoDaFonte::Padrao,
            TamanhoDaFonte::Grande,
            TamanhoDaFonte::Maior,
        ];
        let densidades = [
            Densidade::Compacta,
            Densidade::Confortavel,
            Densidade::Espacosa,
        ];
        for alto_contraste in [false, true] {
            for tamanho_da_fonte in tamanhos {
                for densidade in densidades {
                    let gravadas = Preferencias {
                        reduzir_movimento: true,
                        alto_contraste,
                        tamanho_da_fonte,
                        densidade,
                        ..padrao()
                    };
                    gravar(&arquivo, &gravadas).unwrap();
                    assert_eq!(ler(&arquivo), gravadas);
                }
            }
        }
        limpar(&arquivo);
    }

    #[test]
    fn o_arquivo_guarda_os_nomes_em_snake_case() {
        let arquivo = arquivo_do_teste("nomes");
        let gravadas = Preferencias {
            reduzir_movimento: true,
            alto_contraste: true,
            tamanho_da_fonte: TamanhoDaFonte::Maior,
            densidade: Densidade::Espacosa,
            destaque: "gold".to_string(),
            fundo: "navy".to_string(),
            plano_de_fundo: PlanoDeFundo::Estrelas,
            saida_de_voz: "Caixa".to_string(),
            entrada_de_voz: "Fone".to_string(),
        };
        gravar(&arquivo, &gravadas).unwrap();
        let texto = fs::read_to_string(&arquivo).unwrap();
        assert!(texto.contains(r#""reduzir_movimento": true"#));
        assert!(texto.contains(r#""alto_contraste": true"#));
        assert!(texto.contains(r#""tamanho_da_fonte": "maior""#));
        assert!(texto.contains(r#""densidade": "espacosa""#));
        assert!(texto.contains(r#""destaque": "gold""#));
        assert!(texto.contains(r#""fundo": "navy""#));
        assert!(texto.contains(r#""plano_de_fundo": "estrelas""#));
        limpar(&arquivo);
    }

    #[test]
    fn gravar_cria_a_pasta_que_faltar() {
        let arquivo = arquivo_do_teste("pasta-nova");
        limpar(&arquivo);
        assert!(!arquivo.parent().unwrap().exists());
        gravar(&arquivo, &com_movimento_reduzido(true)).unwrap();
        assert!(arquivo.exists());
        limpar(&arquivo);
    }

    #[test]
    fn a_gravacao_nao_deixa_o_temporario_para_tras() {
        let arquivo = arquivo_do_teste("temporario");
        gravar(&arquivo, &com_movimento_reduzido(true)).unwrap();
        assert!(!arquivo.with_extension(EXTENSAO_DO_TEMPORARIO).exists());
        limpar(&arquivo);
    }

    #[test]
    fn arquivo_vazio_de_campos_cai_nos_padroes_sem_virar_bak() {
        let arquivo = arquivo_do_teste("campo-ausente");
        escrever(&arquivo, b"{}");
        assert_eq!(ler(&arquivo), padrao());
        assert!(!arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn arquivo_da_fatia_anterior_mantem_o_movimento_e_ganha_os_padroes_novos() {
        let arquivo = arquivo_do_teste("fatia-anterior");
        escrever(&arquivo, br#"{"reduzir_movimento": true}"#);
        let lidas = ler(&arquivo);
        assert!(lidas.reduzir_movimento);
        assert_eq!(lidas.tamanho_da_fonte, TamanhoDaFonte::Padrao);
        assert_eq!(lidas.densidade, Densidade::Confortavel);
        assert_eq!(lidas.plano_de_fundo, PlanoDeFundo::Liso);
        assert!(!arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn arquivo_da_fatia_anterior_ganha_o_contraste_normal_sem_perder_o_resto() {
        let arquivo = arquivo_do_teste("sem-contraste");
        escrever(
            &arquivo,
            br#"{"reduzir_movimento": true, "tamanho_da_fonte": "grande", "densidade": "espacosa"}"#,
        );
        let lidas = ler(&arquivo);
        assert!(!lidas.alto_contraste);
        assert!(lidas.reduzir_movimento);
        assert_eq!(lidas.tamanho_da_fonte, TamanhoDaFonte::Grande);
        assert_eq!(lidas.densidade, Densidade::Espacosa);
        assert!(!arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn arquivo_sem_tema_ganha_o_preto_e_branco_sem_perder_o_resto() {
        let arquivo = arquivo_do_teste("sem-tema");
        escrever(
            &arquivo,
            br#"{"reduzir_movimento": true, "alto_contraste": true, "tamanho_da_fonte": "grande", "densidade": "compacta"}"#,
        );
        let lidas = ler(&arquivo);
        assert_eq!(lidas.destaque, "neutral-white");
        assert_eq!(lidas.fundo, "neutral-black");
        assert!(lidas.reduzir_movimento);
        assert!(lidas.alto_contraste);
        assert_eq!(lidas.tamanho_da_fonte, TamanhoDaFonte::Grande);
        assert_eq!(lidas.densidade, Densidade::Compacta);
        assert!(!arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn o_tema_escolhido_volta_na_leitura() {
        let arquivo = arquivo_do_teste("tema-volta");
        let gravadas = Preferencias {
            destaque: "teal".to_string(),
            fundo: "petrol".to_string(),
            ..padrao()
        };
        gravar(&arquivo, &gravadas).unwrap();
        assert_eq!(ler(&arquivo), gravadas);
        limpar(&arquivo);
    }

    #[test]
    fn so_o_destaque_no_arquivo_deixa_o_fundo_no_padrao() {
        let arquivo = arquivo_do_teste("so-o-destaque");
        escrever(&arquivo, br#"{"destaque": "copper"}"#);
        let lidas = ler(&arquivo);
        assert_eq!(lidas.destaque, "copper");
        assert_eq!(lidas.fundo, "neutral-black");
        limpar(&arquivo);
    }

    #[test]
    fn id_de_tema_que_o_app_nao_conhece_e_guardado_como_veio() {
        let arquivo = arquivo_do_teste("id-desconhecido");
        escrever(&arquivo, br#"{"destaque": "magenta", "fundo": "abismo"}"#);
        let lidas = ler(&arquivo);
        assert_eq!(lidas.destaque, "magenta");
        assert_eq!(lidas.fundo, "abismo");
        assert!(!arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn tema_que_nao_e_texto_vira_bak() {
        let arquivo = arquivo_do_teste("tema-tipo-errado");
        escrever(&arquivo, br#"{"destaque": 7}"#);
        assert_eq!(ler(&arquivo), padrao());
        assert!(arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn campo_ausente_cai_no_padrao_so_dele() {
        let arquivo = arquivo_do_teste("so-a-densidade");
        escrever(&arquivo, br#"{"densidade": "compacta"}"#);
        let lidas = ler(&arquivo);
        assert_eq!(lidas.densidade, Densidade::Compacta);
        assert_eq!(lidas.tamanho_da_fonte, TamanhoDaFonte::Padrao);
        assert!(!lidas.reduzir_movimento);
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
    fn variante_desconhecida_vira_bak_e_parte_dos_padroes() {
        let arquivo = arquivo_do_teste("variante-desconhecida");
        escrever(
            &arquivo,
            br#"{"reduzir_movimento": true, "tamanho_da_fonte": "gigante"}"#,
        );
        assert_eq!(ler(&arquivo), padrao());
        assert!(arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        assert!(!arquivo.exists());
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
        assert_eq!(ler(&arquivo), padrao());
        gravar(&arquivo, &com_movimento_reduzido(true)).unwrap();
        assert!(ler(&arquivo).reduzir_movimento);
        assert!(arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn gravacoes_ao_mesmo_tempo_nao_corrompem_o_arquivo() {
        let arquivo = arquivo_do_teste("concorrente");
        let fios: Vec<_> = (0..16)
            .map(|indice| {
                let alvo = arquivo.clone();
                std::thread::spawn(move || {
                    let gravadas = Preferencias {
                        reduzir_movimento: indice % 2 == 0,
                        alto_contraste: indice % 2 == 1,
                        tamanho_da_fonte: TamanhoDaFonte::Grande,
                        densidade: Densidade::Compacta,
                        ..padrao()
                    };
                    gravar(&alvo, &gravadas).unwrap();
                })
            })
            .collect();
        for fio in fios {
            fio.join().unwrap();
        }
        let final_lido = ler(&arquivo);
        assert_ne!(final_lido.reduzir_movimento, final_lido.alto_contraste);
        assert_eq!(final_lido.tamanho_da_fonte, TamanhoDaFonte::Grande);
        assert_eq!(final_lido.densidade, Densidade::Compacta);
        assert!(!arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&arquivo);
    }

    #[test]
    fn gravar_numa_pasta_impossivel_devolve_erro() {
        let ocupado = arquivo_do_teste("impossivel");
        escrever(&ocupado, b"x");
        let dentro_de_arquivo = ocupado.join("filho").join(ARQUIVO);
        assert!(gravar(&dentro_de_arquivo, &padrao()).is_err());
        limpar(&ocupado);
    }
}
