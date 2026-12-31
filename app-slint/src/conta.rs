use crate::{Entrando, Principal, Usuario as UsuarioDaTela};
use astra_nucleo::api::sessao::{self, ErroDeAcesso, Usuario};
use slint::{ComponentHandle, RenderingState, Weak};
use std::future::Future;
use std::sync::Arc;
use std::time::Duration;
use tokio::runtime::{Builder, Runtime};
use tokio::sync::Notify;
use tokio::time::sleep;

const PACIENCIA: Duration = Duration::from_secs(2);
const NOVA_TENTATIVA: Duration = Duration::from_secs(5);
const SESSAO_TERMINADA: &str = "Sua sessão terminou. Entre de novo.";

pub fn mostrar_exemplo(tela: &Principal) {
    tela.global::<Entrando>().set_fase("dentro".into());
}

fn avisar_no_primeiro_quadro(tela: &Principal) {
    let fraca = tela.as_weak();
    let mut avisado = false;
    let ligado = tela.window().set_rendering_notifier(move |estado, _| {
        if !avisado && matches!(estado, RenderingState::AfterRendering) {
            avisado = true;
            let _ = fraca.upgrade_in_event_loop(exibir);
        }
    });
    if ligado.is_err() {
        exibir(tela.clone_strong());
    }
}

fn exibir(tela: Principal) {
    tela.global::<Entrando>().set_exibida(true);
}

pub fn ligar(tela: &Principal) -> std::io::Result<Runtime> {
    let motor = Builder::new_multi_thread()
        .worker_threads(1)
        .enable_all()
        .build()?;
    avisar_no_primeiro_quadro(tela);
    let entrando = tela.global::<Entrando>();
    entrando.on_valido(|email, senha| valido(&email, &senha));

    let tentar_agora = Arc::new(Notify::new());
    let pedido_de_tentativa = tentar_agora.clone();
    entrando.on_tentar(move || pedido_de_tentativa.notify_one());

    let fraca = tela.as_weak();
    let tarefas = motor.handle().clone();
    entrando.on_entrar(move |email, senha| {
        let Some(tela) = fraca.upgrade() else {
            return;
        };
        let entrando = tela.global::<Entrando>();
        if entrando.get_enviando() || !valido(&email, &senha) {
            return;
        }
        entrando.set_enviando(true);
        entrando.set_erro(Default::default());
        entrando.set_aviso(Default::default());
        let fraca = fraca.clone();
        let (email, senha) = (email.trim().to_string(), senha.to_string());
        tarefas.spawn(async move {
            let resposta = com_paciencia(&fraca, sessao::entrar(email, senha)).await;
            let _ = fraca.upgrade_in_event_loop(move |tela| {
                let entrando = tela.global::<Entrando>();
                entrando.set_enviando(false);
                match resposta {
                    Ok(usuario) => abrir(&tela, &usuario),
                    Err(erro) => entrando.set_erro(explicar(&erro).into()),
                }
            });
        });
    });

    let fraca = tela.as_weak();
    let tarefas = motor.handle().clone();
    tela.on_sair(move || {
        tarefas.spawn(sessao::sair());
        if let Some(tela) = fraca.upgrade() {
            mostrar_entrada(&tela, "");
        }
    });

    let fraca = tela.as_weak();
    sessao::sessao_encerrada(move || {
        let _ = fraca.upgrade_in_event_loop(|tela| mostrar_entrada(&tela, SESSAO_TERMINADA));
    });

    motor.spawn(restaurar(tela.as_weak(), tentar_agora));
    Ok(motor)
}

async fn restaurar(tela: Weak<Principal>, tentar_agora: Arc<Notify>) {
    loop {
        match com_paciencia(&tela, sessao::restaurar()).await {
            Ok(Some(usuario)) => {
                let _ = tela.upgrade_in_event_loop(move |tela| abrir(&tela, &usuario));
                return;
            }
            Ok(None) => {
                let _ = tela.upgrade_in_event_loop(|tela| mostrar_entrada(&tela, ""));
                com_paciencia(&tela, sessao::acordar_servidor()).await;
                return;
            }
            Err(erro) => {
                let _ = tela.upgrade_in_event_loop(move |tela| {
                    let entrando = tela.global::<Entrando>();
                    entrando.set_aviso(explicar(&erro).into());
                    entrando.set_fase("sem-conexao".into());
                });
                tokio::select! {
                    () = sleep(NOVA_TENTATIVA) => {}
                    () = tentar_agora.notified() => {}
                }
            }
        }
    }
}

async fn com_paciencia<T>(tela: &Weak<Principal>, pedido: impl Future<Output = T>) -> T {
    tokio::pin!(pedido);
    tokio::select! {
        resposta = &mut pedido => return resposta,
        () = sleep(PACIENCIA) => marcar_demora(tela, true),
    }
    let resposta = pedido.await;
    marcar_demora(tela, false);
    resposta
}

fn marcar_demora(tela: &Weak<Principal>, demorando: bool) {
    let _ =
        tela.upgrade_in_event_loop(move |tela| tela.global::<Entrando>().set_demorando(demorando));
}

fn abrir(tela: &Principal, usuario: &Usuario) {
    tela.set_eu(na_tela(usuario));
    let entrando = tela.global::<Entrando>();
    entrando.set_erro(Default::default());
    entrando.set_aviso(Default::default());
    entrando.set_fase("dentro".into());
}

fn mostrar_entrada(tela: &Principal, aviso: &str) {
    let entrando = tela.global::<Entrando>();
    entrando.set_erro(Default::default());
    entrando.set_aviso(aviso.into());
    entrando.set_fase("entrar".into());
}

fn na_tela(usuario: &Usuario) -> UsuarioDaTela {
    let inicial = usuario
        .nome_de_exibicao
        .chars()
        .next()
        .map(|letra| letra.to_uppercase().to_string())
        .unwrap_or_default();
    UsuarioDaTela {
        inicial: inicial.into(),
        nome: usuario.nome_de_exibicao.as_str().into(),
        status: format!("@{}", usuario.username).into(),
    }
}

fn valido(email: &str, senha: &str) -> bool {
    let email = email.trim();
    let Some((pessoa, dominio)) = email.split_once('@') else {
        return false;
    };
    !pessoa.is_empty()
        && !email.contains(' ')
        && !dominio.contains('@')
        && dominio.contains('.')
        && !dominio.starts_with('.')
        && !dominio.ends_with('.')
        && !senha.is_empty()
}

fn explicar(erro: &ErroDeAcesso) -> &'static str {
    match erro {
        ErroDeAcesso::Credenciais => "E-mail ou senha incorretos.",
        ErroDeAcesso::DadosInvalidos => "Confira o e-mail e a senha.",
        ErroDeAcesso::MuitasTentativas => {
            "Muitas tentativas. Espere alguns minutos antes de tentar de novo."
        }
        ErroDeAcesso::SemConexao => "Sem conexão. Confira a internet e tente de novo.",
        ErroDeAcesso::Servidor => "O servidor falhou ao responder. Tente de novo em instantes.",
        ErroDeAcesso::Recusado => "O servidor recusou a entrada.",
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn so_libera_o_botao_com_email_completo_e_senha() {
        assert!(valido(" pessoa@exemplo.com ", "x"));
        for (email, senha) in [
            ("pessoa@exemplo.com", ""),
            ("pessoa", "x"),
            ("@exemplo.com", "x"),
            ("pessoa@exemplo", "x"),
            ("pessoa@.com", "x"),
            ("pes soa@exemplo.com", "x"),
            ("a@b@exemplo.com", "x"),
        ] {
            assert!(!valido(email, senha), "{email}");
        }
    }
}
