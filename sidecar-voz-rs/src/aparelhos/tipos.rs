use serde::Serialize;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Sentido {
    Entrada,
    Saida,
}

impl Sentido {
    pub fn do_comando(sentido: &str) -> Self {
        if sentido == "entrada" { Self::Entrada } else { Self::Saida }
    }

    pub fn nome(self) -> &'static str {
        match self {
            Self::Entrada => "entrada",
            Self::Saida => "saida",
        }
    }
}

#[derive(Clone, Debug, Serialize)]
pub struct Aparelho {
    pub id: String,
    pub nome: String,
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn sentido_do_comando_segue_o_go() {
        assert_eq!(Sentido::do_comando("entrada"), Sentido::Entrada);
        assert_eq!(Sentido::do_comando("saida"), Sentido::Saida);
        assert_eq!(Sentido::do_comando(""), Sentido::Saida);
    }
}
