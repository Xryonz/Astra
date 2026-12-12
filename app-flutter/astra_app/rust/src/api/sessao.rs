use reqwest::{Method, Response, StatusCode};
use serde::Deserialize;
use serde_json::json;

use crate::acesso::{
    abrir_sessao, apagar_do_cofre, autenticada, enviar, guardar_no_cofre, ler_dados, pedido,
    registrar_aviso, sessao, Renovacao, Sessao,
};
use crate::cofre::Cofre;
use crate::frb_generated::StreamSink;

#[derive(Clone, Debug, PartialEq)]
pub struct Usuario {
    pub id: String,
    pub username: String,
    pub nome_de_exibicao: String,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Canal {
    pub id: String,
    pub nome: String,
    pub voz: bool,
}

#[derive(Clone, Debug, PartialEq)]
pub struct GrupoDeCanais {
    pub categoria: Option<String>,
    pub canais: Vec<Canal>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Constelacao {
    pub id: String,
    pub nome: String,
    pub membros: u32,
    pub online: u32,
    pub grupos: Vec<GrupoDeCanais>,
}

#[derive(Debug, PartialEq)]
pub enum ErroDeAcesso {
    DadosInvalidos,
    Credenciais,
    MuitasTentativas,
    SemConexao,
    Servidor,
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
struct Perfil {
    user: UsuarioRemoto,
}

#[derive(Deserialize)]
struct ContagemRemota {
    members: u32,
    online: u32,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CanalRemoto {
    id: String,
    name: String,
    #[serde(rename = "type")]
    tipo: String,
    category_id: Option<String>,
    position: i32,
}

#[derive(Deserialize)]
struct CategoriaRemota {
    id: String,
    name: String,
    position: i32,
}

#[derive(Deserialize)]
struct ConstelacaoRemota {
    id: String,
    name: String,
    #[serde(rename = "_count")]
    contagem: ContagemRemota,
    channels: Vec<CanalRemoto>,
    categories: Vec<CategoriaRemota>,
}

impl From<ConstelacaoRemota> for Constelacao {
    fn from(remota: ConstelacaoRemota) -> Self {
        Self {
            id: remota.id,
            nome: remota.name,
            membros: remota.contagem.members,
            online: remota.contagem.online,
            grupos: agrupar(remota.channels, remota.categories),
        }
    }
}

fn agrupar(
    mut canais: Vec<CanalRemoto>,
    mut categorias: Vec<CategoriaRemota>,
) -> Vec<GrupoDeCanais> {
    categorias.sort_by_key(|categoria| categoria.position);
    canais.sort_by_key(|canal| canal.position);
    let mut grupos = vec![GrupoDeCanais {
        categoria: None,
        canais: vec![],
    }];
    grupos.extend(categorias.iter().map(|categoria| GrupoDeCanais {
        categoria: Some(categoria.name.clone()),
        canais: vec![],
    }));
    for canal in canais {
        let grupo = categorias
            .iter()
            .position(|categoria| Some(&categoria.id) == canal.category_id.as_ref())
            .map_or(0, |posicao| posicao + 1);
        grupos[grupo].canais.push(Canal {
            id: canal.id,
            nome: canal.name,
            voz: canal.tipo == "VOICE",
        });
    }
    if grupos[0].canais.is_empty() {
        grupos.remove(0);
    }
    grupos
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
        }
    }
}

pub async fn entrar(email: String, senha: String) -> Result<Usuario, ErroDeAcesso> {
    let resposta = enviar(
        pedido(Method::POST, "/api/auth/login").json(&json!({ "email": email, "password": senha })),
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
    let guardado = Cofre::da_sessao().ler().await?;
    let resposta = enviar(pedido(Method::POST, "/api/auth/refresh").bearer_auth(guardado))
        .await
        .ok()?;
    if resposta.status() == StatusCode::UNAUTHORIZED {
        apagar_do_cofre().await;
        return None;
    }
    let novos: Renovacao = ler_dados(resposta).await.ok()?;
    guardar_no_cofre(&novos.refresh_token).await;
    let resposta = enviar(pedido(Method::GET, "/api/auth/me").bearer_auth(&novos.access_token))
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

pub async fn listar_constelacoes() -> Result<Vec<Constelacao>, ErroDeAcesso> {
    let resposta =
        autenticada(|acesso| pedido(Method::GET, "/api/servers").bearer_auth(acesso)).await?;
    let remotas: Vec<ConstelacaoRemota> = ler_dados(resposta).await?;
    Ok(remotas.into_iter().map(Constelacao::from).collect())
}

#[flutter_rust_bridge::frb(sync)]
pub fn usuario_atual() -> Option<Usuario> {
    sessao().as_ref().map(|aberta| aberta.usuario.clone())
}

pub fn sessao_encerrada(avisos: StreamSink<()>) {
    registrar_aviso(move || {
        let _ = avisos.add(());
    });
}

#[cfg(test)]
mod testes {
    use std::time::Duration;

    use super::*;
    use crate::acesso::apoio::*;
    use crate::acesso::Envelope;
    use crate::aparelho;
    use crate::servidor_falso::{Recebido, Resposta};

    const SAIDA_FEITA: &str = r#"{"message":"Logout realizado"}"#;
    const CONSTELACOES: &str = r#"{"data":[
        {"id":"c1","name":"Órbita","iconUrl":null,"ownerId":"u","isGroup":false,
         "channels":[
           {"id":"ch2","name":"avisos","type":"TEXT","categoryId":"k1","position":1,"lastMessageAt":null},
           {"id":"ch1","name":"geral","type":"TEXT","categoryId":null,"position":1,"lastMessageAt":null},
           {"id":"ch3","name":"Sala de estar","type":"VOICE","categoryId":"k0","position":0,"lastMessageAt":null},
           {"id":"ch4","name":"perdido","type":"TEXT","categoryId":"k-que-nao-existe","position":0,"lastMessageAt":null},
           {"id":"ch5","name":"papo","type":"TEXT","categoryId":"k1","position":0,"lastMessageAt":null}],
         "categories":[
           {"id":"k1","name":"Conversas","position":1,"botEnabled":null},
           {"id":"k0","name":"Encontros","position":0,"botEnabled":null}],
         "_count":{"members":12,"online":3}},
        {"id":"c2","name":"Sala","iconUrl":"data:image/png;base64,AAA","ownerId":"o","isGroup":true,
         "channels":[],"categories":[],"_count":{"members":1,"online":0}}]}"#;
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

    fn api_de_constelacoes(recebido: &Recebido) -> Resposta {
        match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/servers", Some("velho")) => Resposta::com(200, CONSTELACOES),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn lista_da_api_vira_constelacoes_com_nome_e_contagens() {
        let (_serie, servidor) = preparar(api_de_constelacoes).await;
        let canal = |id: &str, nome: &str, voz: bool| Canal {
            id: id.into(),
            nome: nome.into(),
            voz,
        };
        let esperadas = vec![
            Constelacao {
                id: "c1".into(),
                nome: "Órbita".into(),
                membros: 12,
                online: 3,
                grupos: vec![
                    GrupoDeCanais {
                        categoria: None,
                        canais: vec![canal("ch4", "perdido", false), canal("ch1", "geral", false)],
                    },
                    GrupoDeCanais {
                        categoria: Some("Encontros".into()),
                        canais: vec![canal("ch3", "Sala de estar", true)],
                    },
                    GrupoDeCanais {
                        categoria: Some("Conversas".into()),
                        canais: vec![canal("ch5", "papo", false), canal("ch2", "avisos", false)],
                    },
                ],
            },
            Constelacao {
                id: "c2".into(),
                nome: "Sala".into(),
                membros: 1,
                online: 0,
                grupos: vec![],
            },
        ];
        assert_eq!(listar_constelacoes().await, Ok(esperadas));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("GET", "/api/servers")
        );
        assert_eq!(
            recebidos[0]
                .cabecalhos
                .get("x-device-id")
                .map(String::as_str),
            Some(aparelho::identificador())
        );
    }

    #[tokio::test]
    async fn lista_vazia_da_api_devolve_lista_vazia() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(200, r#"{"data":[]}"#)).await;
        assert_eq!(listar_constelacoes().await, Ok(vec![]));
    }

    #[tokio::test]
    async fn lista_com_acesso_vencido_renova_e_repete_o_pedido() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/servers", Some("novo")) => Resposta::com(200, CONSTELACOES),
                    ("/api/auth/refresh", Some("renovacao-velha")) => Resposta::com(200, RENOVADOS),
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        assert_eq!(listar_constelacoes().await.map(|lista| lista.len()), Ok(2));
        assert_eq!(servidor.quantos("GET", "/api/servers"), 2);
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn lista_com_erro_do_servidor_devolve_erro_e_mantem_a_sessao() {
        let (_serie, servidor) = preparar(|_| Resposta::com(500, RECUSADO)).await;
        assert_eq!(listar_constelacoes().await, Err(ErroDeAcesso::Servidor));
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn lista_sem_sessao_nem_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_constelacoes).await;
        sessao().take();
        assert_eq!(listar_constelacoes().await, Err(ErroDeAcesso::Credenciais));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn resposta_sem_contagem_vira_erro_do_servidor() {
        let (_serie, _servidor) =
            preparar(|_| Resposta::com(200, r#"{"data":[{"id":"c1","name":"Órbita"}]}"#)).await;
        assert_eq!(listar_constelacoes().await, Err(ErroDeAcesso::Servidor));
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
