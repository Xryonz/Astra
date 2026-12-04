use serde::Serialize;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Monitor {
    pub indice: u32,
    pub nome: String,
    pub largura: i32,
    pub altura: i32,
    pub principal: bool,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Janela {
    pub id: u64,
    pub nome: String,
    pub largura: i32,
    pub altura: i32,
}

pub fn listar_monitores() -> Result<Vec<Monitor>, String> {
    Err("a lista de monitores ainda não funciona neste sistema".into())
}

pub fn listar_janelas() -> Vec<Janela> {
    Vec::new()
}

pub fn miniaturas_dos_monitores(_monitores: &[u32], _pronta: impl FnMut(u32, Vec<u8>)) {}

pub fn miniaturas_das_janelas(_janelas: &[u64], _pronta: impl FnMut(u64, Vec<u8>)) {}
