use std::cmp::Reverse;
use std::collections::HashMap;
use std::sync::{Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

use reqwest::{Client, Method, RequestBuilder, Response, StatusCode};
use serde::de::DeserializeOwned;
use serde::Deserialize;
use serde_json::json;

use crate::aparelho;
use crate::cofre::Cofre;
use crate::frb_generated::StreamSink;

const SERVIDOR_PADRAO: &str = "https://astra-kwzc.onrender.com";
const LIMITE_DA_REQUISICAO: Duration = Duration::from_secs(60);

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

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Mensagem {
    pub id: String,
    pub autor: String,
    pub autor_id: String,
    pub conteudo: String,
    pub criada_em: String,
    pub editada: bool,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PaginaDeMensagens {
    pub mensagens: Vec<Mensagem>,
    pub proxima: Option<String>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Membro {
    pub id: String,
    pub nome: String,
    pub online: bool,
    pub cargos: Vec<String>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct GrupoDeMembros {
    pub titulo: String,
    pub membros: Vec<Membro>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum EstadoDePresenca {
    Online,
    Ausente,
    NaoPerturbe,
    Offline,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PerfilDaPessoa {
    pub nome: String,
    pub usuario: String,
    pub pronomes: Option<String>,
    pub emoji_do_recado: Option<String>,
    pub recado: Option<String>,
    pub bio: Option<String>,
    pub estado: EstadoDePresenca,
    pub criado_em: String,
    pub amigos_em_comum: u32,
    pub constelacoes_em_comum: u32,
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
static RENOVACAO: tokio::sync::Mutex<()> = tokio::sync::Mutex::const_new(());
static AVISO_DE_ENCERRAMENTO: Mutex<Option<Box<dyn Fn() + Send>>> = Mutex::new(None);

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

fn nome_para_exibir(exibicao: Option<String>, username: &str) -> String {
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

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct AutorRemoto {
    #[serde(default)]
    id: String,
    username: String,
    display_name: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct MensagemRemota {
    id: String,
    content: String,
    created_at: String,
    #[serde(default)]
    edited: bool,
    author: AutorRemoto,
}

#[derive(Deserialize)]
struct EdicaoRemota {
    content: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PaginaRemota {
    items: Vec<MensagemRemota>,
    next_cursor: Option<String>,
}

impl From<MensagemRemota> for Mensagem {
    fn from(remota: MensagemRemota) -> Self {
        Self {
            id: remota.id,
            autor: nome_para_exibir(remota.author.display_name, &remota.author.username),
            autor_id: remota.author.id,
            conteudo: remota.content,
            criada_em: remota.created_at,
            editada: remota.edited,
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

const IDS_POR_PEDIDO_DE_PRESENCA: usize = 200;
const TITULO_SEM_CARGO: &str = "Membros";
pub(crate) const PRESENCA_OFFLINE: &str = "OFFLINE";

#[derive(Deserialize)]
struct CargoRemoto {
    id: String,
    name: String,
    #[serde(default)]
    position: i32,
    #[serde(default)]
    hoist: bool,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct UsuarioDeMembroRemoto {
    username: String,
    display_name: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct MembroRemoto {
    user_id: String,
    user: UsuarioDeMembroRemoto,
    #[serde(default)]
    roles: Vec<CargoRemoto>,
}

fn nomes_dos_cargos(cargos: &[CargoRemoto]) -> Vec<String> {
    let mut ordenados: Vec<&CargoRemoto> = cargos.iter().collect();
    ordenados.sort_by_key(|cargo| Reverse(cargo.position));
    ordenados
        .into_iter()
        .map(|cargo| cargo.name.clone())
        .collect()
}

fn cargo_de_destaque(cargos: Vec<CargoRemoto>) -> Option<CargoRemoto> {
    cargos
        .into_iter()
        .rev()
        .filter(|cargo| cargo.hoist)
        .max_by_key(|cargo| cargo.position)
}

struct Balde {
    cargo: Option<CargoRemoto>,
    membros: Vec<Membro>,
}

fn agrupar_membros(
    membros: Vec<MembroRemoto>,
    presenca: &HashMap<String, String>,
    meu_id: Option<&str>,
) -> Vec<GrupoDeMembros> {
    let mut baldes: Vec<Balde> = vec![];
    for remoto in membros {
        let online = meu_id == Some(remoto.user_id.as_str())
            || presenca
                .get(&remoto.user_id)
                .is_some_and(|estado| estado != PRESENCA_OFFLINE);
        let membro = Membro {
            nome: nome_para_exibir(remoto.user.display_name, &remoto.user.username),
            id: remoto.user_id,
            online,
            cargos: nomes_dos_cargos(&remoto.roles),
        };
        let cargo = cargo_de_destaque(remoto.roles);
        let id_do_cargo = cargo.as_ref().map(|cargo| &cargo.id);
        match baldes
            .iter_mut()
            .find(|balde| balde.cargo.as_ref().map(|cargo| &cargo.id) == id_do_cargo)
        {
            Some(balde) => balde.membros.push(membro),
            None => baldes.push(Balde {
                cargo,
                membros: vec![membro],
            }),
        }
    }
    baldes.sort_by_key(|balde| Reverse(balde.cargo.as_ref().map(|cargo| cargo.position)));
    baldes
        .into_iter()
        .map(|mut balde| {
            ordenar_membros(&mut balde.membros);
            GrupoDeMembros {
                titulo: balde
                    .cargo
                    .map_or_else(|| TITULO_SEM_CARGO.to_string(), |cargo| cargo.name),
                membros: balde.membros,
            }
        })
        .collect()
}

fn ordenar_membros(membros: &mut [Membro]) {
    membros.sort_by_key(|membro| (!membro.online, membro.nome.to_lowercase()));
}

fn com_presenca(
    mut grupos: Vec<GrupoDeMembros>,
    pessoa: &str,
    online: bool,
    meu_id: Option<&str>,
) -> Vec<GrupoDeMembros> {
    if meu_id == Some(pessoa) {
        return grupos;
    }
    for grupo in &mut grupos {
        if let Some(membro) = grupo.membros.iter_mut().find(|membro| membro.id == pessoa) {
            membro.online = online;
            ordenar_membros(&mut grupo.membros);
        }
    }
    grupos
}

#[flutter_rust_bridge::frb(sync)]
pub fn aplicar_presenca(
    grupos: Vec<GrupoDeMembros>,
    pessoa: String,
    online: bool,
) -> Vec<GrupoDeMembros> {
    let meu_id = sessao().as_ref().map(|aberta| aberta.usuario.id.clone());
    com_presenca(grupos, &pessoa, online, meu_id.as_deref())
}

async fn ler_presenca(ids: &[&str]) -> Result<HashMap<String, String>, ErroDeAcesso> {
    let mut presenca = HashMap::new();
    for bloco in ids.chunks(IDS_POR_PEDIDO_DE_PRESENCA) {
        let caminho = format!("/api/profile/presence?ids={}", bloco.join(","));
        let resposta =
            autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
        let parte: HashMap<String, String> = ler_dados(resposta).await?;
        presenca.extend(parte);
    }
    Ok(presenca)
}

pub async fn listar_membros(constelacao: String) -> Result<Vec<GrupoDeMembros>, ErroDeAcesso> {
    if !identificador_valido(&constelacao) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("/api/servers/{constelacao}/members");
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let membros: Vec<MembroRemoto> = ler_dados(resposta).await?;
    let ids: Vec<&str> = membros
        .iter()
        .map(|membro| membro.user_id.as_str())
        .filter(|id| identificador_valido(id))
        .collect();
    let presenca = ler_presenca(&ids).await?;
    let meu_id = sessao().as_ref().map(|aberta| aberta.usuario.id.clone());
    Ok(agrupar_membros(membros, &presenca, meu_id.as_deref()))
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct UsuarioDePerfilRemoto {
    username: String,
    display_name: Option<String>,
    pronouns: Option<String>,
    status_emoji: Option<String>,
    custom_status: Option<String>,
    bio: Option<String>,
    effective_status: Option<String>,
    created_at: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ConstelacaoEmComumRemota {
    #[serde(default)]
    is_group: bool,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PerfilRemoto {
    user: UsuarioDePerfilRemoto,
    #[serde(default)]
    mutual_servers: Vec<ConstelacaoEmComumRemota>,
    #[serde(default)]
    mutual_friends: u32,
}

fn nao_vazio(texto: Option<String>) -> Option<String> {
    texto.filter(|valor| !valor.trim().is_empty())
}

fn estado_de_presenca(efetivo: Option<&str>, propria_pessoa: bool) -> EstadoDePresenca {
    match efetivo {
        Some("ONLINE") => EstadoDePresenca::Online,
        Some("IDLE") => EstadoDePresenca::Ausente,
        Some("DND") => EstadoDePresenca::NaoPerturbe,
        Some(PRESENCA_OFFLINE) | None if propria_pessoa => EstadoDePresenca::Online,
        _ => EstadoDePresenca::Offline,
    }
}

fn perfil_da_api(remoto: PerfilRemoto, propria_pessoa: bool) -> PerfilDaPessoa {
    let usuario = remoto.user;
    PerfilDaPessoa {
        nome: nome_para_exibir(usuario.display_name, &usuario.username),
        pronomes: nao_vazio(usuario.pronouns),
        emoji_do_recado: nao_vazio(usuario.status_emoji),
        recado: nao_vazio(usuario.custom_status),
        bio: nao_vazio(usuario.bio),
        estado: estado_de_presenca(usuario.effective_status.as_deref(), propria_pessoa),
        criado_em: usuario.created_at,
        amigos_em_comum: remoto.mutual_friends,
        constelacoes_em_comum: remoto
            .mutual_servers
            .iter()
            .filter(|constelacao| !constelacao.is_group)
            .count() as u32,
        usuario: usuario.username,
    }
}

pub async fn obter_perfil(pessoa: String) -> Result<PerfilDaPessoa, ErroDeAcesso> {
    if !identificador_valido(&pessoa) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("/api/profile/{pessoa}");
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let remoto: PerfilRemoto = ler_dados(resposta).await?;
    let propria_pessoa = sessao()
        .as_ref()
        .is_some_and(|aberta| aberta.usuario.id == pessoa);
    Ok(perfil_da_api(remoto, propria_pessoa))
}

const LIMITE_DA_MENSAGEM: usize = 4000;

fn identificador_valido(texto: &str) -> bool {
    !texto.is_empty()
        && texto
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

pub async fn listar_mensagens(
    canal: String,
    antes: Option<String>,
) -> Result<PaginaDeMensagens, ErroDeAcesso> {
    if !identificador_valido(&canal) || !antes.as_deref().is_none_or(identificador_valido) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = match &antes {
        Some(cursor) => format!("/api/channels/{canal}/messages?cursor={cursor}"),
        None => format!("/api/channels/{canal}/messages"),
    };
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let pagina: PaginaRemota = ler_dados(resposta).await?;
    Ok(PaginaDeMensagens {
        mensagens: pagina.items.into_iter().map(Mensagem::from).collect(),
        proxima: pagina.next_cursor,
    })
}

fn texto_da_mensagem(conteudo: &str) -> Option<&str> {
    let texto = conteudo.trim();
    (!texto.is_empty() && texto.encode_utf16().count() <= LIMITE_DA_MENSAGEM).then_some(texto)
}

pub async fn enviar_mensagem(canal: String, conteudo: String) -> Result<Mensagem, ErroDeAcesso> {
    let Some(texto) = texto_da_mensagem(&conteudo).filter(|_| identificador_valido(&canal)) else {
        return Err(ErroDeAcesso::DadosInvalidos);
    };
    let caminho = format!("/api/channels/{canal}/messages");
    let resposta = autenticada(|acesso| {
        pedido(Method::POST, &caminho)
            .bearer_auth(acesso)
            .json(&json!({ "content": texto }))
    })
    .await?;
    let enviada: MensagemRemota = ler_dados(resposta).await?;
    Ok(Mensagem::from(enviada))
}

pub async fn editar_mensagem(
    canal: String,
    mensagem: String,
    conteudo: String,
) -> Result<String, ErroDeAcesso> {
    let Some(texto) = texto_da_mensagem(&conteudo)
        .filter(|_| identificador_valido(&canal) && identificador_valido(&mensagem))
    else {
        return Err(ErroDeAcesso::DadosInvalidos);
    };
    let caminho = format!("/api/channels/{canal}/messages/{mensagem}");
    let resposta = autenticada(|acesso| {
        pedido(Method::PATCH, &caminho)
            .bearer_auth(acesso)
            .json(&json!({ "content": texto }))
    })
    .await?;
    let editada: EdicaoRemota = ler_dados(resposta).await?;
    Ok(editada.content)
}

pub async fn apagar_mensagem(canal: String, mensagem: String) -> Result<(), ErroDeAcesso> {
    if !identificador_valido(&canal) || !identificador_valido(&mensagem) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("/api/channels/{canal}/messages/{mensagem}");
    let resposta =
        autenticada(|acesso| pedido(Method::DELETE, &caminho).bearer_auth(acesso)).await?;
    match resposta.status() {
        status if status.is_success() => Ok(()),
        status => Err(erro_do_status(status)),
    }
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

pub(crate) fn acesso_atual() -> Option<String> {
    sessao().as_ref().map(|aberta| aberta.acesso.clone())
}

fn registrar_aviso(aviso: impl Fn() + Send + 'static) {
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

async fn autenticada(montar: impl Fn(&str) -> RequestBuilder) -> Result<Response, ErroDeAcesso> {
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
async fn guardar_no_cofre(renovacao: &str) {
    let cofre = Cofre::da_sessao();
    if !cofre.guardar(renovacao).await {
        cofre.apagar().await;
    }
}

#[cfg(test)]
async fn guardar_no_cofre(_renovacao: &str) {}

#[cfg(not(test))]
async fn apagar_do_cofre() {
    Cofre::da_sessao().apagar().await;
}

#[cfg(test)]
async fn apagar_do_cofre() {}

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

fn pedido(metodo: Method, caminho: &str) -> RequestBuilder {
    cliente()
        .request(metodo, endereco(caminho))
        .header("x-device-id", aparelho::identificador())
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
pub(crate) mod testes {
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::sync::Arc;

    use super::*;
    use crate::servidor_falso::{Recebido, Resposta, ServidorFalso};

    static SERIE: tokio::sync::Mutex<()> = tokio::sync::Mutex::const_new(());

    const PERFIL: &str =
        r#"{"data":{"user":{"id":"u","username":"pessoa","displayName":"Pessoa Nova"}}}"#;
    const RENOVADOS: &str = r#"{"data":{"accessToken":"novo","refreshToken":"renovacao-nova"}}"#;
    const RECUSADO: &str = r#"{"error":"recusado"}"#;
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
    const ATRASO_DA_RENOVACAO: Duration = Duration::from_millis(150);
    const PAUSA_DE_CONFERENCIA: Duration = Duration::from_millis(100);
    const ESPERA_ENTRE_CONFERENCIAS: Duration = Duration::from_millis(20);
    const CONFERENCIAS_ATE_DESISTIR: u32 = 100;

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

    pub(crate) async fn esperar_ate(condicao: impl Fn() -> bool) {
        for _ in 0..CONFERENCIAS_ATE_DESISTIR {
            if condicao() {
                return;
            }
            tokio::time::sleep(ESPERA_ENTRE_CONFERENCIAS).await;
        }
    }

    fn api_que_aceita_so_o_acesso_novo(recebido: &Recebido) -> Resposta {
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

    fn api_que_recusa_a_renovacao(status: u16) -> impl Fn(&Recebido) -> Resposta {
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
            },
            "velho".into(),
            "renovacao-velha".into(),
        );
        *AVISO_DE_ENCERRAMENTO
            .lock()
            .unwrap_or_else(PoisonError::into_inner) = None;
        (serie, servidor)
    }

    fn contar_avisos() -> Arc<AtomicUsize> {
        let avisos = Arc::new(AtomicUsize::new(0));
        let contagem = Arc::clone(&avisos);
        registrar_aviso(move || {
            contagem.fetch_add(1, Ordering::SeqCst);
        });
        avisos
    }

    fn tokens_da_sessao() -> Option<(String, String)> {
        sessao()
            .as_ref()
            .map(|aberta| (aberta.acesso.clone(), aberta.renovacao.clone()))
    }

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

    const MENSAGENS: &str = r#"{"data":{"items":[
        {"id":"m1","content":"bom dia","createdAt":"2026-12-06T09:00:00.000Z","kind":null,
         "author":{"id":"u1","username":"pessoa","displayName":"Pessoa de Teste","avatarUrl":null}},
        {"id":"m2","content":"oi","createdAt":"2026-12-06T09:01:30.000Z","attachments":[],"edited":true,
         "author":{"id":"u2","username":"outra","displayName":null,"avatarUrl":null}}
    ],"nextCursor":null,"hasMore":false}}"#;

    fn api_de_mensagens(recebido: &Recebido) -> Resposta {
        match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/channels/ch1/messages", Some("velho")) => Resposta::com(200, MENSAGENS),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn mensagens_da_api_viram_lista_na_ordem_recebida_com_autor_e_hora() {
        let (_serie, servidor) = preparar(api_de_mensagens).await;
        let esperadas = vec![
            Mensagem {
                id: "m1".into(),
                autor: "Pessoa de Teste".into(),
                autor_id: "u1".into(),
                conteudo: "bom dia".into(),
                criada_em: "2026-12-06T09:00:00.000Z".into(),
                editada: false,
            },
            Mensagem {
                id: "m2".into(),
                autor: "outra".into(),
                autor_id: "u2".into(),
                conteudo: "oi".into(),
                criada_em: "2026-12-06T09:01:30.000Z".into(),
                editada: true,
            },
        ];
        assert_eq!(
            listar_mensagens("ch1".into(), None).await,
            Ok(PaginaDeMensagens {
                mensagens: esperadas,
                proxima: None
            })
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("GET", "/api/channels/ch1/messages")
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
    async fn mensagens_com_acesso_vencido_renovam_e_repetem_o_pedido() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/channels/ch1/messages", Some("novo")) => Resposta::com(200, MENSAGENS),
                    ("/api/auth/refresh", Some("renovacao-velha")) => Resposta::com(200, RENOVADOS),
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        assert_eq!(
            listar_mensagens("ch1".into(), None)
                .await
                .map(|pagina| pagina.mensagens.len()),
            Ok(2)
        );
        assert_eq!(servidor.quantos("GET", "/api/channels/ch1/messages"), 2);
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn mensagens_de_canal_negado_viram_erro_do_servidor_e_mantem_a_sessao() {
        let (_serie, servidor) =
            preparar(|_| Resposta::com(403, r#"{"error":"Acesso negado"}"#)).await;
        assert_eq!(
            listar_mensagens("ch1".into(), None).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn mensagens_de_canal_com_id_estranho_nem_chegam_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_mensagens).await;
        for canal in ["", "a/b", "../servers", "a b", "ch1?limit=50"] {
            assert_eq!(
                listar_mensagens(canal.into(), None).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{canal:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn mensagens_com_cursor_estranho_nem_chegam_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_mensagens).await;
        for cursor in ["", "a/b", "a b", "a?b=1", "a&limit=50", "../x", "a=b"] {
            assert_eq!(
                listar_mensagens("ch1".into(), Some(cursor.into())).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{cursor:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn pagina_com_mais_mensagens_devolve_o_cursor_da_resposta() {
        let (_serie, _servidor) = preparar(|_| {
            Resposta::com(
                200,
                r#"{"data":{"items":[
                    {"id":"m1","content":"a","createdAt":"2026-12-06T09:00:00.000Z",
                     "author":{"username":"pessoa","displayName":null}}
                ],"nextCursor":"eyJpZCI6Im0xIn0","hasMore":true}}"#,
            )
        })
        .await;
        let pagina = listar_mensagens("ch1".into(), None).await;
        assert_eq!(
            pagina.map(|pagina| pagina.proxima),
            Ok(Some("eyJpZCI6Im0xIn0".to_owned()))
        );
    }

    #[tokio::test]
    async fn pagina_anterior_pede_o_cursor_na_consulta_e_chega_sem_proxima_no_fim() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/channels/ch1/messages?cursor=cur_1-x", Some("velho")) => Resposta::com(
                        200,
                        r#"{"data":{"items":[
                        {"id":"m0","content":"antes","createdAt":"2026-12-05T09:00:00.000Z",
                         "author":{"username":"pessoa","displayName":null}}
                    ],"nextCursor":null,"hasMore":false}}"#,
                    ),
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        let pagina = listar_mensagens("ch1".into(), Some("cur_1-x".into()))
            .await
            .unwrap();
        assert_eq!(
            pagina
                .mensagens
                .iter()
                .map(|m| m.id.as_str())
                .collect::<Vec<_>>(),
            ["m0"]
        );
        assert_eq!(pagina.proxima, None);
        assert_eq!(
            servidor.quantos("GET", "/api/channels/ch1/messages?cursor=cur_1-x"),
            1
        );
    }

    #[tokio::test]
    async fn mensagens_sem_itens_na_resposta_viram_erro_do_servidor() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(200, r#"{"data":{}}"#)).await;
        assert_eq!(
            listar_mensagens("ch1".into(), None).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    const ENVIADA: &str = r#"{"data":{"id":"m9","content":"olá","createdAt":"2026-12-06T10:00:00.000Z",
        "attachments":[],"reactions":[],
        "author":{"id":"u","username":"pessoa","displayName":"Pessoa Nova","avatarUrl":null}}}"#;

    fn api_de_envio(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("POST", "/api/channels/ch1/messages", Some("velho")) => Resposta::com(201, ENVIADA),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn corpo_enviado(recebido: &Recebido) -> serde_json::Value {
        serde_json::from_str(&recebido.corpo).unwrap()
    }

    #[tokio::test]
    async fn mensagem_enviada_vai_em_post_sem_espacos_nas_pontas_e_volta_como_mensagem() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let esperada = Mensagem {
            id: "m9".into(),
            autor: "Pessoa Nova".into(),
            autor_id: "u".into(),
            conteudo: "olá".into(),
            criada_em: "2026-12-06T10:00:00.000Z".into(),
            editada: false,
        };
        assert_eq!(
            enviar_mensagem("ch1".into(), "  olá \n".into()).await,
            Ok(esperada)
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("POST", "/api/channels/ch1/messages")
        );
        assert_eq!(corpo_enviado(&recebidos[0]), json!({ "content": "olá" }));
        assert_eq!(
            recebidos[0]
                .cabecalhos
                .get("x-device-id")
                .map(String::as_str),
            Some(aparelho::identificador())
        );
    }

    #[tokio::test]
    async fn envio_com_acesso_vencido_renova_e_repete_o_pedido_com_o_mesmo_texto() {
        let (_serie, servidor) = preparar(|recebido| {
            match (
                recebido.metodo.as_str(),
                recebido.caminho.as_str(),
                recebido.portador(),
            ) {
                ("POST", "/api/channels/ch1/messages", Some("novo")) => Resposta::com(201, ENVIADA),
                ("POST", "/api/auth/refresh", Some("renovacao-velha")) => {
                    Resposta::com(200, RENOVADOS)
                }
                _ => Resposta::com(401, RECUSADO),
            }
        })
        .await;
        assert!(enviar_mensagem("ch1".into(), "olá".into()).await.is_ok());
        assert_eq!(servidor.quantos("POST", "/api/channels/ch1/messages"), 2);
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
        let envios: Vec<_> = servidor
            .recebidos()
            .into_iter()
            .filter(|recebido| recebido.caminho == "/api/channels/ch1/messages")
            .map(|recebido| corpo_enviado(&recebido))
            .collect();
        assert_eq!(envios, vec![json!({ "content": "olá" }); 2]);
    }

    #[tokio::test]
    async fn envio_vazio_comprido_demais_ou_para_canal_estranho_nem_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let comprido = "a".repeat(4001);
        let emojis = "😀".repeat(2001);
        for (canal, texto) in [
            ("ch1", ""),
            ("ch1", "   \n\t "),
            ("ch1", comprido.as_str()),
            ("ch1", emojis.as_str()),
            ("", "olá"),
            ("a/b", "olá"),
            ("../servers", "olá"),
            ("ch1?x=1", "olá"),
        ] {
            assert_eq!(
                enviar_mensagem(canal.into(), texto.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{canal:?} com {} bytes",
                texto.len()
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn envio_no_limite_de_4000_unidades_vai_ao_servidor_com_letras_e_com_emojis() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        for texto in ["a".repeat(4000), "😀".repeat(2000)] {
            assert!(enviar_mensagem("ch1".into(), texto).await.is_ok());
        }
        assert_eq!(servidor.quantos("POST", "/api/channels/ch1/messages"), 2);
    }

    #[tokio::test]
    async fn envio_aceita_id_de_canal_com_hifen_e_sublinhado() {
        let (_serie, servidor) = preparar(|recebido| {
            if recebido.caminho == "/api/channels/ch-1_a/messages" {
                Resposta::com(201, ENVIADA)
            } else {
                Resposta::com(404, "{}")
            }
        })
        .await;
        assert!(enviar_mensagem("ch-1_a".into(), "olá".into()).await.is_ok());
        assert_eq!(servidor.quantos("POST", "/api/channels/ch-1_a/messages"), 1);
    }

    #[tokio::test]
    async fn envio_rapido_demais_vira_muitas_tentativas_e_mantem_a_sessao() {
        let (_serie, servidor) =
            preparar(|_| Resposta::com(429, r#"{"error":"rápido demais"}"#)).await;
        assert_eq!(
            enviar_mensagem("ch1".into(), "olá".into()).await,
            Err(ErroDeAcesso::MuitasTentativas)
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn envio_em_canal_negado_vira_erro_do_servidor_e_mantem_a_sessao() {
        let (_serie, servidor) =
            preparar(|_| Resposta::com(403, r#"{"error":"Acesso negado"}"#)).await;
        assert_eq!(
            enviar_mensagem("ch1".into(), "olá".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn envio_sem_mensagem_na_resposta_vira_erro_do_servidor() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(201, r#"{"data":{}}"#)).await;
        assert_eq!(
            enviar_mensagem("ch1".into(), "olá".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    const EDITADA: &str = r#"{"data":{"id":"m9","channelId":"ch1","authorId":"u","content":"novo texto",
        "edited":true,"createdAt":"2026-12-06T10:00:00.000Z"}}"#;
    const REMOVIDA: &str = r#"{"message":"Mensagem removida"}"#;

    fn api_de_edicao(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("PATCH", "/api/channels/ch1/messages/m9", Some("velho")) => {
                Resposta::com(200, EDITADA)
            }
            ("DELETE", "/api/channels/ch1/messages/m9", Some("velho")) => {
                Resposta::com(200, REMOVIDA)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn mensagem_editada_vai_em_patch_sem_espacos_nas_pontas_e_volta_o_texto_salvo() {
        let (_serie, servidor) = preparar(api_de_edicao).await;
        assert_eq!(
            editar_mensagem("ch1".into(), "m9".into(), "  novo texto \n".into()).await,
            Ok("novo texto".to_owned())
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("PATCH", "/api/channels/ch1/messages/m9")
        );
        assert_eq!(
            corpo_enviado(&recebidos[0]),
            json!({ "content": "novo texto" })
        );
    }

    #[tokio::test]
    async fn edicao_com_acesso_vencido_renova_e_repete_o_pedido_com_o_mesmo_texto() {
        let (_serie, servidor) = preparar(|recebido| {
            match (
                recebido.metodo.as_str(),
                recebido.caminho.as_str(),
                recebido.portador(),
            ) {
                ("PATCH", "/api/channels/ch1/messages/m9", Some("novo")) => {
                    Resposta::com(200, EDITADA)
                }
                ("POST", "/api/auth/refresh", Some("renovacao-velha")) => {
                    Resposta::com(200, RENOVADOS)
                }
                _ => Resposta::com(401, RECUSADO),
            }
        })
        .await;
        assert!(
            editar_mensagem("ch1".into(), "m9".into(), "novo texto".into())
                .await
                .is_ok()
        );
        assert_eq!(
            servidor.quantos("PATCH", "/api/channels/ch1/messages/m9"),
            2
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
        let edicoes: Vec<_> = servidor
            .recebidos()
            .into_iter()
            .filter(|recebido| recebido.metodo == "PATCH")
            .map(|recebido| corpo_enviado(&recebido))
            .collect();
        assert_eq!(edicoes, vec![json!({ "content": "novo texto" }); 2]);
    }

    #[tokio::test]
    async fn edicao_vazia_comprida_ou_com_id_estranho_nem_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_edicao).await;
        let comprido = "a".repeat(4001);
        let emojis = "😀".repeat(2001);
        for (canal, mensagem, texto) in [
            ("ch1", "m9", ""),
            ("ch1", "m9", "   \n\t "),
            ("ch1", "m9", comprido.as_str()),
            ("ch1", "m9", emojis.as_str()),
            ("", "m9", "olá"),
            ("ch1", "", "olá"),
            ("a/b", "m9", "olá"),
            ("ch1", "../m9", "olá"),
            ("ch1", "m9?x=1", "olá"),
            ("ch1", "m9/pin", "olá"),
        ] {
            assert_eq!(
                editar_mensagem(canal.into(), mensagem.into(), texto.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{canal:?} {mensagem:?} com {} bytes",
                texto.len()
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn edicao_no_limite_de_4000_unidades_vai_ao_servidor_com_letras_e_com_emojis() {
        let (_serie, servidor) = preparar(api_de_edicao).await;
        for texto in ["a".repeat(4000), "😀".repeat(2000)] {
            assert!(editar_mensagem("ch1".into(), "m9".into(), texto)
                .await
                .is_ok());
        }
        assert_eq!(
            servidor.quantos("PATCH", "/api/channels/ch1/messages/m9"),
            2
        );
    }

    #[tokio::test]
    async fn edicao_de_mensagem_alheia_vira_erro_do_servidor_e_mantem_a_sessao() {
        let (_serie, servidor) =
            preparar(|_| Resposta::com(403, r#"{"error":"Sem permissão"}"#)).await;
        assert_eq!(
            editar_mensagem("ch1".into(), "m9".into(), "olá".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn edicao_sem_texto_na_resposta_vira_erro_do_servidor() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(200, r#"{"data":{}}"#)).await;
        assert_eq!(
            editar_mensagem("ch1".into(), "m9".into(), "olá".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[tokio::test]
    async fn mensagem_apagada_vai_em_delete_e_aceita_resposta_sem_data() {
        let (_serie, servidor) = preparar(api_de_edicao).await;
        assert_eq!(apagar_mensagem("ch1".into(), "m9".into()).await, Ok(()));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("DELETE", "/api/channels/ch1/messages/m9")
        );
        assert!(recebidos[0].corpo.is_empty());
    }

    #[tokio::test]
    async fn remocao_com_acesso_vencido_renova_e_repete_o_pedido() {
        let (_serie, servidor) = preparar(|recebido| {
            match (
                recebido.metodo.as_str(),
                recebido.caminho.as_str(),
                recebido.portador(),
            ) {
                ("DELETE", "/api/channels/ch1/messages/m9", Some("novo")) => {
                    Resposta::com(200, REMOVIDA)
                }
                ("POST", "/api/auth/refresh", Some("renovacao-velha")) => {
                    Resposta::com(200, RENOVADOS)
                }
                _ => Resposta::com(401, RECUSADO),
            }
        })
        .await;
        assert_eq!(apagar_mensagem("ch1".into(), "m9".into()).await, Ok(()));
        assert_eq!(
            servidor.quantos("DELETE", "/api/channels/ch1/messages/m9"),
            2
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn remocao_com_id_estranho_nem_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_edicao).await;
        for (canal, mensagem) in [
            ("", "m9"),
            ("ch1", ""),
            ("a/b", "m9"),
            ("ch1", "../m9"),
            ("ch1", "m9?x=1"),
            ("ch1", "m9/pin"),
        ] {
            assert_eq!(
                apagar_mensagem(canal.into(), mensagem.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{canal:?} {mensagem:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn remocao_negada_ou_de_mensagem_inexistente_vira_erro_do_servidor_e_mantem_a_sessao() {
        for status in [403, 404] {
            let (_serie, servidor) =
                preparar(move |_| Resposta::com(status, r#"{"error":"não"}"#)).await;
            assert_eq!(
                apagar_mensagem("ch1".into(), "m9".into()).await,
                Err(ErroDeAcesso::Servidor),
                "status {status}"
            );
            assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
            assert!(usuario_atual().is_some());
        }
    }

    #[tokio::test]
    async fn mensagem_sem_id_do_autor_nem_marca_de_editada_chega_com_valores_vazios() {
        let (_serie, _servidor) = preparar(|_| {
            Resposta::com(
                200,
                r#"{"data":{"items":[{"id":"b","content":"x","createdAt":"2026-12-06T09:00:00.000Z",
                    "author":{"username":"astra_bot","displayName":"Astra"}}],"nextCursor":null}}"#,
            )
        })
        .await;
        let pagina = listar_mensagens("ch1".into(), None).await.unwrap();
        assert_eq!(pagina.mensagens[0].autor_id, "");
        assert!(!pagina.mensagens[0].editada);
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

    const MEMBROS: &str = r##"{"data":[
        {"id":"m1","userId":"u1","serverId":"c1","role":"MEMBER","nameColor":null,"joinedAt":"2026-01-01T00:00:00.000Z",
         "user":{"id":"u1","username":"zeca","displayName":"Zeca","avatarUrl":null,"bio":null,"displayFont":null},
         "roles":[],"topColor":null},
        {"id":"m2","userId":"u2","serverId":"c1","role":"MEMBER","nameColor":null,"joinedAt":"2026-01-02T00:00:00.000Z",
         "user":{"id":"u2","username":"ana","displayName":null,"avatarUrl":null,"bio":null,"displayFont":null},
         "roles":[{"id":"r1","name":"Trickster","color":"#ff0000","iconUrl":null,"position":5,"hoist":true}],"topColor":"#ff0000"},
        {"id":"m3","userId":"u","serverId":"c1","role":"OWNER","nameColor":null,"joinedAt":"2026-01-03T00:00:00.000Z",
         "user":{"id":"u","username":"pessoa","displayName":"Pessoa","avatarUrl":null,"bio":null,"displayFont":null},
         "roles":[],"topColor":null},
        {"id":"m4","userId":"u4","serverId":"c1","role":"MEMBER","nameColor":null,"joinedAt":"2026-01-04T00:00:00.000Z",
         "user":{"id":"u4","username":"beto","displayName":"Beto","avatarUrl":null,"bio":null,"displayFont":null},
         "roles":[{"id":"r1","name":"Trickster","color":"#ff0000","iconUrl":null,"position":5,"hoist":true}],"topColor":"#ff0000"},
        {"id":"m5","userId":"u5","serverId":"c1","role":"MEMBER","nameColor":null,"joinedAt":"2026-01-05T00:00:00.000Z",
         "user":{"id":"u5","username":"bot","displayName":"Astra","avatarUrl":null,"bio":null,"displayFont":null},
         "roles":[{"id":"r0","name":"Bot","color":null,"iconUrl":null,"position":9,"hoist":true},
                  {"id":"r1","name":"Trickster","color":"#ff0000","iconUrl":null,"position":5,"hoist":true}],"topColor":null}
    ]}"##;
    const PRESENCA: &str =
        r#"{"data":{"u1":"ONLINE","u2":"OFFLINE","u":"OFFLINE","u4":"IDLE","u5":"DND"}}"#;

    fn api_de_membros(recebido: &Recebido) -> Resposta {
        match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/servers/c1/members", Some("velho")) => Resposta::com(200, MEMBROS),
            (caminho, Some("velho")) if caminho.starts_with("/api/profile/presence?ids=") => {
                Resposta::com(200, PRESENCA)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn ids_pedidos(recebido: &Recebido) -> Vec<String> {
        recebido
            .caminho
            .split_once("?ids=")
            .map(|(_, ids)| ids.to_string())
            .map(|ids| ids.split(',').map(str::to_string).collect())
            .unwrap_or_default()
    }

    fn membro(id: &str, nome: &str, online: bool) -> Membro {
        Membro {
            id: id.into(),
            nome: nome.into(),
            online,
            cargos: vec![],
        }
    }

    fn com_cargos(mut membro: Membro, cargos: &[&str]) -> Membro {
        membro.cargos = cargos.iter().map(|cargo| (*cargo).to_string()).collect();
        membro
    }

    fn remoto(id: &str, usuario: &str, cargos: &[(&str, &str, i32, bool)]) -> MembroRemoto {
        MembroRemoto {
            user_id: id.into(),
            user: UsuarioDeMembroRemoto {
                username: usuario.into(),
                display_name: None,
            },
            roles: cargos
                .iter()
                .map(|(cargo, nome, posicao, destaque)| CargoRemoto {
                    id: (*cargo).into(),
                    name: (*nome).into(),
                    position: *posicao,
                    hoist: *destaque,
                })
                .collect(),
        }
    }

    #[tokio::test]
    async fn membros_da_api_viram_grupos_por_cargo_com_os_online_primeiro() {
        let (_serie, servidor) = preparar(api_de_membros).await;
        let esperados = vec![
            GrupoDeMembros {
                titulo: "Bot".into(),
                membros: vec![com_cargos(
                    membro("u5", "Astra", true),
                    &["Bot", "Trickster"],
                )],
            },
            GrupoDeMembros {
                titulo: "Trickster".into(),
                membros: vec![
                    com_cargos(membro("u4", "Beto", true), &["Trickster"]),
                    com_cargos(membro("u2", "ana", false), &["Trickster"]),
                ],
            },
            GrupoDeMembros {
                titulo: "Membros".into(),
                membros: vec![membro("u", "Pessoa", true), membro("u1", "Zeca", true)],
            },
        ];
        assert_eq!(listar_membros("c1".into()).await, Ok(esperados));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 2);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("GET", "/api/servers/c1/members")
        );
        assert_eq!(recebidos[1].metodo, "GET");
        assert_eq!(
            ids_pedidos(&recebidos[1]),
            ["u1", "u2", "u", "u4", "u5"].map(str::to_string)
        );
        assert_eq!(
            recebidos[1]
                .cabecalhos
                .get("x-device-id")
                .map(String::as_str),
            Some(aparelho::identificador())
        );
    }

    #[test]
    fn a_propria_pessoa_conta_como_online_mesmo_com_a_presenca_offline() {
        let presenca = HashMap::from([("u".to_string(), "OFFLINE".to_string())]);
        let grupos = agrupar_membros(vec![remoto("u", "eu", &[])], &presenca, Some("u"));
        assert_eq!(grupos[0].membros, vec![membro("u", "eu", true)]);
        let grupos = agrupar_membros(vec![remoto("u", "eu", &[])], &presenca, Some("outro"));
        assert_eq!(grupos[0].membros, vec![membro("u", "eu", false)]);
    }

    #[test]
    fn cada_estado_de_presenca_menos_offline_conta_como_online() {
        let presenca = HashMap::from([
            ("a".to_string(), "ONLINE".to_string()),
            ("b".to_string(), "IDLE".to_string()),
            ("c".to_string(), "DND".to_string()),
            ("d".to_string(), "OFFLINE".to_string()),
        ]);
        let remotos = ["a", "b", "c", "d", "e"]
            .map(|id| remoto(id, id, &[]))
            .into();
        let estados: Vec<bool> = agrupar_membros(remotos, &presenca, None)[0]
            .membros
            .iter()
            .map(|membro| membro.online)
            .collect();
        assert_eq!(estados, [true, true, true, false, false]);
    }

    #[test]
    fn cargo_sem_destaque_nao_cria_grupo_e_a_pessoa_cai_em_membros() {
        let grupos = agrupar_membros(
            vec![remoto("a", "ana", &[("r1", "Discreto", 7, false)])],
            &HashMap::new(),
            None,
        );
        assert_eq!(grupos.len(), 1);
        assert_eq!(grupos[0].titulo, "Membros");
    }

    #[test]
    fn a_pessoa_fica_no_cargo_de_destaque_de_maior_posicao() {
        let grupos = agrupar_membros(
            vec![remoto(
                "a",
                "ana",
                &[
                    ("r1", "Baixo", 2, true),
                    ("r2", "Alto", 8, true),
                    ("r3", "Maior sem destaque", 20, false),
                ],
            )],
            &HashMap::new(),
            None,
        );
        assert_eq!(grupos.len(), 1);
        assert_eq!(grupos[0].titulo, "Alto");
    }

    #[test]
    fn em_empate_de_posicao_a_pessoa_fica_no_primeiro_cargo_da_lista() {
        let grupos = agrupar_membros(
            vec![remoto(
                "a",
                "ana",
                &[("r1", "Primeiro", 4, true), ("r2", "Segundo", 4, true)],
            )],
            &HashMap::new(),
            None,
        );
        assert_eq!(grupos[0].titulo, "Primeiro");
    }

    #[test]
    fn grupos_saem_do_cargo_mais_alto_para_o_mais_baixo_e_os_sem_cargo_por_ultimo() {
        let grupos = agrupar_membros(
            vec![
                remoto("a", "ana", &[]),
                remoto("b", "beto", &[("r1", "Baixo", 1, true)]),
                remoto("c", "caio", &[("r2", "Alto", 3, true)]),
            ],
            &HashMap::new(),
            None,
        );
        let titulos: Vec<&str> = grupos.iter().map(|grupo| grupo.titulo.as_str()).collect();
        assert_eq!(titulos, ["Alto", "Baixo", "Membros"]);
    }

    #[test]
    fn nomes_iguais_ou_com_caixa_diferente_ordenam_sem_distinguir_maiuscula() {
        let mut ele = remoto("c", "x", &[]);
        ele.user.display_name = Some("Élio".into());
        let grupos = agrupar_membros(
            vec![remoto("a", "Bruno", &[]), remoto("b", "ana", &[]), ele],
            &HashMap::new(),
            None,
        );
        let nomes: Vec<&str> = grupos[0].membros.iter().map(|m| m.nome.as_str()).collect();
        assert_eq!(nomes, ["ana", "Bruno", "Élio"]);
    }

    #[test]
    fn nome_de_exibicao_em_branco_cai_no_nome_de_usuario() {
        let mut vazio = remoto("a", "ana", &[]);
        vazio.user.display_name = Some("   ".into());
        let grupos = agrupar_membros(vec![vazio], &HashMap::new(), None);
        assert_eq!(grupos[0].membros[0].nome, "ana");
    }

    fn grupo(titulo: &str, membros: Vec<Membro>) -> GrupoDeMembros {
        GrupoDeMembros {
            titulo: titulo.into(),
            membros,
        }
    }

    fn lista_de_presenca() -> Vec<GrupoDeMembros> {
        vec![
            grupo(
                "Alto",
                vec![membro("d", "Dani", true), membro("e", "Edu", false)],
            ),
            grupo(
                "Membros",
                vec![
                    membro("b", "Beto", true),
                    membro("a", "ana", false),
                    membro("z", "Zeca", false),
                ],
            ),
        ]
    }

    fn nomes_do_grupo(grupos: &[GrupoDeMembros], posicao: usize) -> Vec<(&str, bool)> {
        grupos[posicao]
            .membros
            .iter()
            .map(|m| (m.nome.as_str(), m.online))
            .collect()
    }

    #[test]
    fn quem_fica_online_sobe_para_a_frente_do_grupo_pela_ordem_de_nome() {
        let grupos = com_presenca(lista_de_presenca(), "a", true, None);
        assert_eq!(
            nomes_do_grupo(&grupos, 1),
            [("ana", true), ("Beto", true), ("Zeca", false)]
        );
    }

    #[test]
    fn quem_fica_offline_desce_para_depois_dos_online() {
        let grupos = com_presenca(lista_de_presenca(), "b", false, None);
        assert_eq!(
            nomes_do_grupo(&grupos, 1),
            [("ana", false), ("Beto", false), ("Zeca", false)]
        );
    }

    #[test]
    fn a_presenca_mexe_so_no_grupo_da_pessoa() {
        let grupos = com_presenca(lista_de_presenca(), "e", true, None);
        assert_eq!(nomes_do_grupo(&grupos, 0), [("Dani", true), ("Edu", true)]);
        assert_eq!(grupos[1], lista_de_presenca()[1]);
    }

    #[test]
    fn presenca_de_quem_nao_esta_na_lista_nao_muda_nada() {
        assert_eq!(
            com_presenca(lista_de_presenca(), "fantasma", true, None),
            lista_de_presenca()
        );
    }

    #[test]
    fn a_minha_presenca_e_ignorada_porque_eu_estou_sempre_online() {
        let mut grupos = lista_de_presenca();
        grupos[1].membros[0].id = "u".into();
        assert_eq!(com_presenca(grupos.clone(), "u", false, Some("u")), grupos);
    }

    #[test]
    fn mesma_presenca_repetida_nao_muda_a_lista() {
        let uma_vez = com_presenca(lista_de_presenca(), "a", true, None);
        assert_eq!(com_presenca(uma_vez.clone(), "a", true, None), uma_vez);
    }

    #[tokio::test]
    async fn o_involucro_le_a_minha_sessao_para_ignorar_a_minha_presenca() {
        let (_serie, _servidor) = preparar(api_de_membros).await;
        let mut grupos = lista_de_presenca();
        grupos[1].membros[0].id = "u".into();
        assert_eq!(aplicar_presenca(grupos.clone(), "u".into(), false), grupos);
        let ana = aplicar_presenca(grupos, "a".into(), true);
        assert!(ana[1].membros.iter().any(|m| m.id == "a" && m.online));
    }

    #[tokio::test]
    async fn presenca_vai_em_blocos_de_200_e_junta_as_respostas() {
        let muitos: Vec<String> = (0..450)
            .map(|i| {
                format!(
                    r#"{{"userId":"u{i}","user":{{"username":"p{i}","displayName":null}},"roles":[]}}"#
                )
            })
            .collect();
        let corpo_dos_membros = format!(r#"{{"data":[{}]}}"#, muitos.join(","));
        let (_serie, servidor) =
            preparar(
                move |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/servers/c1/members", Some("velho")) => {
                        Resposta::com(200, &corpo_dos_membros)
                    }
                    (caminho, Some("velho"))
                        if caminho.starts_with("/api/profile/presence?ids=") =>
                    {
                        let ids = ids_pedidos(recebido);
                        let online: Vec<String> =
                            ids.iter().map(|id| format!(r#""{id}":"ONLINE""#)).collect();
                        Resposta::com(200, &format!(r#"{{"data":{{{}}}}}"#, online.join(",")))
                    }
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        let grupos = listar_membros("c1".into()).await.unwrap();
        let tamanhos: Vec<usize> = servidor
            .recebidos()
            .iter()
            .skip(1)
            .map(|recebido| ids_pedidos(recebido).len())
            .collect();
        assert_eq!(tamanhos, [200, 200, 50]);
        assert_eq!(grupos[0].membros.len(), 450);
        assert!(grupos[0].membros.iter().all(|membro| membro.online));
    }

    #[tokio::test]
    async fn membro_com_id_estranho_fica_offline_e_nao_entra_no_pedido_de_presenca() {
        let (_serie, servidor) = preparar(|recebido| {
            match (recebido.caminho.as_str(), recebido.portador()) {
                ("/api/servers/c1/members", Some("velho")) => Resposta::com(
                    200,
                    r#"{"data":[
                        {"userId":"u1","user":{"username":"ana","displayName":null},"roles":[]},
                        {"userId":"u2&x=1","user":{"username":"beto","displayName":null},"roles":[]}]}"#,
                ),
                (caminho, Some("velho")) if caminho.starts_with("/api/profile/presence?ids=") => {
                    Resposta::com(200, r#"{"data":{"u1":"ONLINE"}}"#)
                }
                _ => Resposta::com(401, RECUSADO),
            }
        })
        .await;
        let grupos = listar_membros("c1".into()).await.unwrap();
        assert_eq!(
            grupos[0].membros,
            vec![membro("u1", "ana", true), membro("u2&x=1", "beto", false)]
        );
        assert_eq!(ids_pedidos(&servidor.recebidos()[1]), ["u1"]);
    }

    #[tokio::test]
    async fn constelacao_sem_membros_nao_pede_presenca() {
        let (_serie, servidor) = preparar(|_| Resposta::com(200, r#"{"data":[]}"#)).await;
        assert_eq!(listar_membros("c1".into()).await, Ok(vec![]));
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn membros_de_constelacao_com_id_estranho_nem_chegam_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_membros).await;
        for id in ["", "c1/../x", "c1?x=1", "c 1"] {
            assert_eq!(
                listar_membros(id.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "id {id:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn membros_de_constelacao_negada_viram_erro_do_servidor_e_mantem_a_sessao() {
        let (_serie, servidor) = preparar(|_| Resposta::com(403, RECUSADO)).await;
        assert_eq!(
            listar_membros("c1".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn falha_na_presenca_derruba_a_lista_inteira_em_vez_de_mostrar_todos_offline() {
        let (_serie, _servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/servers/c1/members", Some("velho")) => Resposta::com(200, MEMBROS),
                    _ => Resposta::com(500, RECUSADO),
                },
            )
            .await;
        assert_eq!(
            listar_membros("c1".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[tokio::test]
    async fn membros_com_acesso_vencido_renovam_e_repetem_so_o_que_falhou() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/servers/c1/members", Some("novo")) => Resposta::com(200, MEMBROS),
                    (caminho, Some("novo"))
                        if caminho.starts_with("/api/profile/presence?ids=") =>
                    {
                        Resposta::com(200, PRESENCA)
                    }
                    ("/api/auth/refresh", Some("renovacao-velha")) => Resposta::com(200, RENOVADOS),
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        assert_eq!(listar_membros("c1".into()).await.map(|g| g.len()), Ok(3));
        assert_eq!(servidor.quantos("GET", "/api/servers/c1/members"), 2);
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn resposta_de_membros_sem_o_usuario_vira_erro_do_servidor() {
        let (_serie, _servidor) =
            preparar(|_| Resposta::com(200, r#"{"data":[{"userId":"u1","roles":[]}]}"#)).await;
        assert_eq!(
            listar_membros("c1".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[test]
    fn os_cargos_do_membro_vao_do_de_maior_posicao_ao_de_menor_inclusive_os_sem_destaque() {
        let grupos = agrupar_membros(
            vec![remoto(
                "a",
                "ana",
                &[
                    ("r1", "Baixo", 2, true),
                    ("r2", "Discreto", 9, false),
                    ("r3", "Alto", 8, true),
                ],
            )],
            &HashMap::new(),
            None,
        );
        assert_eq!(grupos[0].membros[0].cargos, ["Discreto", "Alto", "Baixo"]);
    }

    #[test]
    fn membro_sem_cargo_fica_com_a_lista_de_cargos_vazia() {
        let grupos = agrupar_membros(vec![remoto("a", "ana", &[])], &HashMap::new(), None);
        assert!(grupos[0].membros[0].cargos.is_empty());
    }

    const PERFIL_DE_OUTRA_PESSOA: &str = r##"{"data":{
        "user":{"id":"u2","username":"ana","displayName":"Ana Souza","avatarUrl":null,"bio":"Gosto de café.",
                "bannerUrl":null,"pronouns":"ela/dela","statusEmoji":"☕","customStatus":"em foco",
                "displayFont":null,"isBot":false,"status":"IDLE","effectiveStatus":"IDLE",
                "createdAt":"2026-03-15T12:00:00.000Z"},
        "mutualServers":[
            {"id":"c1","name":"Órbita","iconUrl":null,"isGroup":false,"role":"MEMBER"},
            {"id":"c2","name":"Cais","iconUrl":null,"isGroup":false,"role":"MEMBER"},
            {"id":"g1","name":"Grupo","iconUrl":null,"isGroup":true,"role":"MEMBER"}],
        "mutualFriends":4,"mutualFriendsList":[]}}"##;

    fn api_de_perfil(corpo: &'static str) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/profile/u2", Some("velho")) => Resposta::com(200, corpo),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn perfil_da_api_vira_perfil_com_estado_recado_e_contagens() {
        let (_serie, servidor) = preparar(api_de_perfil(PERFIL_DE_OUTRA_PESSOA)).await;
        let esperado = PerfilDaPessoa {
            nome: "Ana Souza".into(),
            usuario: "ana".into(),
            pronomes: Some("ela/dela".into()),
            emoji_do_recado: Some("☕".into()),
            recado: Some("em foco".into()),
            bio: Some("Gosto de café.".into()),
            estado: EstadoDePresenca::Ausente,
            criado_em: "2026-03-15T12:00:00.000Z".into(),
            amigos_em_comum: 4,
            constelacoes_em_comum: 2,
        };
        assert_eq!(obter_perfil("u2".into()).await, Ok(esperado));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("GET", "/api/profile/u2")
        );
    }

    #[tokio::test]
    async fn perfil_sem_nome_de_exibicao_nem_campos_opcionais_usa_o_usuario_e_deixa_o_resto_vazio()
    {
        let corpo = r#"{"data":{"user":{"id":"u2","username":"ana","displayName":null,"bio":"  ",
            "pronouns":"","statusEmoji":null,"customStatus":" ","effectiveStatus":"OFFLINE",
            "createdAt":"2026-03-15T12:00:00.000Z"}}}"#;
        let (_serie, _servidor) = preparar(api_de_perfil(corpo)).await;
        let esperado = PerfilDaPessoa {
            nome: "ana".into(),
            usuario: "ana".into(),
            pronomes: None,
            emoji_do_recado: None,
            recado: None,
            bio: None,
            estado: EstadoDePresenca::Offline,
            criado_em: "2026-03-15T12:00:00.000Z".into(),
            amigos_em_comum: 0,
            constelacoes_em_comum: 0,
        };
        assert_eq!(obter_perfil("u2".into()).await, Ok(esperado));
    }

    #[test]
    fn cada_estado_efetivo_da_api_vira_o_estado_do_perfil() {
        let casos = [
            (Some("ONLINE"), EstadoDePresenca::Online),
            (Some("IDLE"), EstadoDePresenca::Ausente),
            (Some("DND"), EstadoDePresenca::NaoPerturbe),
            (Some("INVISIBLE"), EstadoDePresenca::Offline),
            (Some("OFFLINE"), EstadoDePresenca::Offline),
            (Some("OUTRO"), EstadoDePresenca::Offline),
            (None, EstadoDePresenca::Offline),
        ];
        for (efetivo, esperado) in casos {
            assert_eq!(estado_de_presenca(efetivo, false), esperado, "{efetivo:?}");
        }
    }

    #[test]
    fn a_propria_pessoa_sem_presenca_conta_como_online_mas_invisivel_segue_offline() {
        assert_eq!(
            estado_de_presenca(Some("OFFLINE"), true),
            EstadoDePresenca::Online
        );
        assert_eq!(estado_de_presenca(None, true), EstadoDePresenca::Online);
        assert_eq!(
            estado_de_presenca(Some("INVISIBLE"), true),
            EstadoDePresenca::Offline
        );
        assert_eq!(
            estado_de_presenca(Some("DND"), true),
            EstadoDePresenca::NaoPerturbe
        );
    }

    #[tokio::test]
    async fn identificador_invalido_no_perfil_nem_chega_a_pedir() {
        let (_serie, servidor) = preparar(api_de_perfil(PERFIL_DE_OUTRA_PESSOA)).await;
        for invalido in ["", "../u2", "u2?x=1", "u 2"] {
            assert_eq!(
                obter_perfil(invalido.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "{invalido:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn perfil_que_o_servidor_nao_acha_vira_erro_do_servidor() {
        let (_serie, _servidor) =
            preparar(|_| Resposta::com(404, r#"{"error":"Usuário não encontrado"}"#)).await;
        assert_eq!(obter_perfil("u2".into()).await, Err(ErroDeAcesso::Servidor));
    }

    #[tokio::test]
    async fn perfil_com_acesso_vencido_renova_e_repete_o_pedido() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/profile/u2", Some("novo")) => Resposta::com(200, PERFIL_DE_OUTRA_PESSOA),
                    ("/api/auth/refresh", Some("renovacao-velha")) => Resposta::com(200, RENOVADOS),
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        assert_eq!(
            obter_perfil("u2".into()).await.map(|perfil| perfil.nome),
            Ok("Ana Souza".to_string())
        );
        assert_eq!(servidor.quantos("GET", "/api/profile/u2"), 2);
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn resposta_de_perfil_sem_o_usuario_vira_erro_do_servidor() {
        let (_serie, _servidor) = preparar(api_de_perfil(r#"{"data":{"mutualFriends":1}}"#)).await;
        assert_eq!(obter_perfil("u2".into()).await, Err(ErroDeAcesso::Servidor));
    }
}
