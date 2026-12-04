use tokio::sync::mpsc::UnboundedSender;

pub fn vigiar(_mudou: UnboundedSender<()>) -> Result<(), String> {
    Err("a troca de aparelhos ainda não é vigiada neste sistema".into())
}
