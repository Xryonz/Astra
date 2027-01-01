const PADRAO: &str = "Padrão do sistema";
const SEM_O_ESCOLHIDO: &str = "(indisponível: a chamada usa o padrão do sistema)";

pub struct Opcoes {
    pub valores: Vec<String>,
    pub rotulos: Vec<String>,
    pub escolhida: usize,
}

pub fn montar(nomes: &[String], escolhido: &str) -> Opcoes {
    let disponivel = escolhido.is_empty()
        || nomes
            .iter()
            .filter(|nome| nome.as_str() == escolhido)
            .count()
            == 1;
    let mut valores = vec![String::new()];
    let mut rotulos = vec![PADRAO.to_owned()];
    for nome in nomes {
        if !valores.contains(nome) && (disponivel || nome != escolhido) {
            valores.push(nome.clone());
            rotulos.push(nome.clone());
        }
    }
    if !disponivel {
        valores.push(escolhido.to_owned());
        rotulos.push(format!("{escolhido} {SEM_O_ESCOLHIDO}"));
    }
    let escolhida = valores
        .iter()
        .position(|valor| valor == escolhido)
        .unwrap_or_default();
    Opcoes {
        valores,
        rotulos,
        escolhida,
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    fn nomes(lista: &[&str]) -> Vec<String> {
        lista.iter().map(|nome| (*nome).to_owned()).collect()
    }

    #[test]
    fn sem_escolha_o_padrao_vem_marcado_e_nome_repetido_aparece_uma_vez() {
        let opcoes = montar(&nomes(&["Fone", "Caixa", "Caixa"]), "");
        assert_eq!(opcoes.rotulos, ["Padrão do sistema", "Fone", "Caixa"]);
        assert_eq!(opcoes.escolhida, 0);
    }

    #[test]
    fn o_escolhido_presente_vem_marcado() {
        let opcoes = montar(&nomes(&["Fone", "Caixa"]), "Caixa");
        assert_eq!(opcoes.valores, ["", "Fone", "Caixa"]);
        assert_eq!(opcoes.escolhida, 2);
    }

    #[test]
    fn o_escolhido_ausente_ou_ambiguo_vai_para_o_fim_com_o_aviso() {
        for lidos in [&["Fone"][..], &["Fone", "Caixa", "Caixa"]] {
            let opcoes = montar(&nomes(lidos), "Caixa");
            assert_eq!(opcoes.valores, ["", "Fone", "Caixa"]);
            assert_eq!(opcoes.rotulos[2], format!("Caixa {SEM_O_ESCOLHIDO}"));
            assert_eq!(opcoes.escolhida, 2);
        }
    }
}
