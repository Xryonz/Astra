use std::future::Future;
use std::sync::{Arc, LazyLock, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use futures_util::StreamExt;
use serde::Deserialize;
use serde_json::Value;
use tokio::sync::watch;
use tokio::task::AbortHandle;
use tokio::time::{interval_at, sleep, sleep_until, timeout, Instant};
use tokio_tungstenite::connect_async;
use tokio_tungstenite::tungstenite::Message;

use super::digitando::{self, Anunciado, Digitando};
use super::fixadas;
use super::leituras;
use super::membros::PRESENCA_OFFLINE;
use super::mensagens::{listar_mensagens, Mensagem, MensagemRemota, PaginaDeMensagens};
use super::perfil_ao_vivo::{self, PerfilAoVivo};
use super::sussurros::listar_mensagens_do_sussurro;
use super::sussurros_ao_vivo;
use super::voz_ao_vivo::{self, PresencaDeVoz, SALA_DE_VOZ};
use crate::acesso::{acesso_atual, endereco, renovar};
use crate::api::sessao::ErroDeAcesso;
use crate::socketio::{
    enviar, interpretar, pulsar, quadro_de_conexao, recuar, sincronizar_sala, Quadro, Soquete, PONG,
};

const EVENTO_DE_MENSAGEM: &str = "new_message";
const EVENTO_DE_EDICAO: &str = "message_edited";
const EVENTO_DE_REMOCAO: &str = "message_deleted";
const EVENTO_DE_PRESENCA: &str = "presence_update";

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum TipoDeAviso {
    Nova,
    Editada,
    Apagada,
    Fixacao,
    Atividade,
    ChegouAgora,
}

#[derive(Clone, Debug, PartialEq)]
pub struct MensagemAoVivo {
    pub canal: String,
    pub tipo: TipoDeAviso,
    pub mensagem: Mensagem,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum TipoDePresenca {
    Mudou,
    Reconectou,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PresencaAoVivo {
    pub tipo: TipoDePresenca,
    pub pessoa: String,
    pub online: bool,
}

#[derive(Clone, Copy)]
struct Tempos {
    abertura: Duration,
    silencio: Duration,
    presenca: Duration,
    espera_inicial: Duration,
    espera_maxima: Duration,
}

const TEMPOS: Tempos = Tempos {
    abertura: Duration::from_secs(20),
    silencio: Duration::from_secs(45),
    presenca: Duration::from_secs(25),
    espera_inicial: Duration::from_secs(1),
    espera_maxima: Duration::from_secs(30),
};

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct NovaMensagemRemota {
    channel_id: String,
    #[serde(flatten)]
    mensagem: MensagemRemota,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct EdicaoRemota {
    channel_id: String,
    message_id: String,
    content: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct RemocaoRemota {
    channel_id: String,
    message_id: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PresencaRemota {
    user_id: String,
    status: String,
}

enum Fim {
    Perdida,
    Recusada(String),
    Encerrada,
}

struct Salas {
    canal: Option<String>,
    voz: Option<String>,
    anunciado: Anunciado,
}

struct Ligacao {
    silencio: Duration,
    salas: Salas,
    conectado: bool,
}

struct Laco<E, P, V, F> {
    url: String,
    canal: watch::Receiver<Option<String>>,
    sussurro: watch::Receiver<Option<String>>,
    sala_de_voz: watch::Receiver<Option<String>>,
    emitir: Arc<E>,
    presenca: Arc<P>,
    presenca_de_voz: Arc<V>,
    perfil: Arc<F>,
    digitando: Digitando,
    tempos: Tempos,
}

impl<E, P, V, F> Laco<E, P, V, F>
where
    E: Fn(MensagemAoVivo) + Send + Sync + 'static,
    P: Fn(PresencaAoVivo) + Send + Sync + 'static,
    V: Fn(PresencaDeVoz) + Send + Sync + 'static,
    F: Fn(PerfilAoVivo) + Send + Sync + 'static,
{
    async fn manter(mut self) {
        let mut espera = self.tempos.espera_inicial;
        let mut renovou = false;
        loop {
            match self.conexao(&mut espera).await {
                Fim::Encerrada => return,
                Fim::Recusada(recusado) => {
                    if renovar(&recusado).await.is_ok() && !renovou {
                        renovou = true;
                        continue;
                    }
                }
                Fim::Perdida => {}
            }
            renovou = false;
            sleep(espera).await;
            espera = recuar(espera, self.tempos.espera_maxima);
        }
    }

    async fn conexao(&mut self, espera: &mut Duration) -> Fim {
        let Some(acesso) = acesso_atual() else {
            return Fim::Encerrada;
        };
        let Ok(Ok((mut soquete, _))) =
            timeout(self.tempos.abertura, connect_async(self.url.as_str())).await
        else {
            return Fim::Perdida;
        };
        let mut ligacao = Ligacao {
            silencio: self.tempos.silencio,
            salas: Salas {
                canal: None,
                voz: None,
                anunciado: Anunciado::default(),
            },
            conectado: false,
        };
        let mut prazo = Instant::now() + ligacao.silencio;
        let mut presenca = interval_at(Instant::now() + self.tempos.presenca, self.tempos.presenca);
        loop {
            tokio::select! {
                quadro = soquete.next() => match quadro {
                    Some(Ok(Message::Text(texto))) => {
                        if let Some(fim) = self
                            .tratar_texto(texto.as_str(), &mut soquete, &acesso, &mut ligacao, espera)
                            .await
                        {
                            return fim;
                        }
                        prazo = Instant::now() + ligacao.silencio;
                    }
                    Some(Ok(_)) => {}
                    _ => return Fim::Perdida,
                },
                () = sleep_until(prazo) => return Fim::Perdida,
                continua = self.sala_mudou() => {
                    if !continua {
                        return Fim::Encerrada;
                    }
                    if ligacao.conectado
                        && !self.sincronizar(&mut soquete, &mut ligacao.salas).await
                    {
                        return Fim::Perdida;
                    }
                }
                _ = presenca.tick() => {
                    if ligacao.conectado
                        && !pulsar(&mut soquete, ligacao.salas.voz.as_deref()).await
                    {
                        return Fim::Perdida;
                    }
                }
            }
        }
    }

    async fn tratar_texto(
        &self,
        texto: &str,
        soquete: &mut Soquete,
        acesso: &str,
        ligacao: &mut Ligacao,
        espera: &mut Duration,
    ) -> Option<Fim> {
        match interpretar(texto) {
            Quadro::Abertura(combinado) => {
                ligacao.silencio = combinado;
                if !enviar(soquete, &quadro_de_conexao(acesso)).await {
                    return Some(Fim::Perdida);
                }
            }
            Quadro::Ping => {
                if !enviar(soquete, PONG).await {
                    return Some(Fim::Perdida);
                }
            }
            Quadro::Conectado => {
                ligacao.conectado = true;
                *espera = self.tempos.espera_inicial;
                if !self.ao_conectar(soquete, &mut ligacao.salas).await {
                    return Some(Fim::Perdida);
                }
            }
            Quadro::Recusado => return Some(Fim::Recusada(acesso.to_owned())),
            Quadro::Desconexao => return Some(Fim::Perdida),
            Quadro::Evento(nome, dados) => self.receber(&nome, dados),
            Quadro::Ignorado => {}
        }
        None
    }

    async fn sala_mudou(&mut self) -> bool {
        tokio::select! {
            mudou = self.canal.changed() => mudou.is_ok(),
            mudou = self.sala_de_voz.changed() => mudou.is_ok(),
            continua = self.digitando.mudou() => continua,
        }
    }

    async fn ao_conectar(&self, soquete: &mut Soquete, salas: &mut Salas) -> bool {
        if !self.sincronizar(soquete, salas).await {
            return false;
        }
        if let Some(canal) = salas.canal.as_ref() {
            self.recuperar(canal.clone(), listar_mensagens(canal.clone(), None));
        }
        let sussurro = self.sussurro.borrow().clone();
        if let Some(conversa) = sussurro {
            self.recuperar(
                conversa.clone(),
                listar_mensagens_do_sussurro(conversa, None),
            );
        }
        (self.presenca)(PresencaAoVivo {
            tipo: TipoDePresenca::Reconectou,
            pessoa: String::new(),
            online: false,
        });
        true
    }

    async fn sincronizar(&self, soquete: &mut Soquete, salas: &mut Salas) -> bool {
        let canal = self.canal.borrow().clone();
        let voz = self.sala_de_voz.borrow().clone();
        sincronizar_sala(
            soquete,
            &mut salas.canal,
            canal,
            "leave_channel",
            "join_channel",
        )
        .await
            && sincronizar_sala(soquete, &mut salas.voz, voz, "voice_leave", "voice_join").await
            && self
                .digitando
                .sincronizar(soquete, &mut salas.anunciado)
                .await
    }

    fn receber(&self, nome: &str, dados: Value) {
        let aviso = match nome {
            EVENTO_DE_MENSAGEM => serde_json::from_value::<NovaMensagemRemota>(dados)
                .ok()
                .map(|nova| MensagemAoVivo {
                    canal: nova.channel_id,
                    tipo: TipoDeAviso::Nova,
                    mensagem: nova.mensagem.into(),
                }),
            EVENTO_DE_EDICAO => serde_json::from_value::<EdicaoRemota>(dados)
                .ok()
                .map(|editada| MensagemAoVivo {
                    canal: editada.channel_id,
                    tipo: TipoDeAviso::Editada,
                    mensagem: Mensagem {
                        id: editada.message_id,
                        conteudo: editada.content,
                        editada: true,
                        ..Mensagem::default()
                    },
                }),
            EVENTO_DE_REMOCAO => {
                serde_json::from_value::<RemocaoRemota>(dados)
                    .ok()
                    .map(|apagada| MensagemAoVivo {
                        canal: apagada.channel_id,
                        tipo: TipoDeAviso::Apagada,
                        mensagem: Mensagem {
                            id: apagada.message_id,
                            ..Mensagem::default()
                        },
                    })
            }
            fixadas::EVENTO => fixadas::aviso(dados),
            leituras::EVENTO => leituras::aviso(dados),
            EVENTO_DE_PRESENCA => {
                self.avisar_presenca(dados);
                None
            }
            voz_ao_vivo::EVENTO => {
                if let Some(presente) = voz_ao_vivo::aviso(dados) {
                    (self.presenca_de_voz)(presente);
                }
                None
            }
            perfil_ao_vivo::EVENTO => {
                if let Some(mudou) = perfil_ao_vivo::aviso(dados) {
                    (self.perfil)(mudou);
                }
                None
            }
            _ => {
                self.digitando.receber(nome, &dados);
                sussurros_ao_vivo::aviso(nome, dados)
            }
        };
        if let Some(aviso) = aviso {
            self.entregar(nome, aviso);
        }
    }

    fn entregar(&self, nome: &str, aviso: MensagemAoVivo) {
        if nome == sussurros_ao_vivo::EVENTO_DE_MENSAGEM {
            (self.emitir)(MensagemAoVivo {
                tipo: TipoDeAviso::ChegouAgora,
                ..aviso.clone()
            });
        }
        (self.emitir)(aviso);
    }

    fn avisar_presenca(&self, dados: Value) {
        if let Ok(remota) = serde_json::from_value::<PresencaRemota>(dados) {
            (self.presenca)(PresencaAoVivo {
                tipo: TipoDePresenca::Mudou,
                pessoa: remota.user_id,
                online: remota.status != PRESENCA_OFFLINE,
            });
        }
    }

    fn recuperar(
        &self,
        canal: String,
        ultima_pagina: impl Future<Output = Result<PaginaDeMensagens, ErroDeAcesso>> + Send + 'static,
    ) {
        let emitir = Arc::clone(&self.emitir);
        tokio::spawn(async move {
            let Ok(pagina) = ultima_pagina.await else {
                return;
            };
            for mensagem in pagina.mensagens {
                emitir(MensagemAoVivo {
                    canal: canal.clone(),
                    tipo: TipoDeAviso::Nova,
                    mensagem,
                });
            }
        });
    }
}

static CANAL_ABERTO: LazyLock<watch::Sender<Option<String>>> =
    LazyLock::new(|| watch::channel(None).0);
static SUSSURRO_ABERTO: LazyLock<watch::Sender<Option<String>>> =
    LazyLock::new(|| watch::channel(None).0);
static TAREFA: Mutex<Option<AbortHandle>> = Mutex::new(None);
type DestinoDaPresenca = Box<dyn Fn(PresencaAoVivo) + Send>;

static AVISO_DE_PRESENCA: Mutex<Option<DestinoDaPresenca>> = Mutex::new(None);

fn tarefa() -> MutexGuard<'static, Option<AbortHandle>> {
    TAREFA.lock().unwrap_or_else(PoisonError::into_inner)
}

fn emitir_presenca(aviso: PresencaAoVivo) {
    let destino = AVISO_DE_PRESENCA
        .lock()
        .unwrap_or_else(PoisonError::into_inner);
    if let Some(destino) = destino.as_ref() {
        destino(aviso);
    }
}

fn endereco_do_socket() -> String {
    let base = endereco("/socket.io/?EIO=4&transport=websocket");
    match base.strip_prefix("http") {
        Some(resto) => format!("ws{resto}"),
        None => base,
    }
}

pub async fn iniciar_ao_vivo(avisar: impl Fn(MensagemAoVivo) + Send + Sync + 'static) {
    parar_ao_vivo();
    let laco = Laco {
        url: endereco_do_socket(),
        canal: CANAL_ABERTO.subscribe(),
        sussurro: SUSSURRO_ABERTO.subscribe(),
        sala_de_voz: SALA_DE_VOZ.subscribe(),
        emitir: Arc::new(avisar),
        presenca: Arc::new(emitir_presenca),
        presenca_de_voz: Arc::new(voz_ao_vivo::emitir),
        perfil: Arc::new(perfil_ao_vivo::emitir),
        digitando: Digitando::ligado(),
        tempos: TEMPOS,
    };
    *tarefa() = Some(tokio::spawn(laco.manter()).abort_handle());
}

pub fn iniciar_presenca(avisar: impl Fn(PresencaAoVivo) + Send + 'static) {
    *AVISO_DE_PRESENCA
        .lock()
        .unwrap_or_else(PoisonError::into_inner) = Some(Box::new(avisar));
}

pub fn parar_ao_vivo() {
    if let Some(aberta) = tarefa().take() {
        aberta.abort();
    }
    CANAL_ABERTO.send_replace(None);
    SUSSURRO_ABERTO.send_replace(None);
    SALA_DE_VOZ.send_replace(None);
    digitando::esquecer();
}

pub fn acompanhar_canal(canal: Option<String>) {
    CANAL_ABERTO.send_replace(canal);
}

pub fn acompanhar_sussurro(conversa: Option<String>) {
    SUSSURRO_ABERTO.send_replace(conversa);
}

#[cfg(test)]
mod testes {
    use std::sync::atomic::{AtomicUsize, Ordering};

    use futures_util::SinkExt;
    use tokio::net::{TcpListener, TcpStream};
    use tokio::task::JoinHandle;
    use tokio_tungstenite::{accept_async, WebSocketStream};

    use super::*;
    use crate::acesso::apoio::{esperar_ate, preparar};
    use crate::api::anexos::AnexoDoOriginal;
    use crate::api::digitando::{Digitacao, Escrita};
    use crate::api::mensagens::Referencia;
    use crate::api::sessao::sair;
    use crate::servidor_falso::{Recebido, Resposta};

    type Servidor = WebSocketStream<TcpStream>;
    type Anotados = Arc<Mutex<Vec<String>>>;
    type Emitidas = Arc<Mutex<Vec<MensagemAoVivo>>>;
    type Presencas = Arc<Mutex<Vec<PresencaAoVivo>>>;
    type AvisosDeVoz = Arc<Mutex<Vec<PresencaDeVoz>>>;
    type Perfis = Arc<Mutex<Vec<PerfilAoVivo>>>;
    type Canetas = (watch::Sender<Option<Escrita>>, watch::Sender<Vec<String>>);
    type Digitacoes = Arc<Mutex<Vec<Digitacao>>>;

    const QUEM_ESCREVE: &str =
        r#"42["user_typing",{"userId":"u2","username":"outra","channelId":"c0"}]"#;

    const ABERTURA: &str = r#"0{"sid":"s1","upgrades":[],"pingInterval":25000,"pingTimeout":20000,"maxPayload":1000000}"#;
    const ABERTURA_CURTA: &str =
        r#"0{"sid":"s1","upgrades":[],"pingInterval":30,"pingTimeout":30,"maxPayload":1000000}"#;
    const ADMITIDO: &str = r#"40{"sid":"s1"}"#;
    const NEGADO: &str = r#"44{"message":"INVALID_TOKEN"}"#;
    const JOIN_C0: &str = r#"42["join_channel","c0"]"#;
    const JOIN_C1: &str = r#"42["join_channel","c1"]"#;
    const LEAVE_C0: &str = r#"42["leave_channel","c0"]"#;
    const LEAVE_C1: &str = r#"42["leave_channel","c1"]"#;
    const JOIN_V1: &str = r#"42["voice_join","v1"]"#;
    const JOIN_V2: &str = r#"42["voice_join","v2"]"#;
    const LEAVE_V1: &str = r#"42["voice_leave","v1"]"#;
    const KEEPALIVE_V1: &str = r#"42["voice_keepalive","v1"]"#;
    const HEARTBEAT: &str = r#"42["heartbeat"]"#;
    const VOZ_ENTROU: &str =
        r#"42["voice_presence",{"channelId":"v1","userId":"u2","joined":true}]"#;
    const VOZ_SAIU: &str =
        r#"42["voice_presence",{"channelId":"v1","userId":"u2","joined":false}]"#;
    const VOZ_SEM_PESSOA: &str = r#"42["voice_presence",{"channelId":"v1","joined":true}]"#;
    const PERFIL_MUDOU: &str = r#"42["profile_updated",{"userId":"u2","publico":{"username":"ana","displayName":"Ana Souza","avatarUrl":"https://cdn.exemplo/ana.webp","displayFont":null}}]"#;
    const PERFIL_SEM_PUBLICO: &str = r#"42["profile_updated",{"userId":"u2"}]"#;
    const FIXADA: &str =
        r#"42["message_pinned",{"messageId":"m7","channelId":"c0","pinned":true}]"#;
    const DESAFIXADA: &str =
        r#"42["message_pinned",{"messageId":"m7","channelId":"c0","pinned":false}]"#;
    const FIXADA_SEM_ESTADO: &str = r#"42["message_pinned",{"messageId":"m7","channelId":"c0"}]"#;
    const OUTRO_EVENTO: &str = r#"42["typing_start",{"userId":"u2","channelId":"c0"}]"#;
    const PRESENCA_ONLINE: &str = r#"42["presence_update",{"userId":"u2","status":"ONLINE"}]"#;
    const PRESENCA_AUSENTE: &str = r#"42["presence_update",{"userId":"u3","status":"IDLE"}]"#;
    const PRESENCA_OCUPADA: &str = r#"42["presence_update",{"userId":"u4","status":"DND"}]"#;
    const PRESENCA_OFFLINE_DE_U2: &str =
        r#"42["presence_update",{"userId":"u2","status":"OFFLINE"}]"#;
    const PRESENCA_SEM_ESTADO: &str = r#"42["presence_update",{"userId":"u5"}]"#;
    const PRESENCA_SEM_PESSOA: &str = r#"42["presence_update",{"status":"ONLINE"}]"#;
    const SEM_AUTOR: &str = r#"42["new_message",{"id":"m8","channelId":"c0","content":"x","createdAt":"2026-12-06T10:00:00.000Z"}]"#;
    const MENSAGEM_EDITADA: &str = r#"42["message_edited",{"messageId":"m7","content":"editada","channelId":"c0","edited":true}]"#;
    const MENSAGEM_APAGADA: &str = r#"42["message_deleted",{"messageId":"m7","channelId":"c0"}]"#;
    const EDICAO_SEM_ID: &str =
        r#"42["message_edited",{"content":"x","channelId":"c0","edited":true}]"#;
    const EDICAO_SEM_TEXTO: &str =
        r#"42["message_edited",{"messageId":"m7","channelId":"c0","edited":true}]"#;
    const REMOCAO_SEM_CANAL: &str = r#"42["message_deleted",{"messageId":"m7"}]"#;
    const MENSAGEM_NOVA: &str = r#"42["new_message",{"id":"m9","channelId":"c0","content":"ao vivo",
        "createdAt":"2026-12-06T10:00:00.000Z","edited":false,"reactions":[],"mentions":[],"clientNonce":"r1",
        "author":{"id":"u2","username":"outra","displayName":"Outra Pessoa","avatarUrl":"https://cdn.exemplo/outra.webp"}}]"#;
    const MENSAGEM_EM_RESPOSTA: &str = r#"42["new_message",{"id":"m10","channelId":"c0","content":"concordo",
        "createdAt":"2026-12-06T10:01:00.000Z","edited":false,"reactions":[],"mentions":[],"clientNonce":null,
        "author":{"id":"u2","username":"outra","displayName":"Outra Pessoa","avatarUrl":null},
        "replyTo":{"id":"m1","content":"bom dia","authorId":"u1","authorName":"Pessoa de Teste",
                   "authorAvatar":null,"authorFont":null,"anexoDoOriginal":"image"}}]"#;
    const PAGINA: &str = r#"{"data":{"items":[
        {"id":"m1","content":"bom dia","createdAt":"2026-12-06T09:00:00.000Z",
         "author":{"id":"u1","username":"pessoa","displayName":"Pessoa de Teste","avatarUrl":null}},
        {"id":"m2","content":"oi","createdAt":"2026-12-06T09:01:30.000Z",
         "author":{"id":"u2","username":"outra","displayName":null,"avatarUrl":null}}
    ],"nextCursor":null,"hasMore":false}}"#;
    const SUSSURRO_NOVO: &str = r#"42["new_dm",{"id":"m5","conversationId":"d1","content":"em segredo",
        "createdAt":"2026-12-14T10:00:00.000Z","attachments":[],
        "author":{"id":"u2","username":"outra","displayName":"Outra Pessoa","avatarUrl":null}}]"#;
    const SUSSURRO_SEM_AUTOR: &str = r#"42["new_dm",{"id":"m6","conversationId":"d1","content":"ligação","createdAt":"2026-12-14T10:01:00.000Z"}]"#;
    const SUSSURRO_APAGADO: &str = r#"42["dm_deleted",{"messageId":"m5","conversationId":"d1"}]"#;
    const PAGINA_VAZIA: &str = r#"{"data":{"items":[],"nextCursor":null,"hasMore":false}}"#;
    const RENOVADOS: &str = r#"{"data":{"accessToken":"novo","refreshToken":"renovacao-nova"}}"#;
    const RECUSADO: &str = r#"{"error":"recusado"}"#;
    const LIMITE_DE_LEITURA: Duration = Duration::from_secs(3);
    const PAUSA_DE_CONFERENCIA: Duration = Duration::from_millis(80);
    const TEMPOS_DE_TESTE: Tempos = Tempos {
        abertura: Duration::from_secs(2),
        silencio: Duration::from_secs(10),
        presenca: Duration::from_secs(10),
        espera_inicial: Duration::from_millis(10),
        espera_maxima: Duration::from_millis(40),
    };

    fn api_dos_canais(recebido: &Recebido) -> Resposta {
        match (recebido.metodo.as_str(), recebido.caminho.as_str()) {
            ("GET", "/api/channels/c1/messages?limit=50") => Resposta::com(200, PAGINA),
            ("GET", "/api/channels/c0/messages?limit=50") => Resposta::com(200, PAGINA_VAZIA),
            ("GET", "/api/dm/d1/messages?limit=50") => Resposta::com(200, PAGINA),
            ("POST", "/api/auth/refresh") => Resposta::com(200, RENOVADOS),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn mensagem_nova() -> MensagemAoVivo {
        MensagemAoVivo {
            canal: "c0".into(),
            tipo: TipoDeAviso::Nova,
            mensagem: Mensagem {
                mencoes: Vec::new(),
                recibo: Some("r1".into()),
                id: "m9".into(),
                autor: "Outra Pessoa".into(),
                autor_id: "u2".into(),
                avatar: Some("https://cdn.exemplo/outra.webp".into()),
                conteudo: "ao vivo".into(),
                criada_em: "2026-12-06T10:00:00.000Z".into(),
                editada: false,
                fixada: false,
                responde_a: None,
                anexos: vec![],
            },
        }
    }

    fn mensagem_editada() -> MensagemAoVivo {
        MensagemAoVivo {
            canal: "c0".into(),
            tipo: TipoDeAviso::Editada,
            mensagem: Mensagem {
                id: "m7".into(),
                conteudo: "editada".into(),
                editada: true,
                ..Mensagem::default()
            },
        }
    }

    fn mensagem_apagada() -> MensagemAoVivo {
        MensagemAoVivo {
            canal: "c0".into(),
            tipo: TipoDeAviso::Apagada,
            mensagem: Mensagem {
                id: "m7".into(),
                ..Mensagem::default()
            },
        }
    }

    async fn dizer(soquete: &mut Servidor, texto: &str) {
        soquete.send(Message::text(texto)).await.unwrap();
    }

    async fn ouvir(soquete: &mut Servidor, anotados: &Anotados) -> Option<String> {
        loop {
            let quadro = timeout(LIMITE_DE_LEITURA, soquete.next())
                .await
                .ok()??
                .ok()?;
            if let Message::Text(texto) = quadro {
                let texto = texto.as_str().to_owned();
                anotados.lock().unwrap().push(texto.clone());
                return Some(texto);
            }
        }
    }

    async fn ouvir_tudo(soquete: &mut Servidor, anotados: &Anotados) {
        while ouvir(soquete, anotados).await.is_some() {}
    }

    async fn receber_conexao(
        soquete: &mut Servidor,
        anotados: &Anotados,
        abertura: &str,
        aceito: &str,
    ) -> bool {
        dizer(soquete, abertura).await;
        let Some(pedido) = ouvir(soquete, anotados).await else {
            return false;
        };
        if pedido == quadro_de_conexao(aceito) {
            dizer(soquete, ADMITIDO).await;
            return true;
        }
        dizer(soquete, NEGADO).await;
        false
    }

    async fn soquete_falso<F, Fut>(roteiro: F) -> (String, Arc<AtomicUsize>)
    where
        F: Fn(Servidor, usize) -> Fut + Send + Sync + 'static,
        Fut: Future<Output = ()> + Send + 'static,
    {
        let ouvinte = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!(
            "ws://{}/socket.io/?EIO=4&transport=websocket",
            ouvinte.local_addr().unwrap()
        );
        let conexoes = Arc::new(AtomicUsize::new(0));
        let contadas = Arc::clone(&conexoes);
        let roteiro = Arc::new(roteiro);
        tokio::spawn(async move {
            while let Ok((conexao, _)) = ouvinte.accept().await {
                let numero = contadas.fetch_add(1, Ordering::SeqCst);
                let roteiro = Arc::clone(&roteiro);
                tokio::spawn(async move {
                    if let Ok(soquete) = accept_async(conexao).await {
                        roteiro(soquete, numero).await;
                    }
                });
            }
        });
        (url, conexoes)
    }

    struct Execucao {
        canal: watch::Sender<Option<String>>,
        _sussurro: watch::Sender<Option<String>>,
        voz: watch::Sender<Option<String>>,
        emitidas: Emitidas,
        presencas: Presencas,
        avisos_de_voz: AvisosDeVoz,
        perfis: Perfis,
        canetas: Canetas,
        digitacoes: Digitacoes,
        tarefa: JoinHandle<()>,
    }

    impl Execucao {
        fn emitidas(&self) -> Vec<MensagemAoVivo> {
            self.emitidas.lock().unwrap().clone()
        }

        fn presencas(&self) -> Vec<PresencaAoVivo> {
            self.presencas.lock().unwrap().clone()
        }

        fn avisos_de_voz(&self) -> Vec<PresencaDeVoz> {
            self.avisos_de_voz.lock().unwrap().clone()
        }

        fn perfis(&self) -> Vec<PerfilAoVivo> {
            self.perfis.lock().unwrap().clone()
        }

        fn digitacoes(&self) -> Vec<Digitacao> {
            self.digitacoes.lock().unwrap().clone()
        }
    }

    impl Drop for Execucao {
        fn drop(&mut self) {
            self.tarefa.abort();
        }
    }

    fn digitacao_de_teste() -> (Canetas, Digitacoes, Digitando) {
        let (escrita, escrita_lida) = watch::channel(None);
        let (sussurros, sussurros_lidos) = watch::channel(Vec::new());
        let digitacoes = Digitacoes::default();
        let coletor = Arc::clone(&digitacoes);
        let digitando = Digitando::novo(escrita_lida, sussurros_lidos, move |aviso| {
            coletor.lock().unwrap().push(aviso)
        });
        ((escrita, sussurros), digitacoes, digitando)
    }

    fn lancar(
        url: &str,
        tempos: Tempos,
        receptor: watch::Receiver<Option<String>>,
        sussurro_aberto: watch::Receiver<Option<String>>,
        voz_aberta: watch::Receiver<Option<String>>,
        digitando: Digitando,
    ) -> (Emitidas, Presencas, AvisosDeVoz, Perfis, JoinHandle<()>) {
        let emitidas = Emitidas::default();
        let coletor = Arc::clone(&emitidas);
        let presencas = Presencas::default();
        let coletor_de_presenca = Arc::clone(&presencas);
        let avisos_de_voz = AvisosDeVoz::default();
        let coletor_de_voz = Arc::clone(&avisos_de_voz);
        let perfis = Perfis::default();
        let coletor_de_perfil = Arc::clone(&perfis);
        let laco = Laco {
            url: url.into(),
            canal: receptor,
            sussurro: sussurro_aberto,
            sala_de_voz: voz_aberta,
            emitir: Arc::new(move |mensagem| coletor.lock().unwrap().push(mensagem)),
            presenca: Arc::new(move |aviso| coletor_de_presenca.lock().unwrap().push(aviso)),
            presenca_de_voz: Arc::new(move |aviso| coletor_de_voz.lock().unwrap().push(aviso)),
            perfil: Arc::new(move |aviso| coletor_de_perfil.lock().unwrap().push(aviso)),
            digitando,
            tempos,
        };
        (
            emitidas,
            presencas,
            avisos_de_voz,
            perfis,
            tokio::spawn(laco.manter()),
        )
    }

    fn executar(url: &str, tempos: Tempos, canal: Option<&str>) -> Execucao {
        executar_com_sussurro(url, tempos, canal, None)
    }

    fn executar_com_sussurro(
        url: &str,
        tempos: Tempos,
        canal: Option<&str>,
        sussurro: Option<&str>,
    ) -> Execucao {
        let (canal, receptor) = watch::channel(canal.map(str::to_owned));
        let (sussurro, sussurro_aberto) = watch::channel(sussurro.map(str::to_owned));
        let (voz, voz_aberta) = watch::channel(None);
        let (canetas, digitacoes, digitando) = digitacao_de_teste();
        let (emitidas, presencas, avisos_de_voz, perfis, tarefa) = lancar(
            url,
            tempos,
            receptor,
            sussurro_aberto,
            voz_aberta,
            digitando,
        );
        Execucao {
            canal,
            _sussurro: sussurro,
            voz,
            emitidas,
            presencas,
            avisos_de_voz,
            perfis,
            canetas,
            digitacoes,
            tarefa,
        }
    }

    fn anotados_agora(anotados: &Anotados) -> Vec<String> {
        anotados.lock().unwrap().clone()
    }

    #[tokio::test]
    async fn endereco_do_socket_troca_o_esquema_e_aponta_para_o_socketio() {
        let (_serie, servidor) = preparar(api_dos_canais).await;
        assert_eq!(
            endereco_do_socket(),
            format!(
                "ws{}/socket.io/?EIO=4&transport=websocket",
                servidor.endereco.strip_prefix("http").unwrap()
            )
        );
        std::env::set_var("ASTRA_API", "https://exemplo.test/");
        assert_eq!(
            endereco_do_socket(),
            "wss://exemplo.test/socket.io/?EIO=4&transport=websocket"
        );
    }

    #[tokio::test]
    async fn mensagem_nova_do_canal_aberto_chega_com_autor_e_hora() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                ouvir(&mut soquete, &anotados).await;
                dizer(&mut soquete, OUTRO_EVENTO).await;
                dizer(&mut soquete, SEM_AUTOR).await;
                dizer(&mut soquete, EDICAO_SEM_ID).await;
                dizer(&mut soquete, EDICAO_SEM_TEXTO).await;
                dizer(&mut soquete, REMOCAO_SEM_CANAL).await;
                dizer(&mut soquete, MENSAGEM_NOVA).await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, Some("c0"));
        esperar_ate(|| !execucao.emitidas().is_empty()).await;
        assert_eq!(execucao.emitidas(), vec![mensagem_nova()]);
        assert_eq!(
            anotados_agora(&anotados),
            vec![quadro_de_conexao("velho"), JOIN_C0.to_owned()]
        );
    }

    #[tokio::test]
    async fn sussurro_novo_e_apagado_chegam_sem_entrar_em_sala_nenhuma() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                dizer(&mut soquete, SUSSURRO_SEM_AUTOR).await;
                dizer(&mut soquete, SUSSURRO_NOVO).await;
                dizer(&mut soquete, SUSSURRO_APAGADO).await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| execucao.emitidas().len() == 3).await;
        let avisos: Vec<(String, TipoDeAviso, String)> = execucao
            .emitidas()
            .into_iter()
            .map(|aviso| (aviso.canal, aviso.tipo, aviso.mensagem.id))
            .collect();
        assert_eq!(
            avisos,
            vec![
                ("d1".to_owned(), TipoDeAviso::ChegouAgora, "m5".to_owned()),
                ("d1".to_owned(), TipoDeAviso::Nova, "m5".to_owned()),
                ("d1".to_owned(), TipoDeAviso::Apagada, "m5".to_owned()),
            ]
        );
        assert_eq!(anotados_agora(&anotados), vec![quadro_de_conexao("velho")]);
    }

    #[tokio::test]
    async fn conexao_perdida_recupera_a_ultima_pagina_do_sussurro_aberto_sem_entrar_em_sala() {
        let (_serie, api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, numero| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                if numero == 0 {
                    let _ = soquete.close(None).await;
                    return;
                }
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar_com_sussurro(&url, TEMPOS_DE_TESTE, None, Some("d1"));
        esperar_ate(|| execucao.emitidas().len() == 4).await;
        assert_eq!(conexoes.load(Ordering::SeqCst), 2);
        assert_eq!(api.quantos("GET", "/api/dm/d1/messages?limit=50"), 2);
        assert!(execucao
            .emitidas()
            .iter()
            .all(|aviso| aviso.canal == "d1" && aviso.tipo == TipoDeAviso::Nova));
        assert_eq!(
            anotados_agora(&anotados),
            vec![quadro_de_conexao("velho"), quadro_de_conexao("velho")]
        );
    }

    #[tokio::test]
    async fn resposta_nova_do_canal_aberto_chega_com_a_referencia_do_original() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                ouvir(&mut soquete, &anotados).await;
                dizer(&mut soquete, MENSAGEM_EM_RESPOSTA).await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, Some("c0"));
        esperar_ate(|| !execucao.emitidas().is_empty()).await;
        let referencia = execucao.emitidas()[0].mensagem.responde_a.clone();
        assert_eq!(
            referencia,
            Some(Referencia {
                id: "m1".into(),
                autor: "Pessoa de Teste".into(),
                resumo: "bom dia".into(),
                anexo_do_original: Some(AnexoDoOriginal::Imagem),
            })
        );
    }

    #[tokio::test]
    async fn edicao_e_remocao_do_canal_aberto_chegam_com_o_id_e_o_texto_novo() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                ouvir(&mut soquete, &anotados).await;
                dizer(&mut soquete, MENSAGEM_EDITADA).await;
                dizer(&mut soquete, MENSAGEM_APAGADA).await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, Some("c0"));
        esperar_ate(|| execucao.emitidas().len() == 2).await;
        assert_eq!(
            execucao.emitidas(),
            vec![mensagem_editada(), mensagem_apagada()]
        );
    }

    #[tokio::test]
    async fn fixar_e_desafixar_no_canal_aberto_chegam_com_o_id_e_o_novo_estado() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                ouvir(&mut soquete, &anotados).await;
                dizer(&mut soquete, FIXADA_SEM_ESTADO).await;
                dizer(&mut soquete, FIXADA).await;
                dizer(&mut soquete, DESAFIXADA).await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, Some("c0"));
        esperar_ate(|| execucao.emitidas().len() == 2).await;
        let esperada = |fixada| MensagemAoVivo {
            canal: "c0".into(),
            tipo: TipoDeAviso::Fixacao,
            mensagem: Mensagem {
                id: "m7".into(),
                fixada,
                ..Mensagem::default()
            },
        };
        assert_eq!(execucao.emitidas(), vec![esperada(true), esperada(false)]);
    }

    #[tokio::test]
    async fn ping_do_servidor_e_respondido_com_pong() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                dizer(&mut soquete, "2").await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let _execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| anotados_agora(&anotados).len() == 2).await;
        assert_eq!(
            anotados_agora(&anotados),
            vec![quadro_de_conexao("velho"), "3".to_owned()]
        );
    }

    #[tokio::test]
    async fn escrever_avisa_o_servidor_depois_das_salas_e_quem_escreve_chega() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                while let Some(quadro) = ouvir(&mut soquete, &anotados).await {
                    if quadro.contains("typing_start") {
                        dizer(&mut soquete, QUEM_ESCREVE).await;
                    }
                }
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, Some("c0"));
        let (escrita, sussurros) = &execucao.canetas;
        esperar_ate(|| anotados_agora(&anotados).len() == 2).await;
        sussurros.send_replace(vec!["d1".into()]);
        esperar_ate(|| anotados_agora(&anotados).len() == 3).await;
        escrita.send_replace(Some(Escrita::nova("c0".into(), false)));
        esperar_ate(|| !execucao.digitacoes().is_empty()).await;
        escrita.send_replace(None);
        esperar_ate(|| anotados_agora(&anotados).len() == 5).await;
        assert_eq!(
            anotados_agora(&anotados),
            vec![
                quadro_de_conexao("velho"),
                JOIN_C0.to_owned(),
                r#"42["join_dm","d1"]"#.to_owned(),
                r#"42["typing_start","c0"]"#.to_owned(),
                r#"42["typing_stop","c0"]"#.to_owned(),
            ]
        );
        assert_eq!(
            execucao.digitacoes(),
            vec![Digitacao {
                conversa: "c0".into(),
                pessoa: "u2".into(),
                nome: "outra".into(),
                escrevendo: true,
            }]
        );
    }

    #[tokio::test]
    async fn canal_trocado_com_a_conexao_aberta_sai_do_antigo_e_entra_no_novo() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    ouvir_tudo(&mut soquete, &anotados).await;
                }
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| !anotados_agora(&anotados).is_empty()).await;
        execucao.canal.send_replace(Some("c1".into()));
        esperar_ate(|| anotados_agora(&anotados).len() == 2).await;
        execucao.canal.send_replace(Some("c1".into()));
        tokio::time::sleep(PAUSA_DE_CONFERENCIA).await;
        execucao.canal.send_replace(Some("c0".into()));
        esperar_ate(|| anotados_agora(&anotados).len() == 4).await;
        execucao.canal.send_replace(None);
        esperar_ate(|| anotados_agora(&anotados).len() == 5).await;
        assert_eq!(
            anotados_agora(&anotados),
            vec![
                quadro_de_conexao("velho"),
                JOIN_C1.to_owned(),
                LEAVE_C1.to_owned(),
                JOIN_C0.to_owned(),
                LEAVE_C0.to_owned()
            ]
        );
    }

    #[tokio::test]
    async fn presenca_e_enviada_no_intervalo_para_manter_a_pessoa_online() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    ouvir_tudo(&mut soquete, &anotados).await;
                }
            }
        })
        .await;
        let tempos = Tempos {
            presenca: Duration::from_millis(30),
            ..TEMPOS_DE_TESTE
        };
        let _execucao = executar(&url, tempos, None);
        esperar_ate(|| anotados_agora(&anotados).len() >= 3).await;
        assert_eq!(
            anotados_agora(&anotados)[..3],
            [
                quadro_de_conexao("velho"),
                r#"42["heartbeat"]"#.to_owned(),
                r#"42["heartbeat"]"#.to_owned()
            ]
        );
    }

    #[tokio::test]
    async fn conexao_perdida_reconecta_entra_no_canal_de_novo_e_recupera_a_ultima_pagina() {
        let (_serie, api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, numero| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                if numero == 0 {
                    ouvir(&mut soquete, &anotados).await;
                    let _ = soquete.close(None).await;
                    return;
                }
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, Some("c1"));
        esperar_ate(|| execucao.emitidas().len() == 4).await;
        assert_eq!(conexoes.load(Ordering::SeqCst), 2);
        assert_eq!(
            anotados_agora(&anotados),
            vec![
                quadro_de_conexao("velho"),
                JOIN_C1.to_owned(),
                quadro_de_conexao("velho"),
                JOIN_C1.to_owned()
            ]
        );
        assert_eq!(api.quantos("GET", "/api/channels/c1/messages?limit=50"), 2);
        let mut ids: Vec<String> = execucao
            .emitidas()
            .into_iter()
            .map(|aviso| aviso.mensagem.id)
            .collect();
        ids.sort();
        assert_eq!(ids, ["m1", "m1", "m2", "m2"]);
    }

    #[tokio::test]
    async fn token_recusado_renova_a_sessao_e_conecta_com_o_novo() {
        let (_serie, api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if receber_conexao(&mut soquete, &anotados, ABERTURA, "novo").await {
                    ouvir_tudo(&mut soquete, &anotados).await;
                }
            }
        })
        .await;
        let _execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| anotados_agora(&anotados).len() == 2).await;
        assert_eq!(
            anotados_agora(&anotados),
            vec![quadro_de_conexao("velho"), quadro_de_conexao("novo")]
        );
        assert_eq!(api.quantos("POST", "/api/auth/refresh"), 1);
        assert_eq!(conexoes.load(Ordering::SeqCst), 2);
    }

    #[tokio::test]
    async fn sessao_renovada_reconecta_na_hora_sem_esperar_o_recuo() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if receber_conexao(&mut soquete, &anotados, ABERTURA, "novo").await {
                    ouvir_tudo(&mut soquete, &anotados).await;
                }
            }
        })
        .await;
        let tempos = Tempos {
            espera_inicial: Duration::from_secs(30),
            espera_maxima: Duration::from_secs(30),
            ..TEMPOS_DE_TESTE
        };
        let _execucao = executar(&url, tempos, None);
        esperar_ate(|| anotados_agora(&anotados).len() == 2).await;
        assert_eq!(
            anotados_agora(&anotados),
            vec![quadro_de_conexao("velho"), quadro_de_conexao("novo")]
        );
    }

    #[tokio::test]
    async fn servidor_que_recusa_mesmo_com_token_novo_nao_e_martelado() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                receber_conexao(&mut soquete, &anotados, ABERTURA, "nunca").await;
            }
        })
        .await;
        let tempos = Tempos {
            espera_inicial: Duration::from_millis(200),
            espera_maxima: Duration::from_secs(5),
            ..TEMPOS_DE_TESTE
        };
        let _execucao = executar(&url, tempos, None);
        tokio::time::sleep(Duration::from_secs(1)).await;
        assert!(conexoes.load(Ordering::SeqCst) <= 8);
        assert!(conexoes.load(Ordering::SeqCst) >= 4);
    }

    #[tokio::test]
    async fn recuo_volta_ao_inicial_depois_de_uma_conexao_que_deu_certo() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let momentos = Arc::new(Mutex::new(Vec::new()));
        let marcados = Arc::clone(&momentos);
        let (url, _) = soquete_falso(move |mut soquete, numero| {
            let anotados = Arc::clone(&do_servidor);
            let marcados = Arc::clone(&marcados);
            async move {
                marcados.lock().unwrap().push(Instant::now());
                match numero {
                    0 => {}
                    1 => {
                        receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await;
                    }
                    _ => {
                        if receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                            ouvir_tudo(&mut soquete, &anotados).await;
                        }
                    }
                }
            }
        })
        .await;
        let tempos = Tempos {
            espera_inicial: Duration::from_millis(300),
            espera_maxima: Duration::from_secs(5),
            ..TEMPOS_DE_TESTE
        };
        let _execucao = executar(&url, tempos, None);
        esperar_ate(|| momentos.lock().unwrap().len() >= 3).await;
        let momentos = momentos.lock().unwrap().clone();
        assert!(momentos.len() >= 3);
        assert!(momentos[2] - momentos[1] < Duration::from_millis(450));
    }

    #[tokio::test]
    async fn nova_recusa_depois_de_uma_conexao_boa_tambem_reconecta_na_hora() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let momentos = Arc::new(Mutex::new(Vec::new()));
        let marcados = Arc::clone(&momentos);
        let (url, _) = soquete_falso(move |mut soquete, numero| {
            let anotados = Arc::clone(&do_servidor);
            let marcados = Arc::clone(&marcados);
            async move {
                marcados.lock().unwrap().push(Instant::now());
                let aceito = if numero == 0 || numero == 2 {
                    "nunca"
                } else {
                    "novo"
                };
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, aceito).await {
                    return;
                }
                if numero == 1 {
                    return;
                }
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let tempos = Tempos {
            espera_inicial: Duration::from_millis(300),
            espera_maxima: Duration::from_secs(5),
            ..TEMPOS_DE_TESTE
        };
        let _execucao = executar(&url, tempos, None);
        esperar_ate(|| momentos.lock().unwrap().len() >= 4).await;
        let momentos = momentos.lock().unwrap().clone();
        assert!(momentos.len() >= 4);
        assert!(momentos[3] - momentos[2] < Duration::from_millis(250));
    }

    #[tokio::test]
    async fn abertura_do_servidor_amplia_o_prazo_inicial_da_conexao() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    ouvir_tudo(&mut soquete, &anotados).await;
                }
            }
        })
        .await;
        let tempos = Tempos {
            silencio: Duration::from_millis(100),
            ..TEMPOS_DE_TESTE
        };
        let _execucao = executar(&url, tempos, None);
        tokio::time::sleep(Duration::from_millis(500)).await;
        assert_eq!(conexoes.load(Ordering::SeqCst), 1);
    }

    #[tokio::test]
    async fn canal_pedido_antes_de_a_conexao_ser_admitida_so_entra_depois_dela() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                dizer(&mut soquete, ABERTURA).await;
                if ouvir(&mut soquete, &anotados).await.is_none() {
                    return;
                }
                if let Ok(Some(Ok(Message::Text(cedo)))) =
                    timeout(Duration::from_millis(300), soquete.next()).await
                {
                    anotados
                        .lock()
                        .unwrap()
                        .push(format!("CEDO {}", cedo.as_str()));
                }
                dizer(&mut soquete, ADMITIDO).await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| !anotados_agora(&anotados).is_empty()).await;
        execucao.canal.send_replace(Some("c1".into()));
        esperar_ate(|| anotados_agora(&anotados).len() >= 2).await;
        tokio::time::sleep(PAUSA_DE_CONFERENCIA).await;
        assert_eq!(
            anotados_agora(&anotados),
            vec![quadro_de_conexao("velho"), JOIN_C1.to_owned()]
        );
    }

    #[tokio::test]
    async fn quadro_binario_nao_derruba_a_conexao() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                soquete
                    .send(Message::Binary(vec![1, 2, 3].into()))
                    .await
                    .unwrap();
                dizer(&mut soquete, "2").await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let _execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| anotados_agora(&anotados).len() == 2).await;
        assert_eq!(
            anotados_agora(&anotados),
            vec![quadro_de_conexao("velho"), "3".to_owned()]
        );
        assert_eq!(conexoes.load(Ordering::SeqCst), 1);
    }

    #[tokio::test]
    async fn desconexao_pedida_pelo_servidor_reconecta() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, numero| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                if numero == 0 {
                    dizer(&mut soquete, "41").await;
                }
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let _execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| conexoes.load(Ordering::SeqCst) >= 2).await;
        assert_eq!(conexoes.load(Ordering::SeqCst), 2);
    }

    #[tokio::test]
    async fn quadros_dentro_do_prazo_mantem_a_conexao() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA_CURTA, "velho").await {
                    return;
                }
                for _ in 0..15 {
                    dizer(&mut soquete, "2").await;
                    tokio::time::sleep(Duration::from_millis(20)).await;
                }
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let _execucao = executar(&url, TEMPOS_DE_TESTE, None);
        tokio::time::sleep(Duration::from_millis(350)).await;
        assert_eq!(conexoes.load(Ordering::SeqCst), 1);
    }

    #[tokio::test]
    async fn servidor_que_aceita_mas_nao_responde_estoura_o_prazo_de_abertura() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let ouvinte = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!("ws://{}/socket.io/", ouvinte.local_addr().unwrap());
        let aceitas = Arc::new(AtomicUsize::new(0));
        let contadas = Arc::clone(&aceitas);
        tokio::spawn(async move {
            let mut presas = Vec::new();
            while let Ok((conexao, _)) = ouvinte.accept().await {
                contadas.fetch_add(1, Ordering::SeqCst);
                presas.push(conexao);
            }
        });
        let tempos = Tempos {
            abertura: Duration::from_millis(100),
            ..TEMPOS_DE_TESTE
        };
        let _execucao = executar(&url, tempos, None);
        esperar_ate(|| aceitas.load(Ordering::SeqCst) >= 2).await;
        assert!(aceitas.load(Ordering::SeqCst) >= 2);
    }

    #[tokio::test]
    async fn sem_ninguem_para_mudar_o_canal_o_laco_termina() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    ouvir_tudo(&mut soquete, &anotados).await;
                }
            }
        })
        .await;
        let (canal, receptor) = watch::channel(None);
        drop(canal);
        let (_sussurro, sussurro_aberto) = watch::channel(None);
        let (_voz, voz_aberta) = watch::channel(None);
        let (_canetas, _digitacoes, digitando) = digitacao_de_teste();
        let (_emitidas, _presencas, _avisos, _perfis, mut tarefa) = lancar(
            &url,
            TEMPOS_DE_TESTE,
            receptor,
            sussurro_aberto,
            voz_aberta,
            digitando,
        );
        assert!(timeout(LIMITE_DE_LEITURA, &mut tarefa).await.is_ok());
    }

    #[tokio::test]
    async fn renovacao_recusada_encerra_o_laco_sem_tentar_de_novo() {
        let (_serie, _api) = preparar(|_| Resposta::com(401, RECUSADO)).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                receber_conexao(&mut soquete, &anotados, ABERTURA, "nunca").await;
            }
        })
        .await;
        let mut execucao = executar(&url, TEMPOS_DE_TESTE, None);
        assert!(timeout(LIMITE_DE_LEITURA, &mut execucao.tarefa)
            .await
            .is_ok());
        assert_eq!(conexoes.load(Ordering::SeqCst), 1);
        assert_eq!(acesso_atual(), None);
    }

    #[tokio::test]
    async fn silencio_alem_do_combinado_derruba_a_conexao_e_reconecta() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if receber_conexao(&mut soquete, &anotados, ABERTURA_CURTA, "velho").await {
                    ouvir_tudo(&mut soquete, &anotados).await;
                }
            }
        })
        .await;
        let _execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| conexoes.load(Ordering::SeqCst) >= 2).await;
        assert!(conexoes.load(Ordering::SeqCst) >= 2);
    }

    #[tokio::test]
    async fn sem_sessao_o_laco_termina_sem_conectar() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        sair().await;
        let mut execucao = executar("ws://127.0.0.1:1/", TEMPOS_DE_TESTE, None);
        assert!(timeout(LIMITE_DE_LEITURA, &mut execucao.tarefa)
            .await
            .is_ok());
    }

    #[tokio::test]
    async fn parar_aborta_a_tarefa_e_esquece_o_canal_aberto() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let pendente = tokio::spawn(std::future::pending::<()>());
        *tarefa() = Some(pendente.abort_handle());
        acompanhar_canal(Some("c1".into()));
        assert_eq!(*CANAL_ABERTO.borrow(), Some("c1".to_string()));
        acompanhar_sussurro(Some("d1".into()));
        assert_eq!(*SUSSURRO_ABERTO.borrow(), Some("d1".to_string()));
        SALA_DE_VOZ.send_replace(Some("v1".into()));
        parar_ao_vivo();
        assert!(pendente.await.unwrap_err().is_cancelled());
        assert_eq!(*CANAL_ABERTO.borrow(), None);
        assert_eq!(*SUSSURRO_ABERTO.borrow(), None);
        assert_eq!(*SALA_DE_VOZ.borrow(), None);
    }

    fn presenca(pessoa: &str, online: bool) -> PresencaAoVivo {
        PresencaAoVivo {
            tipo: TipoDePresenca::Mudou,
            pessoa: pessoa.into(),
            online,
        }
    }

    fn reconectou() -> PresencaAoVivo {
        PresencaAoVivo {
            tipo: TipoDePresenca::Reconectou,
            pessoa: String::new(),
            online: false,
        }
    }

    #[tokio::test]
    async fn presenca_do_servidor_chega_como_mudanca_e_so_offline_conta_como_offline() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                dizer(&mut soquete, PRESENCA_ONLINE).await;
                dizer(&mut soquete, PRESENCA_AUSENTE).await;
                dizer(&mut soquete, PRESENCA_OCUPADA).await;
                dizer(&mut soquete, PRESENCA_OFFLINE_DE_U2).await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| execucao.presencas().len() == 5).await;
        assert_eq!(
            execucao.presencas(),
            vec![
                reconectou(),
                presenca("u2", true),
                presenca("u3", true),
                presenca("u4", true),
                presenca("u2", false),
            ]
        );
        assert_eq!(execucao.emitidas(), vec![]);
    }

    #[tokio::test]
    async fn presenca_sem_estado_ou_sem_pessoa_e_ignorada() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                dizer(&mut soquete, PRESENCA_SEM_ESTADO).await;
                dizer(&mut soquete, PRESENCA_SEM_PESSOA).await;
                dizer(&mut soquete, OUTRO_EVENTO).await;
                dizer(&mut soquete, PRESENCA_ONLINE).await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| execucao.presencas().len() == 2).await;
        assert_eq!(
            execucao.presencas(),
            vec![reconectou(), presenca("u2", true)]
        );
    }

    #[tokio::test]
    async fn cada_conexao_admitida_avisa_que_reconectou() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, numero| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                if numero == 0 {
                    ouvir(&mut soquete, &anotados).await;
                    let _ = soquete.close(None).await;
                    return;
                }
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, Some("c1"));
        esperar_ate(|| execucao.presencas().len() == 2).await;
        assert_eq!(conexoes.load(Ordering::SeqCst), 2);
        assert_eq!(execucao.presencas(), vec![reconectou(), reconectou()]);
    }

    fn servidor_que_so_ouve(
        anotados: &Anotados,
    ) -> impl Fn(Servidor, usize) -> std::pin::Pin<Box<dyn Future<Output = ()> + Send>>
           + Send
           + Sync
           + 'static {
        let do_servidor = Arc::clone(anotados);
        move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            Box::pin(async move {
                if receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    ouvir_tudo(&mut soquete, &anotados).await;
                }
            })
        }
    }

    #[tokio::test]
    async fn sala_de_voz_pedida_antes_da_admissao_entra_depois_dela_e_sai_ao_ser_encerrada() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let (url, _) = soquete_falso(servidor_que_so_ouve(&anotados)).await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, None);
        execucao.voz.send_replace(Some("v1".into()));
        esperar_ate(|| anotados_agora(&anotados).len() == 2).await;
        execucao.voz.send_replace(None);
        esperar_ate(|| anotados_agora(&anotados).len() == 3).await;
        assert_eq!(
            anotados_agora(&anotados),
            vec![
                quadro_de_conexao("velho"),
                JOIN_V1.to_owned(),
                LEAVE_V1.to_owned()
            ]
        );
    }

    #[tokio::test]
    async fn sala_de_voz_trocada_sai_da_antiga_e_entra_na_nova_e_igual_nao_repete() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let (url, _) = soquete_falso(servidor_que_so_ouve(&anotados)).await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, Some("c0"));
        esperar_ate(|| anotados_agora(&anotados).len() == 2).await;
        execucao.voz.send_replace(Some("v1".into()));
        esperar_ate(|| anotados_agora(&anotados).len() == 3).await;
        execucao.voz.send_replace(Some("v1".into()));
        tokio::time::sleep(PAUSA_DE_CONFERENCIA).await;
        execucao.voz.send_replace(Some("v2".into()));
        esperar_ate(|| anotados_agora(&anotados).len() == 5).await;
        assert_eq!(
            anotados_agora(&anotados),
            vec![
                quadro_de_conexao("velho"),
                JOIN_C0.to_owned(),
                JOIN_V1.to_owned(),
                LEAVE_V1.to_owned(),
                JOIN_V2.to_owned()
            ]
        );
    }

    #[tokio::test]
    async fn conexao_perdida_entra_de_novo_na_sala_de_voz() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, conexoes) = soquete_falso(move |mut soquete, numero| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                if numero == 0 {
                    ouvir(&mut soquete, &anotados).await;
                    let _ = soquete.close(None).await;
                    return;
                }
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, None);
        execucao.voz.send_replace(Some("v1".into()));
        esperar_ate(|| anotados_agora(&anotados).len() == 4).await;
        assert_eq!(conexoes.load(Ordering::SeqCst), 2);
        assert_eq!(
            anotados_agora(&anotados),
            vec![
                quadro_de_conexao("velho"),
                JOIN_V1.to_owned(),
                quadro_de_conexao("velho"),
                JOIN_V1.to_owned()
            ]
        );
    }

    #[tokio::test]
    async fn keepalive_da_voz_acompanha_a_presenca_so_enquanto_a_pessoa_esta_na_sala() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let (url, _) = soquete_falso(servidor_que_so_ouve(&anotados)).await;
        let tempos = Tempos {
            presenca: Duration::from_millis(30),
            ..TEMPOS_DE_TESTE
        };
        let execucao = executar(&url, tempos, None);
        esperar_ate(|| anotados_agora(&anotados).len() >= 2).await;
        execucao.voz.send_replace(Some("v1".into()));
        let depois_da_entrada = |anotados: &Anotados| {
            let todos = anotados_agora(anotados);
            todos
                .iter()
                .position(|quadro| quadro == JOIN_V1)
                .map(|entrada| todos[entrada + 1..].to_vec())
        };
        esperar_ate(|| depois_da_entrada(&anotados).is_some_and(|resto| resto.len() >= 4)).await;
        assert_eq!(
            depois_da_entrada(&anotados).unwrap()[..4],
            [HEARTBEAT, KEEPALIVE_V1, HEARTBEAT, KEEPALIVE_V1]
        );
        execucao.voz.send_replace(None);
        esperar_ate(|| anotados_agora(&anotados).contains(&LEAVE_V1.to_owned())).await;
        let marca = anotados_agora(&anotados).len();
        esperar_ate(|| anotados_agora(&anotados).len() >= marca + 3).await;
        assert!(anotados_agora(&anotados)[marca..]
            .iter()
            .all(|quadro| quadro == HEARTBEAT));
    }

    #[tokio::test]
    async fn perfil_do_servidor_chega_com_pessoa_nome_e_foto_e_o_sem_publico_e_ignorado() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                dizer(&mut soquete, PERFIL_SEM_PUBLICO).await;
                dizer(&mut soquete, PERFIL_MUDOU).await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| !execucao.perfis().is_empty()).await;
        assert_eq!(
            execucao.perfis(),
            vec![PerfilAoVivo {
                pessoa: "u2".into(),
                nome: "Ana Souza".into(),
                avatar: Some("https://cdn.exemplo/ana.webp".into()),
            }]
        );
        assert_eq!(execucao.presencas(), vec![reconectou()]);
        assert_eq!(execucao.emitidas(), vec![]);
        assert_eq!(execucao.avisos_de_voz(), vec![]);
    }

    #[tokio::test]
    async fn presenca_de_voz_do_servidor_chega_com_canal_pessoa_e_sentido() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let anotados = Anotados::default();
        let do_servidor = Arc::clone(&anotados);
        let (url, _) = soquete_falso(move |mut soquete, _| {
            let anotados = Arc::clone(&do_servidor);
            async move {
                if !receber_conexao(&mut soquete, &anotados, ABERTURA, "velho").await {
                    return;
                }
                dizer(&mut soquete, VOZ_SEM_PESSOA).await;
                dizer(&mut soquete, VOZ_ENTROU).await;
                dizer(&mut soquete, VOZ_SAIU).await;
                ouvir_tudo(&mut soquete, &anotados).await;
            }
        })
        .await;
        let execucao = executar(&url, TEMPOS_DE_TESTE, None);
        esperar_ate(|| execucao.avisos_de_voz().len() == 2).await;
        let de_u2 = |entrou| PresencaDeVoz {
            canal: "v1".into(),
            pessoa: "u2".into(),
            entrou,
        };
        assert_eq!(execucao.avisos_de_voz(), vec![de_u2(true), de_u2(false)]);
        assert_eq!(execucao.presencas(), vec![reconectou()]);
        assert_eq!(execucao.emitidas(), vec![]);
    }

    #[tokio::test]
    async fn presenca_vai_ao_ultimo_destino_registrado_e_parar_nao_o_apaga() {
        let (_serie, _api) = preparar(api_dos_canais).await;
        let primeiro = Presencas::default();
        let segundo = Presencas::default();
        emitir_presenca(presenca("u1", true));
        let coletor = Arc::clone(&primeiro);
        *AVISO_DE_PRESENCA.lock().unwrap() =
            Some(Box::new(move |aviso| coletor.lock().unwrap().push(aviso)));
        emitir_presenca(presenca("u2", true));
        let coletor = Arc::clone(&segundo);
        *AVISO_DE_PRESENCA.lock().unwrap() =
            Some(Box::new(move |aviso| coletor.lock().unwrap().push(aviso)));
        parar_ao_vivo();
        emitir_presenca(presenca("u3", false));
        *AVISO_DE_PRESENCA.lock().unwrap() = None;
        assert_eq!(*primeiro.lock().unwrap(), vec![presenca("u2", true)]);
        assert_eq!(*segundo.lock().unwrap(), vec![presenca("u3", false)]);
    }
}
