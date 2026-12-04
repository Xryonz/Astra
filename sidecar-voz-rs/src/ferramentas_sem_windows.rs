pub fn rodar_se_pedida() -> Option<i32> {
    let pedida = std::env::args().nth(1)?;
    eprintln!("ferramenta desconhecida: {pedida}");
    Some(2)
}
