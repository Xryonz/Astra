#[flutter_rust_bridge::frb(init)]
pub fn iniciar_nucleo() {
    flutter_rust_bridge::setup_default_user_utils();
}

#[flutter_rust_bridge::frb(sync)]
pub fn versao_do_aplicativo() -> String {
    env!("CARGO_PKG_VERSION").to_owned()
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn versao_tem_tres_numeros_separados_por_ponto() {
        let versao = versao_do_aplicativo();
        let partes: Vec<&str> = versao.split('.').collect();
        assert_eq!(partes.len(), 3, "{versao}");
        assert!(
            partes.iter().all(|parte| parte.parse::<u32>().is_ok()),
            "{versao}"
        );
    }
}
