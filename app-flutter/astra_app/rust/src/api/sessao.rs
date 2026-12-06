use std::sync::{Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

use reqwest::{Client, RequestBuilder, Response, StatusCode};
use serde::de::DeserializeOwned;
use serde::Deserialize;
use serde_json::json;

use crate::cofre::Cofre;

const SERVIDOR_PADRAO: &str = "https://astra-kwzc.onrender.com";
const LIMITE_DA_REQUISICAO: Duration = Duration::from_secs(60);

#[derive(Clone, Debug, PartialEq)]
pub struct Usuario {
    pub id: String,
    pub username: String,
    pub nome_de_exibicao: String,
}

#[derive(Debug, PartialEq)]
pub enum ErroDeAcesso {
    DadosInvalidos,
    Credenciais,
    MuitasTentativas,
    SemConexao,
    Servidor,
}

struct Sessao {
    usuario: Usuario,
    acesso: String,
    renovacao: String,
}

static SESSAO: Mutex<Option<Sessao>> = Mutex::new(None);

#[derive(Deserialize)]
struct Envelope<T> {
    data: T,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct UsuarioRemoto {
    id: String,
    username: String,
    display_name: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Entrada {
    user: UsuarioRemoto,
    access_token: String,
    refresh_token: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Renovacao {
    access_token: String,
    refresh_token: String,
}

#[derive(Deserialize)]
struct Perfil {
    user: UsuarioRemoto,
}

impl From<UsuarioRemoto> for Usuario {
    fn from(remoto: UsuarioRemoto) -> Self {
        let nome_de_exibicao = remoto
            .display_name
            .filter(|nome| !nome.trim().is_empty())
            .unwrap_or_else(|| remoto.username.clone());
        Self {
            id: remoto.id,
            username: remoto.username,
            nome_de_exibicao,
        }
    }
}

pub async fn entrar(email: String, senha: String) -> Result<Usuario, ErroDeAcesso> {
    let resposta = enviar(
        cliente()
            .post(endereco("/api/auth/login"))
            .json(&json!({ "email": email, "password": senha })),
    )
    .await?;
    let entrada: Entrada = ler_dados(resposta).await?;
    let renovacao = entrada.refresh_token.clone();
    tokio::spawn(async move {
        Cofre::da_sessao().guardar(&renovacao).await;
    });
    Ok(abrir_sessao(
        entrada.user.into(),
        entrada.access_token,
        entrada.refresh_token,
    ))
}

pub async fn restaurar() -> Option<Usuario> {
    let cofre = Cofre::da_sessao();
    let guardado = cofre.ler().await?;
    let resposta = enviar(
        cliente()
            .post(endereco("/api/auth/refresh"))
            .bearer_auth(guardado),
    )
    .await
    .ok()?;
    if resposta.status() == StatusCode::UNAUTHORIZED {
        cofre.apagar().await;
        return None;
    }
    let novos: Renovacao = ler_dados(resposta).await.ok()?;
    cofre.guardar(&novos.refresh_token).await;
    let resposta = enviar(
        cliente()
            .get(endereco("/api/auth/me"))
            .bearer_auth(&novos.access_token),
    )
    .await
    .ok()?;
    let perfil: Perfil = ler_dados(resposta).await.ok()?;
    Some(abrir_sessao(
        perfil.user.into(),
        novos.access_token,
        novos.refresh_token,
    ))
}

pub async fn sair() {
    let anterior = sessao().take();
    Cofre::da_sessao().apagar().await;
    if let Some(Sessao {
        acesso, renovacao, ..
    }) = anterior
    {
        tokio::spawn(async move {
            let _ = enviar(
                cliente()
                    .post(endereco("/api/auth/logout"))
                    .bearer_auth(acesso)
                    .json(&json!({ "refreshToken": renovacao })),
            )
            .await;
        });
    }
}

#[flutter_rust_bridge::frb(sync)]
pub fn usuario_atual() -> Option<Usuario> {
    sessao().as_ref().map(|aberta| aberta.usuario.clone())
}

fn sessao() -> MutexGuard<'static, Option<Sessao>> {
    SESSAO.lock().unwrap_or_else(PoisonError::into_inner)
}

fn abrir_sessao(usuario: Usuario, acesso: String, renovacao: String) -> Usuario {
    *sessao() = Some(Sessao {
        usuario: usuario.clone(),
        acesso,
        renovacao,
    });
    usuario
}

fn cliente() -> &'static Client {
    static CLIENTE: OnceLock<Client> = OnceLock::new();
    CLIENTE.get_or_init(|| {
        Client::builder()
            .timeout(LIMITE_DA_REQUISICAO)
            .build()
            .unwrap_or_else(|_| Client::new())
    })
}

fn endereco(caminho: &str) -> String {
    let servidor = std::env::var("ASTRA_API").unwrap_or_else(|_| SERVIDOR_PADRAO.to_string());
    format!("{}{caminho}", servidor.trim_end_matches('/'))
}

async fn enviar(requisicao: RequestBuilder) -> Result<Response, ErroDeAcesso> {
    requisicao
        .send()
        .await
        .map_err(|_| ErroDeAcesso::SemConexao)
}

async fn ler_dados<T: DeserializeOwned>(resposta: Response) -> Result<T, ErroDeAcesso> {
    let status = resposta.status();
    if !status.is_success() {
        return Err(erro_do_status(status));
    }
    resposta
        .json::<Envelope<T>>()
        .await
        .map(|envelope| envelope.data)
        .map_err(|_| ErroDeAcesso::Servidor)
}

fn erro_do_status(status: StatusCode) -> ErroDeAcesso {
    match status.as_u16() {
        400 => ErroDeAcesso::DadosInvalidos,
        401 => ErroDeAcesso::Credenciais,
        429 => ErroDeAcesso::MuitasTentativas,
        _ => ErroDeAcesso::Servidor,
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn cada_status_do_login_vira_o_erro_certo() {
        let casos = [
            (400, ErroDeAcesso::DadosInvalidos),
            (401, ErroDeAcesso::Credenciais),
            (429, ErroDeAcesso::MuitasTentativas),
            (404, ErroDeAcesso::Servidor),
            (500, ErroDeAcesso::Servidor),
            (503, ErroDeAcesso::Servidor),
        ];
        for (codigo, esperado) in casos {
            let status = StatusCode::from_u16(codigo).unwrap();
            assert_eq!(erro_do_status(status), esperado, "status {codigo}");
        }
    }

    #[test]
    fn resposta_de_login_da_api_real_vira_usuario_e_tokens() {
        let corpo = r#"{"data":{"user":{"id":"u-local","email":"pessoa@exemplo.com","username":"pessoa","coordinate":"c-local","displayName":"Pessoa de Teste","avatarUrl":null,"bannerPositionY":50},"accessToken":"acesso","refreshToken":"renovacao"}}"#;
        let envelope: Envelope<Entrada> = serde_json::from_str(corpo).unwrap();
        let entrada = envelope.data;
        let usuario = Usuario::from(entrada.user);
        assert_eq!(
            usuario,
            Usuario {
                id: "u-local".into(),
                username: "pessoa".into(),
                nome_de_exibicao: "Pessoa de Teste".into(),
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

    #[test]
    fn endereco_usa_a_variavel_de_ambiente_sem_barra_sobrando() {
        let anterior = std::env::var("ASTRA_API").ok();
        std::env::set_var("ASTRA_API", "http://127.0.0.1:1234/");
        assert_eq!(
            endereco("/api/auth/login"),
            "http://127.0.0.1:1234/api/auth/login"
        );
        match anterior {
            Some(valor) => std::env::set_var("ASTRA_API", valor),
            None => std::env::remove_var("ASTRA_API"),
        }
    }
}
