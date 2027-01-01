use std::sync::{Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

use reqwest::{Client, Method, RequestBuilder, Response, StatusCode, Url};
use serde::de::DeserializeOwned;
use serde::Deserialize;

use crate::aparelho;
use crate::api::sessao::{ErroDeAcesso, Usuario};
#[cfg(not(test))]
use crate::cofre::Cofre;
use crate::destino;

const SERVIDOR_PADRAO: &str = "https://astra-kwzc.onrender.com";
const LIMITE_DA_REQUISICAO: Duration = Duration::from_secs(60);

pub(crate) struct Sessao {
    pub(crate) usuario: Usuario,
    pub(crate) acesso: String,
    pub(crate) renovacao: String,
}

static SESSAO: Mutex<Option<Sessao>> = Mutex::new(None);
static RENOVACAO: tokio::sync::Mutex<()> = tokio::sync::Mutex::const_new(());
static AVISO_DE_ENCERRAMENTO: Mutex<Option<Box<dyn Fn() + Send>>> = Mutex::new(None);

#[derive(Deserialize)]
pub(crate) struct Envelope<T> {
    pub(crate) data: T,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct Renovacao {
    pub(crate) access_token: String,
    pub(crate) refresh_token: String,
}

pub(crate) fn sessao() -> MutexGuard<'static, Option<Sessao>> {
    SESSAO.lock().unwrap_or_else(PoisonError::into_inner)
}

pub(crate) fn abrir_sessao(usuario: Usuario, acesso: String, renovacao: String) -> Usuario {
    *sessao() = Some(Sessao {
        usuario: usuario.clone(),
        acesso,
        renovacao,
    });
    usuario
}

pub(crate) fn acesso_atual() -> Option<String> {
    sessao().as_ref().map(|aberta| aberta.acesso.clone())
}

pub(crate) fn registrar_aviso(aviso: impl Fn() + Send + 'static) {
    *AVISO_DE_ENCERRAMENTO
        .lock()
        .unwrap_or_else(PoisonError::into_inner) = Some(Box::new(aviso));
}

fn avisar_encerramento() {
    let registrado = AVISO_DE_ENCERRAMENTO
        .lock()
        .unwrap_or_else(PoisonError::into_inner);
    if let Some(aviso) = registrado.as_ref() {
        aviso();
    }
}

async fn encerrar() {
    sessao().take();
    avisar_encerramento();
    apagar_do_cofre().await;
}

pub(crate) async fn autenticada(
    montar: impl Fn(&str) -> RequestBuilder,
) -> Result<Response, ErroDeAcesso> {
    let usado = acesso_atual().ok_or(ErroDeAcesso::Credenciais)?;
    let resposta = enviar(montar(&usado)).await?;
    if resposta.status() != StatusCode::UNAUTHORIZED {
        return Ok(resposta);
    }
    let renovado = renovar(&usado).await?;
    enviar(montar(&renovado)).await
}

pub(crate) async fn renovar(recusado: &str) -> Result<String, ErroDeAcesso> {
    let _vez = RENOVACAO.lock().await;
    let (acesso, renovacao) = {
        let guarda = sessao();
        let aberta = guarda.as_ref().ok_or(ErroDeAcesso::Credenciais)?;
        (aberta.acesso.clone(), aberta.renovacao.clone())
    };
    if acesso != recusado {
        return Ok(acesso);
    }
    let resposta = enviar(pedido(Method::POST, "/api/auth/refresh").bearer_auth(renovacao)).await?;
    if matches!(
        resposta.status(),
        StatusCode::UNAUTHORIZED | StatusCode::FORBIDDEN
    ) {
        encerrar().await;
        return Err(ErroDeAcesso::Credenciais);
    }
    let novos: Renovacao = ler_dados(resposta).await?;
    {
        let mut guarda = sessao();
        let aberta = guarda.as_mut().ok_or(ErroDeAcesso::Credenciais)?;
        aberta.acesso.clone_from(&novos.access_token);
        aberta.renovacao.clone_from(&novos.refresh_token);
    }
    guardar_no_cofre(&novos.refresh_token).await;
    Ok(novos.access_token)
}

#[cfg(not(test))]
pub(crate) async fn guardar_no_cofre(renovacao: &str) {
    let cofre = Cofre::da_sessao();
    if !cofre.guardar(renovacao).await {
        cofre.apagar().await;
    }
}

#[cfg(test)]
pub(crate) async fn guardar_no_cofre(_renovacao: &str) {}

#[cfg(not(test))]
pub(crate) async fn apagar_do_cofre() {
    Cofre::da_sessao().apagar().await;
}

#[cfg(test)]
pub(crate) async fn apagar_do_cofre() {}

fn cliente() -> &'static Client {
    static CLIENTE: OnceLock<Client> = OnceLock::new();
    CLIENTE.get_or_init(|| {
        Client::builder()
            .timeout(LIMITE_DA_REQUISICAO)
            .build()
            .unwrap_or_else(|_| Client::new())
    })
}

pub(crate) fn endereco(caminho: &str) -> String {
    let servidor = std::env::var("ASTRA_API").unwrap_or_else(|_| SERVIDOR_PADRAO.to_string());
    format!("{}{caminho}", servidor.trim_end_matches('/'))
}

pub(crate) fn pedido(metodo: Method, caminho: &str) -> RequestBuilder {
    cliente()
        .request(metodo, endereco(caminho))
        .header("x-device-id", aparelho::identificador())
}

pub(crate) fn pedido_sem_identidade(endereco_dele: &str) -> Option<RequestBuilder> {
    let url = Url::parse(endereco_dele).ok()?;
    if Url::parse(&endereco("")).is_ok_and(|api| api.origin() == url.origin()) {
        return Some(cliente().get(url));
    }
    destino::cliente_externo(LIMITE_DA_REQUISICAO)
        .filter(|_| destino::externo(&url))
        .map(|externo| externo.get(url))
}

pub(crate) async fn enviar(requisicao: RequestBuilder) -> Result<Response, ErroDeAcesso> {
    requisicao
        .send()
        .await
        .map_err(|_| ErroDeAcesso::SemConexao)
}

pub(crate) async fn ler_dados<T: DeserializeOwned>(resposta: Response) -> Result<T, ErroDeAcesso> {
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

pub(crate) fn erro_do_status(status: StatusCode) -> ErroDeAcesso {
    match status.as_u16() {
        400 => ErroDeAcesso::DadosInvalidos,
        401 => ErroDeAcesso::Credenciais,
        429 => ErroDeAcesso::MuitasTentativas,
        _ => ErroDeAcesso::Servidor,
    }
}

pub(crate) fn identificador_valido(texto: &str) -> bool {
    !texto.is_empty()
        && texto
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

#[cfg(test)]
pub(crate) mod apoio {
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::sync::Arc;

    use super::*;
    use crate::servidor_falso::{Recebido, Resposta, ServidorFalso};

    pub(crate) static SERIE: tokio::sync::Mutex<()> = tokio::sync::Mutex::const_new(());

    pub(crate) const PERFIL: &str =
        r#"{"data":{"user":{"id":"u","username":"pessoa","displayName":"Pessoa Nova"}}}"#;
    pub(crate) const RENOVADOS: &str =
        r#"{"data":{"accessToken":"novo","refreshToken":"renovacao-nova"}}"#;
    pub(crate) const RECUSADO: &str = r#"{"error":"recusado"}"#;

    pub(crate) const ATRASO_DA_RENOVACAO: Duration = Duration::from_millis(150);

    pub(crate) const ESPERA_ENTRE_CONFERENCIAS: Duration = Duration::from_millis(20);
    pub(crate) const CONFERENCIAS_ATE_DESISTIR: u32 = 100;

    pub(crate) async fn esperar_ate(condicao: impl Fn() -> bool) {
        for _ in 0..CONFERENCIAS_ATE_DESISTIR {
            if condicao() {
                return;
            }
            tokio::time::sleep(ESPERA_ENTRE_CONFERENCIAS).await;
        }
    }

    pub(crate) fn api_que_aceita_so_o_acesso_novo(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", "/api/auth/me", Some("novo")) => Resposta::com(200, PERFIL),
            ("POST", "/api/auth/refresh", Some("renovacao-velha")) => {
                Resposta::com(200, RENOVADOS).depois_de(ATRASO_DA_RENOVACAO)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    pub(crate) fn api_que_recusa_a_renovacao(status: u16) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| match recebido.caminho.as_str() {
            "/api/auth/refresh" => Resposta::com(status, RECUSADO),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    pub(crate) async fn preparar(
        rotas: impl Fn(&Recebido) -> Resposta + Send + Sync + 'static,
    ) -> (tokio::sync::MutexGuard<'static, ()>, ServidorFalso) {
        let serie = SERIE.lock().await;
        let servidor = ServidorFalso::iniciar(rotas).await;
        std::env::set_var("ASTRA_API", &servidor.endereco);
        abrir_sessao(
            Usuario {
                id: "u".into(),
                username: "pessoa".into(),
                nome_de_exibicao: "Pessoa".into(),
                email: "pessoa@exemplo.com".into(),
                email_confirmado: false,
                avatar: None,
            },
            "velho".into(),
            "renovacao-velha".into(),
        );
        *AVISO_DE_ENCERRAMENTO
            .lock()
            .unwrap_or_else(PoisonError::into_inner) = None;
        (serie, servidor)
    }

    pub(crate) fn contar_avisos() -> Arc<AtomicUsize> {
        let avisos = Arc::new(AtomicUsize::new(0));
        let contagem = Arc::clone(&avisos);
        registrar_aviso(move || {
            contagem.fetch_add(1, Ordering::SeqCst);
        });
        avisos
    }

    pub(crate) fn tokens_da_sessao() -> Option<(String, String)> {
        sessao()
            .as_ref()
            .map(|aberta| (aberta.acesso.clone(), aberta.renovacao.clone()))
    }
}

#[cfg(test)]
mod testes {
    use std::sync::atomic::Ordering;

    use super::apoio::*;
    use super::*;
    use crate::api::sessao::{atualizar_perfil, usuario_atual};
    use crate::servidor_falso::{Recebido, Resposta};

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

    #[tokio::test]
    async fn endereco_usa_a_variavel_de_ambiente_sem_barra_sobrando() {
        let _serie = SERIE.lock().await;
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

    #[tokio::test]
    async fn acesso_vencido_renova_uma_vez_e_repete_o_pedido_com_o_aparelho_em_todos() {
        let (_serie, servidor) = preparar(api_que_aceita_so_o_acesso_novo).await;
        let usuario = atualizar_perfil().await.unwrap();
        assert_eq!(usuario.nome_de_exibicao, "Pessoa Nova");
        assert_eq!(usuario_atual(), Some(usuario));
        assert_eq!(
            tokens_da_sessao(),
            Some(("novo".into(), "renovacao-nova".into()))
        );
        let recebidos = servidor.recebidos();
        let portadores: Vec<_> = recebidos.iter().map(Recebido::portador).collect();
        assert_eq!(
            portadores,
            [Some("velho"), Some("renovacao-velha"), Some("novo")]
        );
        for recebido in &recebidos {
            assert_eq!(
                recebido.cabecalhos.get("x-device-id").map(String::as_str),
                Some(aparelho::identificador()),
                "{} {}",
                recebido.metodo,
                recebido.caminho
            );
        }
    }

    #[tokio::test]
    async fn pedidos_ao_mesmo_tempo_com_acesso_vencido_renovam_uma_so_vez() {
        let (_serie, servidor) = preparar(api_que_aceita_so_o_acesso_novo).await;
        let tarefas: Vec<_> = (0..5).map(|_| tokio::spawn(atualizar_perfil())).collect();
        for tarefa in tarefas {
            assert!(tarefa.await.unwrap().is_ok());
        }
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn renovacao_recusada_encerra_a_sessao_e_avisa_uma_vez() {
        for status in [401, 403] {
            let (_serie, servidor) = preparar(api_que_recusa_a_renovacao(status)).await;
            let avisos = contar_avisos();
            assert_eq!(atualizar_perfil().await, Err(ErroDeAcesso::Credenciais));
            assert_eq!(usuario_atual(), None, "status {status}");
            assert_eq!(avisos.load(Ordering::SeqCst), 1, "status {status}");
            assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
        }
    }

    #[tokio::test]
    async fn renovacao_com_erro_do_servidor_mantem_a_sessao_e_nao_avisa() {
        let (_serie, _servidor) = preparar(api_que_recusa_a_renovacao(500)).await;
        let avisos = contar_avisos();
        assert_eq!(atualizar_perfil().await, Err(ErroDeAcesso::Servidor));
        assert_eq!(
            tokens_da_sessao(),
            Some(("velho".into(), "renovacao-velha".into()))
        );
        assert_eq!(avisos.load(Ordering::SeqCst), 0);
    }

    #[tokio::test]
    async fn renovacao_sem_conexao_mantem_a_sessao_e_nao_avisa() {
        let (_serie, _servidor) = preparar(api_que_aceita_so_o_acesso_novo).await;
        std::env::set_var("ASTRA_API", "http://127.0.0.1:1");
        let avisos = contar_avisos();
        assert_eq!(renovar("velho").await, Err(ErroDeAcesso::SemConexao));
        assert!(usuario_atual().is_some());
        assert_eq!(avisos.load(Ordering::SeqCst), 0);
    }

    #[tokio::test]
    async fn segundo_401_depois_de_renovar_nao_renova_de_novo_nem_derruba_a_sessao() {
        let (_serie, servidor) = preparar(|recebido| match recebido.caminho.as_str() {
            "/api/auth/refresh" => Resposta::com(200, RENOVADOS),
            _ => Resposta::com(401, RECUSADO),
        })
        .await;
        let avisos = contar_avisos();
        assert_eq!(atualizar_perfil().await, Err(ErroDeAcesso::Credenciais));
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
        assert_eq!(servidor.quantos("GET", "/api/auth/me"), 2);
        assert_eq!(
            tokens_da_sessao(),
            Some(("novo".into(), "renovacao-nova".into()))
        );
        assert_eq!(avisos.load(Ordering::SeqCst), 0);
    }

    #[tokio::test]
    async fn erro_que_nao_e_401_nao_renova() {
        let (_serie, servidor) = preparar(|_| Resposta::com(500, RECUSADO)).await;
        assert_eq!(atualizar_perfil().await, Err(ErroDeAcesso::Servidor));
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert_eq!(servidor.quantos("GET", "/api/auth/me"), 1);
    }

    #[tokio::test]
    async fn sem_sessao_nem_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_que_aceita_so_o_acesso_novo).await;
        sessao().take();
        assert_eq!(atualizar_perfil().await, Err(ErroDeAcesso::Credenciais));
        assert!(servidor.recebidos().is_empty());
    }
}
