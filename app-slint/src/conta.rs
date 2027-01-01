use crate::conversa::inicial;
use crate::{Dados, Entrando, Principal, Usuario as UsuarioDaTela};
use astra_nucleo::api::sessao::{self, ErroDaConta, ErroDeAcesso, Usuario};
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
    entrando.on_falta(|email, usuario, nome, senha| falta(&email, &usuario, &nome, &senha).into());
    entrando.on_so_codigo(|texto| so_codigo(&texto).into());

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
        comecar_envio(&entrando);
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
    entrando.on_criar(move |email, usuario, nome, senha| {
        let Some(tela) = fraca.upgrade() else {
            return;
        };
        let entrando = tela.global::<Entrando>();
        if entrando.get_enviando() || !falta(&email, &usuario, &nome, &senha).is_empty() {
            return;
        }
        comecar_envio(&entrando);
        let fraca = fraca.clone();
        let pedido = sessao::criar_conta(
            email.trim().to_string(),
            usuario.to_string(),
            nome.trim().to_string(),
            senha.to_string(),
        );
        tarefas.spawn(async move {
            let resposta = com_paciencia(&fraca, pedido).await;
            let _ = fraca.upgrade_in_event_loop(move |tela| {
                let entrando = tela.global::<Entrando>();
                entrando.set_enviando(false);
                match resposta {
                    Ok(usuario) => {
                        abrir(&tela, &usuario);
                        if !usuario.email_confirmado {
                            entrando.set_fase("confirmar".into());
                        }
                    }
                    Err(erro) => entrando.set_erro(explicar_conta(&erro).into()),
                }
            });
        });
    });

    let fraca = tela.as_weak();
    let tarefas = motor.handle().clone();
    entrando.on_confirmar(move |codigo| {
        let Some(tela) = fraca.upgrade() else {
            return;
        };
        let entrando = tela.global::<Entrando>();
        if entrando.get_enviando() {
            return;
        }
        comecar_envio(&entrando);
        let fraca = fraca.clone();
        let pedido = sessao::confirmar_email(codigo.to_string());
        tarefas.spawn(async move {
            let resposta = com_paciencia(&fraca, pedido).await.map(|()| true);
            let _ = fraca.upgrade_in_event_loop(move |tela| responder_ao_codigo(&tela, resposta));
        });
    });

    let fraca = tela.as_weak();
    let tarefas = motor.handle().clone();
    entrando.on_reenviar(move || {
        let Some(tela) = fraca.upgrade() else {
            return;
        };
        let entrando = tela.global::<Entrando>();
        if entrando.get_enviando() {
            return;
        }
        comecar_envio(&entrando);
        let fraca = fraca.clone();
        tarefas.spawn(async move {
            let resposta = com_paciencia(&fraca, sessao::reenviar_codigo()).await;
            let _ = fraca.upgrade_in_event_loop(move |tela| responder_ao_codigo(&tela, resposta));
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

fn comecar_envio(entrando: &Entrando) {
    entrando.set_enviando(true);
    entrando.set_erro(Default::default());
    entrando.set_recado(Default::default());
    entrando.set_aviso(Default::default());
}

fn responder_ao_codigo(tela: &Principal, resposta: Result<bool, ErroDaConta>) {
    let entrando = tela.global::<Entrando>();
    entrando.set_enviando(false);
    let na_etapa = entrando.get_fase() == "confirmar";
    let dentro = entrando.get_fase() == "dentro";
    match resposta {
        Ok(true) if na_etapa || dentro => {
            entrando.set_confirmado(true);
            entrando.set_fase("dentro".into());
        }
        Ok(false) if na_etapa => {
            entrando.set_codigo(Default::default());
            entrando.set_recado("Código reenviado.".into());
        }
        Err(erro) if na_etapa => {
            if matches!(erro, ErroDaConta::CodigoRecusado(_)) {
                entrando.set_codigo(Default::default());
            }
            entrando.set_erro(explicar_conta(&erro).into());
        }
        _ => {}
    }
}

fn abrir(tela: &Principal, usuario: &Usuario) {
    tela.set_eu(na_tela(usuario));
    let entrando = tela.global::<Entrando>();
    entrando.set_confirmado(usuario.email_confirmado);
    entrando.set_email_da_conta(usuario.email.as_str().into());
    limpar_formularios(&entrando);
    entrando.set_aviso(Default::default());
    entrando.set_fase("dentro".into());
    tela.global::<Dados>().invoke_abriu();
}

fn mostrar_entrada(tela: &Principal, aviso: &str) {
    let entrando = tela.global::<Entrando>();
    limpar_formularios(&entrando);
    entrando.set_aviso(aviso.into());
    entrando.set_fase("entrar".into());
    tela.global::<Dados>().invoke_fechou();
}

fn limpar_formularios(entrando: &Entrando) {
    entrando.set_email(Default::default());
    entrando.set_codigo(Default::default());
    entrando.set_erro(Default::default());
    entrando.set_recado(Default::default());
}

pub(crate) fn na_tela(usuario: &Usuario) -> UsuarioDaTela {
    UsuarioDaTela {
        inicial: inicial(&usuario.nome_de_exibicao).into(),
        foto: usuario.avatar.as_deref().unwrap_or_default().into(),
        nome: usuario.nome_de_exibicao.as_str().into(),
        status: format!("@{}", usuario.username).into(),
    }
}

fn valido(email: &str, senha: &str) -> bool {
    email_completo(email) && !senha.is_empty()
}

fn email_completo(email: &str) -> bool {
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
}

fn falta(email: &str, usuario: &str, nome: &str, senha: &str) -> &'static str {
    let nome = nome.trim();
    let so_permitidos = usuario
        .bytes()
        .all(|letra| letra.is_ascii_lowercase() || letra.is_ascii_digit() || letra == b'_');
    if !email_completo(email) {
        "Falta: um e-mail completo."
    } else if !so_permitidos {
        "No nome de usuário entram só letras sem acento, números e _."
    } else if !(3..=32).contains(&usuario.len()) {
        "Falta: um nome de usuário de 3 a 32 caracteres."
    } else if nome.is_empty() {
        "Falta: o nome de exibição."
    } else if nome.encode_utf16().count() > 64 {
        "O nome de exibição passa de 64 caracteres."
    } else if senha.chars().count() < 8 {
        "Falta: oito caracteres na senha."
    } else if !senha.chars().any(|letra| letra.is_ascii_uppercase()) {
        "Falta: uma letra maiúscula na senha."
    } else if !senha.chars().any(|letra| letra.is_ascii_digit()) {
        "Falta: um número na senha."
    } else {
        ""
    }
}

fn so_codigo(texto: &str) -> String {
    texto.chars().filter(char::is_ascii_digit).take(6).collect()
}

fn explicar_conta(erro: &ErroDaConta) -> String {
    match erro {
        ErroDaConta::EmailEmUso => "Este e-mail já está em uso.".into(),
        ErroDaConta::UsuarioEmUso => "Este nome de usuário já está em uso.".into(),
        ErroDaConta::CodigoRecusado(motivo) if motivo.is_empty() => "O código foi recusado.".into(),
        ErroDaConta::CodigoRecusado(motivo) => format!("{}.", motivo.trim_end_matches('.')),
        ErroDaConta::Acesso(ErroDeAcesso::DadosInvalidos) => {
            "O servidor recusou os dados. Confira os campos.".into()
        }
        ErroDaConta::Acesso(ErroDeAcesso::Recusado) => "O servidor recusou o pedido.".into(),
        ErroDaConta::Acesso(erro) => explicar(erro).into(),
    }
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

    #[test]
    fn o_cadastro_aponta_a_primeira_regra_que_falta() {
        let longo = "a".repeat(33);
        let comprido = "é".repeat(65);
        for (usuario, nome, senha, esperado) in [
            (
                "ab",
                "Nova",
                "Senha1234",
                "Falta: um nome de usuário de 3 a 32 caracteres.",
            ),
            (
                &longo,
                "Nova",
                "Senha1234",
                "Falta: um nome de usuário de 3 a 32 caracteres.",
            ),
            (
                "joão",
                "Nova",
                "Senha1234",
                "No nome de usuário entram só letras sem acento, números e _.",
            ),
            (
                "Maria",
                "Nova",
                "Senha1234",
                "No nome de usuário entram só letras sem acento, números e _.",
            ),
            ("nova", "   ", "Senha1234", "Falta: o nome de exibição."),
            (
                "nova",
                &comprido,
                "Senha1234",
                "O nome de exibição passa de 64 caracteres.",
            ),
            (
                "nova",
                "Nova",
                "Senha12",
                "Falta: oito caracteres na senha.",
            ),
            (
                "nova",
                "Nova",
                "senha1234",
                "Falta: uma letra maiúscula na senha.",
            ),
            (
                "nova",
                "Nova",
                "Ésenha1234",
                "Falta: uma letra maiúscula na senha.",
            ),
            ("nova", "Nova", "Senhasenha", "Falta: um número na senha."),
            ("nova_2", "Nova", "Senha1234", ""),
        ] {
            assert_eq!(
                falta("nova@exemplo.com", usuario, nome, senha),
                esperado,
                "{usuario} {senha}"
            );
        }
        assert_eq!(
            falta("nova", "nova", "Nova", "Senha1234"),
            "Falta: um e-mail completo."
        );
    }

    #[test]
    fn o_codigo_colado_fica_so_com_os_seis_digitos() {
        assert_eq!(so_codigo(" 123 456 789"), "123456");
        assert_eq!(so_codigo("12a"), "12");
    }
}
