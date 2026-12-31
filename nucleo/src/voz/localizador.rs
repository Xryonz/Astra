use std::ffi::OsString;
use std::path::{Path, PathBuf};

use super::chamada::{Eventos, Fabrica};
use super::motor::{Motor, Politica};
use super::processo::ProcessoDoMotor;

const NOME_DO_MOTOR: &str = if cfg!(windows) {
    "astra-voz.exe"
} else {
    "astra-voz"
};

fn escolher(
    indicado: Option<OsString>,
    pasta_do_aplicativo: Option<&Path>,
    nome: &str,
) -> Option<PathBuf> {
    let indicado = indicado
        .map(PathBuf::from)
        .filter(|caminho| caminho.is_file());
    indicado.or_else(|| {
        pasta_do_aplicativo
            .map(|pasta| pasta.join(nome))
            .filter(|caminho| caminho.is_file())
    })
}

fn caminho_do_motor() -> Option<PathBuf> {
    let executavel = std::env::current_exe().ok();
    escolher(
        std::env::var_os("ASTRA_VOZ"),
        executavel.as_deref().and_then(Path::parent),
        NOME_DO_MOTOR,
    )
}

pub(crate) struct FabricaDoSidecar;

impl Fabrica for FabricaDoSidecar {
    fn ligar(&mut self) -> Result<(Motor, Eventos), String> {
        let caminho = caminho_do_motor().ok_or("motor de voz não encontrado")?;
        Ok(Motor::ligar(
            ProcessoDoMotor::novo(caminho),
            Politica::default(),
        ))
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    const PASTA_DO_PROJETO: &str = env!("CARGO_MANIFEST_DIR");
    const ARQUIVO_QUE_EXISTE: &str = "Cargo.toml";

    fn do_projeto(nome: &str) -> PathBuf {
        Path::new(PASTA_DO_PROJETO).join(nome)
    }

    #[test]
    fn caminho_indicado_que_existe_vence_o_da_pasta_do_aplicativo() {
        let indicado = do_projeto(ARQUIVO_QUE_EXISTE).into_os_string();
        let pasta = Path::new(PASTA_DO_PROJETO).join("src");
        assert_eq!(
            escolher(Some(indicado), Some(&pasta), "mod.rs"),
            Some(do_projeto(ARQUIVO_QUE_EXISTE))
        );
    }

    #[test]
    fn caminho_indicado_que_nao_existe_cai_para_a_pasta_do_aplicativo() {
        let indicado = do_projeto("nao-existe").into_os_string();
        assert_eq!(
            escolher(
                Some(indicado),
                Some(Path::new(PASTA_DO_PROJETO)),
                ARQUIVO_QUE_EXISTE
            ),
            Some(do_projeto(ARQUIVO_QUE_EXISTE))
        );
    }

    #[test]
    fn sem_indicacao_e_sem_arquivo_ao_lado_nao_ha_motor() {
        assert_eq!(
            escolher(
                None,
                Some(Path::new(PASTA_DO_PROJETO)),
                "astra-voz-que-nao-existe"
            ),
            None
        );
        assert_eq!(escolher(None, None, ARQUIVO_QUE_EXISTE), None);
    }
}
