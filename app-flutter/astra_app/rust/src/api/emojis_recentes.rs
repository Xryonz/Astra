use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, PoisonError};

use crate::aparelho;
use crate::api::preferencias::gravar;

const ARQUIVO: &str = "emojis_recentes.json";
const EXTENSAO_DO_ARQUIVO_RUIM: &str = "json.bak";
const LIMITE: usize = 24;
const BYTES_MAXIMOS_DO_EMOJI: usize = 32;

static TROCA: Mutex<()> = Mutex::new(());

fn arquivo() -> PathBuf {
    aparelho::pasta_do_aplicativo().join(ARQUIVO)
}

fn emoji_valido(texto: &str) -> bool {
    !texto.is_empty()
        && texto.len() <= BYTES_MAXIMOS_DO_EMOJI
        && !texto
            .chars()
            .any(|letra| letra.is_whitespace() || letra.is_control())
}

fn ler(arquivo: &Path) -> Vec<String> {
    let Ok(bytes) = fs::read(arquivo) else {
        return Vec::new();
    };
    match serde_json::from_slice::<Vec<String>>(&bytes) {
        Ok(lista) => lista
            .into_iter()
            .filter(|emoji| emoji_valido(emoji))
            .take(LIMITE)
            .collect(),
        Err(_) => {
            let _ = fs::rename(arquivo, arquivo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM));
            Vec::new()
        }
    }
}

fn registrar(arquivo: &Path, emoji: &str) -> Result<Vec<String>, String> {
    if !emoji_valido(emoji) {
        return Err("emoji inválido".to_string());
    }
    let _trava = TROCA.lock().unwrap_or_else(PoisonError::into_inner);
    let mut lista = ler(arquivo);
    lista.retain(|existente| existente != emoji);
    lista.insert(0, emoji.to_string());
    lista.truncate(LIMITE);
    gravar(arquivo, &lista).map_err(|erro| erro.to_string())?;
    Ok(lista)
}

#[flutter_rust_bridge::frb(sync)]
pub fn listar_emojis_recentes() -> Vec<String> {
    ler(&arquivo())
}

pub fn registrar_emoji_recente(emoji: String) -> Result<Vec<String>, String> {
    registrar(&arquivo(), &emoji)
}

#[cfg(test)]
mod testes {
    use std::env;
    use std::thread;

    use super::*;

    fn arquivo_do_teste(nome: &str) -> PathBuf {
        env::temp_dir()
            .join(format!("astra-emojis-{}-{nome}", std::process::id()))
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
    fn sem_arquivo_nao_ha_recentes() {
        assert!(ler(&arquivo_do_teste("sem-arquivo")).is_empty());
    }

    #[test]
    fn o_ultimo_escolhido_vai_para_a_frente_e_a_lista_volta_na_leitura() {
        let alvo = arquivo_do_teste("frente");
        registrar(&alvo, "😀").unwrap();
        let devolvida = registrar(&alvo, "🔥").unwrap();
        assert_eq!(devolvida, ["🔥", "😀"]);
        assert_eq!(ler(&alvo), ["🔥", "😀"]);
        limpar(&alvo);
    }

    #[test]
    fn repetir_um_emoji_move_para_a_frente_sem_duplicar() {
        let alvo = arquivo_do_teste("repetido");
        registrar(&alvo, "😀").unwrap();
        registrar(&alvo, "🔥").unwrap();
        registrar(&alvo, "🎉").unwrap();
        let devolvida = registrar(&alvo, "😀").unwrap();
        assert_eq!(devolvida, ["😀", "🎉", "🔥"]);
        limpar(&alvo);
    }

    #[test]
    fn a_lista_guarda_no_maximo_24_e_descarta_os_mais_antigos() {
        let alvo = arquivo_do_teste("teto");
        let emojis: Vec<String> = (0..30)
            .map(|indice| char::from_u32(0x1F600 + indice).unwrap().to_string())
            .collect();
        let mut devolvida = Vec::new();
        for emoji in &emojis {
            devolvida = registrar(&alvo, emoji).unwrap();
        }
        let lida = ler(&alvo);
        assert_eq!(lida.len(), 24);
        assert_eq!(lida[0], emojis[29]);
        assert_eq!(lida[23], emojis[6]);
        assert_eq!(devolvida, lida);
        let gravada: Vec<String> = serde_json::from_slice(&fs::read(&alvo).unwrap()).unwrap();
        assert_eq!(gravada, lida);
        limpar(&alvo);
    }

    #[test]
    fn exatamente_24_cabem_sem_descartar_nenhum() {
        let alvo = arquivo_do_teste("exato");
        for indice in 0..24 {
            registrar(
                &alvo,
                &char::from_u32(0x1F600 + indice).unwrap().to_string(),
            )
            .unwrap();
        }
        assert_eq!(ler(&alvo).len(), 24);
        assert!(ler(&alvo).contains(&"😀".to_string()));
        limpar(&alvo);
    }

    #[test]
    fn emoji_composto_com_juncao_e_seletor_de_variacao_e_aceito() {
        let alvo = arquivo_do_teste("composto");
        for emoji in ["👨‍👩‍👧‍👦", "🐻‍❄️", "☠️", "1️⃣"] {
            registrar(&alvo, emoji).unwrap();
        }
        assert_eq!(ler(&alvo), ["1️⃣", "☠️", "🐻‍❄️", "👨‍👩‍👧‍👦"]);
        limpar(&alvo);
    }

    #[test]
    fn emoji_vazio_com_espaco_ou_quebra_de_linha_e_recusado_e_nada_e_gravado() {
        let alvo = arquivo_do_teste("invalidos");
        for invalido in ["", " ", "😀 🔥", "😀\n", "\t", "\u{7}"] {
            assert!(registrar(&alvo, invalido).is_err(), "{invalido:?}");
        }
        assert!(!alvo.exists());
        limpar(&alvo);
    }

    #[test]
    fn o_limite_de_32_bytes_aceita_32_e_recusa_33() {
        let alvo = arquivo_do_teste("bytes");
        let no_limite = "😀".repeat(8);
        assert_eq!(no_limite.len(), 32);
        assert!(registrar(&alvo, &no_limite).is_ok());
        let acima = format!("{no_limite}a");
        assert!(registrar(&alvo, &acima).is_err());
        assert_eq!(ler(&alvo), [no_limite]);
        limpar(&alvo);
    }

    #[test]
    fn arquivo_corrompido_vira_lista_vazia_e_fica_guardado_ao_lado() {
        let alvo = arquivo_do_teste("corrompido");
        escrever(&alvo, b"{nao e json");
        assert!(ler(&alvo).is_empty());
        assert!(!alvo.exists());
        assert!(alvo.with_extension(EXTENSAO_DO_ARQUIVO_RUIM).exists());
        limpar(&alvo);
    }

    #[test]
    fn entradas_invalidas_no_arquivo_sao_descartadas_na_leitura() {
        let alvo = arquivo_do_teste("sujo");
        escrever(&alvo, r#"["😀", "", "a b", "🔥", "x\ny"]"#.as_bytes());
        assert_eq!(ler(&alvo), ["😀", "🔥"]);
        limpar(&alvo);
    }

    #[test]
    fn arquivo_com_mais_de_24_entradas_e_cortado_na_leitura() {
        let alvo = arquivo_do_teste("longo");
        let muitas: Vec<String> = (0..40).map(|indice| format!("e{indice}")).collect();
        escrever(&alvo, &serde_json::to_vec(&muitas).unwrap());
        let lida = ler(&alvo);
        assert_eq!(lida.len(), 24);
        assert_eq!(lida[0], "e0");
        limpar(&alvo);
    }

    #[test]
    fn registrar_em_pasta_impossivel_devolve_erro() {
        let alvo = arquivo_do_teste("impossivel");
        escrever(&alvo, b"[]");
        let dentro_de_arquivo = alvo.join("dentro").join(ARQUIVO);
        assert!(registrar(&dentro_de_arquivo, "😀").is_err());
        limpar(&alvo);
    }

    #[test]
    fn escolhas_ao_mesmo_tempo_nao_perdem_nenhum_emoji() {
        let alvo = arquivo_do_teste("simultaneo");
        let fios: Vec<_> = (0..8)
            .map(|indice| {
                let alvo = alvo.clone();
                thread::spawn(move || {
                    let emoji = char::from_u32(0x1F600 + indice).unwrap().to_string();
                    registrar(&alvo, &emoji).unwrap();
                })
            })
            .collect();
        for fio in fios {
            fio.join().unwrap();
        }
        assert_eq!(ler(&alvo).len(), 8);
        limpar(&alvo);
    }
}
