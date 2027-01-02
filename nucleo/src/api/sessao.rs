use reqwest::{Method, Response, StatusCode};
use serde::Deserialize;
use serde_json::json;

use crate::acesso::{
    abrir_sessao, apagar_do_cofre, autenticada, enviar, guardar_no_cofre, ler_dados, pedido,
    registrar_aviso, sessao, Renovacao, Sessao,
};
use crate::api::anexos::endereco_da_imagem;
use crate::cofre::Cofre;

#[derive(Clone, Debug, PartialEq)]
pub struct Usuario {
    pub id: String,
    pub username: String,
    pub nome_de_exibicao: String,
    pub email: String,
    pub email_confirmado: bool,
    pub avatar: Option<String>,
}

#[derive(Debug, PartialEq)]
pub enum ErroDeAcesso {
    DadosInvalidos,
    Credenciais,
    MuitasTentativas,
    SemConexao,
    Servidor,
    Recusado,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct UsuarioRemoto {
    id: String,
    username: String,
    display_name: Option<String>,
    avatar_url: Option<String>,
    #[serde(default)]
    email: String,
    #[serde(default)]
    email_verified_at: Option<String>,
}

#[derive(Deserialize)]
struct Confirmacao {
    #[serde(default)]
    verified: bool,
}

#[derive(Deserialize)]
struct Motivo {
    error: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Entrada {
    user: UsuarioRemoto,
    access_token: String,
    refresh_token: String,
}

#[derive(Deserialize)]
struct Perfil {
    user: UsuarioRemoto,
}

pub(crate) fn nome_para_exibir(exibicao: Option<String>, username: &str) -> String {
    exibicao
        .filter(|nome| !nome.trim().is_empty())
        .unwrap_or_else(|| username.to_owned())
}

impl From<UsuarioRemoto> for Usuario {
    fn from(remoto: UsuarioRemoto) -> Self {
        Self {
            nome_de_exibicao: nome_para_exibir(remoto.display_name, &remoto.username),
            id: remoto.id,
            username: remoto.username,
            email: remoto.email,
            email_confirmado: remoto.email_verified_at.is_some(),
            avatar: endereco_da_imagem(remoto.avatar_url),
        }
    }
}

pub async fn entrar(email: String, senha: String) -> Result<Usuario, ErroDeAcesso> {
    let resposta = enviar(
        pedido(Method::POST, "/api/auth/login").json(&json!({ "email": email, "password": senha })),
    )
    .await?;
    abrir_entrada(resposta).await
}

#[derive(Debug, PartialEq)]
pub enum ErroDaConta {
    EmailEmUso,
    UsuarioEmUso,
    CodigoRecusado(String),
    Acesso(ErroDeAcesso),
}

impl From<ErroDeAcesso> for ErroDaConta {
    fn from(erro: ErroDeAcesso) -> Self {
        Self::Acesso(erro)
    }
}

pub async fn criar_conta(
    email: String,
    username: String,
    nome_de_exibicao: String,
    senha: String,
) -> Result<Usuario, ErroDaConta> {
    let resposta = enviar(pedido(Method::POST, "/api/auth/register").json(&json!({
        "email": email,
        "username": username,
        "displayName": nome_de_exibicao,
        "password": senha,
    })))
    .await?;
    if resposta.status() == StatusCode::CONFLICT {
        return Err(if motivo(resposta).await.contains("e-mail") {
            ErroDaConta::EmailEmUso
        } else {
            ErroDaConta::UsuarioEmUso
        });
    }
    Ok(abrir_entrada(resposta).await?)
}

pub async fn confirmar_email(codigo: String) -> Result<(), ErroDaConta> {
    let resposta = autenticada(|acesso| {
        pedido(Method::POST, "/api/auth/email/verify")
            .bearer_auth(acesso)
            .json(&json!({ "code": codigo }))
    })
    .await?;
    if resposta.status() == StatusCode::BAD_REQUEST {
        return Err(ErroDaConta::CodigoRecusado(motivo(resposta).await));
    }
    ler_dados::<Confirmacao>(resposta).await?;
    marcar_confirmado();
    Ok(())
}

pub async fn reenviar_codigo() -> Result<bool, ErroDaConta> {
    let resposta =
        autenticada(|acesso| pedido(Method::POST, "/api/auth/email/resend").bearer_auth(acesso))
            .await?;
    let reenvio: Confirmacao = ler_dados(resposta).await?;
    if reenvio.verified {
        marcar_confirmado();
    }
    Ok(reenvio.verified)
}

async fn abrir_entrada(resposta: Response) -> Result<Usuario, ErroDeAcesso> {
    let entrada: Entrada = ler_dados(resposta).await?;
    let renovacao = entrada.refresh_token.clone();
    tokio::spawn(async move {
        guardar_no_cofre(&renovacao).await;
    });
    Ok(abrir_sessao(
        entrada.user.into(),
        entrada.access_token,
        entrada.refresh_token,
    ))
}

pub(crate) async fn motivo(resposta: Response) -> String {
    resposta
        .json::<Motivo>()
        .await
        .map(|motivo| motivo.error)
        .unwrap_or_default()
}

fn marcar_confirmado() {
    if let Some(aberta) = sessao().as_mut() {
        aberta.usuario.email_confirmado = true;
    }
}

pub async fn acordar_servidor() -> bool {
    enviar(pedido(Method::GET, "/live"))
        .await
        .is_ok_and(|resposta| resposta.status().is_success())
}

pub async fn restaurar() -> Result<Option<Usuario>, ErroDeAcesso> {
    let Some(guardado) = Cofre::da_sessao().ler().await else {
        return Ok(None);
    };
    restaurar_com(&guardado).await
}

async fn restaurar_com(guardado: &str) -> Result<Option<Usuario>, ErroDeAcesso> {
    let resposta = enviar(pedido(Method::POST, "/api/auth/refresh").bearer_auth(guardado)).await?;
    if matches!(
        resposta.status(),
        StatusCode::UNAUTHORIZED | StatusCode::FORBIDDEN
    ) {
        apagar_do_cofre().await;
        return Ok(None);
    }
    let novos: Renovacao = ler_dados(resposta).await?;
    guardar_no_cofre(&novos.refresh_token).await;
    let resposta =
        enviar(pedido(Method::GET, "/api/auth/me").bearer_auth(&novos.access_token)).await?;
    let perfil: Perfil = ler_dados(resposta).await?;
    Ok(Some(abrir_sessao(
        perfil.user.into(),
        novos.access_token,
        novos.refresh_token,
    )))
}

pub async fn sair() {
    super::voz::parar_a_voz();
    let anterior = sessao().take();
    apagar_do_cofre().await;
    if let Some(Sessao {
        acesso, renovacao, ..
    }) = anterior
    {
        tokio::spawn(revogar_no_servidor(acesso, renovacao));
    }
}

async fn revogar_no_servidor(acesso: String, renovacao: String) {
    let Ok(resposta) = pedir_saida(&acesso, &renovacao).await else {
        return;
    };
    if resposta.status() != StatusCode::UNAUTHORIZED {
        return;
    }
    let Ok(resposta) =
        enviar(pedido(Method::POST, "/api/auth/refresh").bearer_auth(&renovacao)).await
    else {
        return;
    };
    let Ok(novos) = ler_dados::<Renovacao>(resposta).await else {
        return;
    };
    let _ = pedir_saida(&novos.access_token, &novos.refresh_token).await;
}

async fn pedir_saida(acesso: &str, renovacao: &str) -> Result<Response, ErroDeAcesso> {
    enviar(
        pedido(Method::POST, "/api/auth/logout")
            .bearer_auth(acesso)
            .json(&json!({ "refreshToken": renovacao })),
    )
    .await
}

pub async fn atualizar_perfil() -> Result<Usuario, ErroDeAcesso> {
    let resposta =
        autenticada(|acesso| pedido(Method::GET, "/api/auth/me").bearer_auth(acesso)).await?;
    let perfil: Perfil = ler_dados(resposta).await?;
    let usuario = Usuario::from(perfil.user);
    if let Some(aberta) = sessao().as_mut() {
        aberta.usuario = usuario.clone();
    }
    Ok(usuario)
}

pub fn usuario_atual() -> Option<Usuario> {
    sessao().as_ref().map(|aberta| aberta.usuario.clone())
}

pub fn sessao_encerrada(avisar: impl Fn() + Send + Sync + 'static) {
    registrar_aviso(avisar);
}

#[cfg(test)]
mod testes {
    use std::time::Duration;

    use super::*;
    use crate::acesso::apoio::*;
    use crate::acesso::Envelope;
    use crate::servidor_falso::{Recebido, Resposta};

    const SAIDA_FEITA: &str = r#"{"message":"Logout realizado"}"#;
    const PAUSA_DE_CONFERENCIA: Duration = Duration::from_millis(100);

    fn api_de_saida(acesso_aceito: &'static str) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/auth/logout", Some(portador)) if portador == acesso_aceito => {
                Resposta::com(200, SAIDA_FEITA)
            }
            ("/api/auth/refresh", Some("renovacao-velha")) => Resposta::com(200, RENOVADOS),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn renovacao_no_corpo(recebido: &Recebido) -> Option<String> {
        let corpo: serde_json::Value = serde_json::from_str(&recebido.corpo).ok()?;
        corpo["refreshToken"].as_str().map(str::to_string)
    }

    #[test]
    fn resposta_de_login_da_api_real_vira_usuario_e_tokens() {
        let corpo = r#"{"data":{"user":{"id":"u-local","email":"pessoa@exemplo.com","username":"pessoa","coordinate":"c-local","displayName":"Pessoa de Teste","emailVerifiedAt":"2026-01-01T00:00:00.000Z","avatarUrl":"https://lh3.googleusercontent.com/a/eu","bannerPositionY":50},"accessToken":"acesso","refreshToken":"renovacao"}}"#;
        let envelope: Envelope<Entrada> = serde_json::from_str(corpo).unwrap();
        let entrada = envelope.data;
        let usuario = Usuario::from(entrada.user);
        assert_eq!(
            usuario,
            Usuario {
                id: "u-local".into(),
                username: "pessoa".into(),
                nome_de_exibicao: "Pessoa de Teste".into(),
                email: "pessoa@exemplo.com".into(),
                email_confirmado: true,
                avatar: Some("https://lh3.googleusercontent.com/a/eu".into()),
            }
        );
        assert_eq!(entrada.access_token, "acesso");
        assert_eq!(entrada.refresh_token, "renovacao");
    }

    #[test]
    fn sem_nome_de_exibicao_vale_o_username() {
        for display_name in [None, Some("   ".to_string())] {
            let usuario = Usuario::from(UsuarioRemoto {
                id: "u".into(),
                username: "pessoa".into(),
                display_name,
                avatar_url: None,
                email: String::new(),
                email_verified_at: None,
            });
            assert_eq!(usuario.nome_de_exibicao, "pessoa");
        }
    }

    #[test]
    fn resposta_de_renovacao_e_de_perfil_tem_o_formato_da_api() {
        let renovacao = r#"{"data":{"accessToken":"a","refreshToken":"r"}}"#;
        let renovada: Envelope<Renovacao> = serde_json::from_str(renovacao).unwrap();
        assert_eq!(renovada.data.refresh_token, "r");
        let perfil = r#"{"data":{"user":{"id":"u","username":"p","displayName":null,"hasPassword":true,"effectiveStatus":"ONLINE"}}}"#;
        let lido: Envelope<Perfil> = serde_json::from_str(perfil).unwrap();
        assert_eq!(lido.data.user.username, "p");
    }

    const CONTA_NOVA: &str = r#"{"data":{"user":{"id":"n","email":"nova@exemplo.com","username":"nova","displayName":"Nova","emailVerifiedAt":null},"accessToken":"a","refreshToken":"r"}}"#;

    async fn criar_a_nova() -> Result<Usuario, ErroDaConta> {
        criar_conta(
            "nova@exemplo.com".into(),
            "nova".into(),
            "Nova".into(),
            "Senha1234".into(),
        )
        .await
    }

    #[tokio::test]
    async fn criar_conta_abre_a_sessao_ainda_sem_e_mail_confirmado() {
        let (_serie, servidor) = preparar(|_| Resposta::com(201, CONTA_NOVA)).await;
        sessao().take();
        let usuario = criar_a_nova().await.unwrap();
        assert!(!usuario.email_confirmado);
        assert_eq!(usuario.email, "nova@exemplo.com");
        assert_eq!(tokens_da_sessao(), Some(("a".into(), "r".into())));
        let corpo: serde_json::Value =
            serde_json::from_str(&servidor.recebidos()[0].corpo).unwrap();
        assert_eq!(corpo["displayName"], "Nova");
        assert_eq!(corpo["password"], "Senha1234");
    }

    #[tokio::test]
    async fn criar_conta_diz_o_que_ja_esta_em_uso() {
        for (recusa, esperado) in [
            (
                r#"{"error":"Este e-mail já está em uso"}"#,
                ErroDaConta::EmailEmUso,
            ),
            (
                r#"{"error":"Este username já está em uso"}"#,
                ErroDaConta::UsuarioEmUso,
            ),
        ] {
            let (_serie, _servidor) = preparar(move |_| Resposta::com(409, recusa)).await;
            sessao().take();
            assert_eq!(criar_a_nova().await, Err(esperado));
            assert_eq!(tokens_da_sessao(), None);
        }
    }

    #[tokio::test]
    async fn codigo_errado_devolve_o_motivo_e_o_certo_confirma() {
        let (_serie, _servidor) = preparar(|recebido| {
            if recebido.corpo.contains("111111") {
                Resposta::com(200, r#"{"data":{"verified":true}}"#)
            } else {
                Resposta::com(400, r#"{"error":"Código incorreto"}"#)
            }
        })
        .await;
        assert_eq!(
            confirmar_email("000000".into()).await,
            Err(ErroDaConta::CodigoRecusado("Código incorreto".into()))
        );
        assert!(!usuario_atual().unwrap().email_confirmado);
        assert_eq!(confirmar_email("111111".into()).await, Ok(()));
        assert!(usuario_atual().unwrap().email_confirmado);
    }

    #[tokio::test]
    async fn reenviar_o_codigo_diz_se_a_conta_ja_estava_confirmada() {
        for (corpo, confirmada) in [
            (r#"{"data":{"sent":true}}"#, false),
            (r#"{"data":{"verified":true}}"#, true),
        ] {
            let (_serie, _servidor) = preparar(move |_| Resposta::com(200, corpo)).await;
            assert_eq!(reenviar_codigo().await, Ok(confirmada));
            assert_eq!(usuario_atual().unwrap().email_confirmado, confirmada);
        }
    }

    #[tokio::test]
    async fn acordar_servidor_diz_se_houve_resposta() {
        let (_serie, servidor) = preparar(|_| Resposta::com(200, "{}")).await;
        assert!(acordar_servidor().await);
        assert_eq!(servidor.quantos("GET", "/live"), 1);
        std::env::set_var("ASTRA_API", "http://127.0.0.1:9");
        assert!(!acordar_servidor().await);
    }

    #[tokio::test]
    async fn restaurar_com_token_aceito_abre_a_sessao_com_o_token_novo() {
        let (_serie, _servidor) = preparar(api_que_aceita_so_o_acesso_novo).await;
        sessao().take();
        let usuario = restaurar_com("renovacao-velha").await.unwrap().unwrap();
        assert_eq!(usuario.nome_de_exibicao, "Pessoa Nova");
        assert_eq!(
            tokens_da_sessao(),
            Some(("novo".into(), "renovacao-nova".into()))
        );
    }

    #[tokio::test]
    async fn restaurar_com_token_recusado_nao_tem_sessao() {
        for codigo in [401, 403] {
            let (_serie, _servidor) = preparar(api_que_recusa_a_renovacao(codigo)).await;
            sessao().take();
            assert_eq!(restaurar_com("qualquer").await, Ok(None), "status {codigo}");
            assert_eq!(tokens_da_sessao(), None);
        }
    }

    #[tokio::test]
    async fn restaurar_com_servidor_fora_do_ar_nao_perde_a_sessao_guardada() {
        let (_serie, _servidor) = preparar(api_que_recusa_a_renovacao(503)).await;
        sessao().take();
        assert_eq!(restaurar_com("qualquer").await, Err(ErroDeAcesso::Servidor));
        std::env::set_var("ASTRA_API", "http://127.0.0.1:9");
        assert_eq!(
            restaurar_com("qualquer").await,
            Err(ErroDeAcesso::SemConexao)
        );
        assert_eq!(tokens_da_sessao(), None);
    }

    #[tokio::test]
    async fn sair_com_acesso_vencido_renova_e_revoga_o_token_novo() {
        let (_serie, servidor) = preparar(api_de_saida("novo")).await;
        sair().await;
        assert_eq!(usuario_atual(), None);
        esperar_ate(|| servidor.quantos("POST", "/api/auth/logout") == 2).await;
        let recebidos = servidor.recebidos();
        let portadores: Vec<_> = recebidos.iter().map(Recebido::portador).collect();
        assert_eq!(
            portadores,
            [Some("velho"), Some("renovacao-velha"), Some("novo")]
        );
        assert_eq!(
            renovacao_no_corpo(&recebidos[0]).as_deref(),
            Some("renovacao-velha")
        );
        assert_eq!(
            renovacao_no_corpo(&recebidos[2]).as_deref(),
            Some("renovacao-nova")
        );
    }

    #[tokio::test]
    async fn sair_com_acesso_valido_manda_um_logout_so() {
        let (_serie, servidor) = preparar(api_de_saida("velho")).await;
        sair().await;
        esperar_ate(|| servidor.quantos("POST", "/api/auth/logout") == 1).await;
        tokio::time::sleep(PAUSA_DE_CONFERENCIA).await;
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn sair_com_renovacao_recusada_nao_insiste() {
        let (_serie, servidor) = preparar(api_que_recusa_a_renovacao(401)).await;
        sair().await;
        esperar_ate(|| servidor.quantos("POST", "/api/auth/refresh") == 1).await;
        tokio::time::sleep(PAUSA_DE_CONFERENCIA).await;
        assert_eq!(servidor.quantos("POST", "/api/auth/logout"), 1);
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }
}
