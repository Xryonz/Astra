use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, Instant};

use futures_util::stream::{self, Stream};
use reqwest::header::{HeaderMap, HeaderValue, CONTENT_TYPE};
use reqwest::multipart::{Form, Part};
use reqwest::{Body, Method};
use serde::Deserialize;
use serde_json::Value;
use tokio::fs::File;
use tokio::io::{AsyncRead, AsyncReadExt};

use crate::acesso::{autenticada, identificador_valido, ler_dados, pedido};
use crate::api::mensagens::{enviar_com_anexos_em, texto_com_anexos, Mensagem};
use crate::api::sessao::{usuario_atual, ErroDeAcesso};
use crate::api::sussurros::base_da_conversa;

const MAXIMO_DE_ARQUIVOS: usize = 10;
const MAXIMO_DE_BYTES: u64 = 25 * 1024 * 1024;
const TAMANHO_DO_PEDACO: usize = 64 * 1024;
const INTERVALO_DO_PROGRESSO: Duration = Duration::from_millis(100);
const LIMITE_DO_ENVIO: Duration = Duration::from_secs(600);

#[derive(Debug, PartialEq)]
pub(crate) enum FalhaDoEnvio {
    Acesso(ErroDeAcesso),
    ArquivoIndisponivel(u32),
    ArquivoGrande(u32),
    TipoNaoPermitido(u32),
    ArquivosDemais,
}

#[derive(Clone, Debug, PartialEq)]
pub enum MotivoDaFalha {
    DadosInvalidos,
    Credenciais,
    MuitasTentativas,
    SemConexao,
    Servidor,
    Recusado,
    ArquivoIndisponivel,
    ArquivoGrande,
    TipoNaoPermitido,
    ArquivosDemais,
}

impl FalhaDoEnvio {
    fn motivo_e_indice(&self) -> (MotivoDaFalha, u32) {
        match self {
            Self::Acesso(ErroDeAcesso::DadosInvalidos) => (MotivoDaFalha::DadosInvalidos, 0),
            Self::Acesso(ErroDeAcesso::Credenciais) => (MotivoDaFalha::Credenciais, 0),
            Self::Acesso(ErroDeAcesso::MuitasTentativas) => (MotivoDaFalha::MuitasTentativas, 0),
            Self::Acesso(ErroDeAcesso::SemConexao) => (MotivoDaFalha::SemConexao, 0),
            Self::Acesso(ErroDeAcesso::Servidor) => (MotivoDaFalha::Servidor, 0),
            Self::Acesso(ErroDeAcesso::Recusado) => (MotivoDaFalha::Recusado, 0),
            Self::ArquivoIndisponivel(indice) => (MotivoDaFalha::ArquivoIndisponivel, *indice),
            Self::ArquivoGrande(indice) => (MotivoDaFalha::ArquivoGrande, *indice),
            Self::TipoNaoPermitido(indice) => (MotivoDaFalha::TipoNaoPermitido, *indice),
            Self::ArquivosDemais => (MotivoDaFalha::ArquivosDemais, 0),
        }
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct EventoDoEnvio {
    pub indice: u32,
    pub enviados: u64,
    pub total: u64,
    pub enviada: Option<Mensagem>,
    pub falha: Option<MotivoDaFalha>,
}

impl EventoDoEnvio {
    fn progresso(indice: u32, enviados: u64, total: u64) -> Self {
        Self {
            indice,
            enviados,
            total,
            enviada: None,
            falha: None,
        }
    }

    fn concluido(mensagem: Mensagem) -> Self {
        Self {
            enviada: Some(mensagem),
            ..Self::progresso(0, 0, 0)
        }
    }

    fn falhou(falha: &FalhaDoEnvio) -> Self {
        let (motivo, indice) = falha.motivo_e_indice();
        Self {
            indice,
            falha: Some(motivo),
            ..Self::progresso(0, 0, 0)
        }
    }
}

type Aviso = Arc<dyn Fn(u32, u64, u64) + Send + Sync>;
type Leitor = Box<dyn AsyncRead + Send + Sync + Unpin>;

#[derive(Clone, Debug, PartialEq)]
pub enum Arquivo {
    Caminho(String),
    Memoria { nome: String, bytes: Arc<[u8]> },
}

#[derive(Clone)]
enum Conteudo {
    Disco(PathBuf),
    Memoria(Arc<[u8]>),
}

impl Conteudo {
    async fn abrir(&self) -> io::Result<Leitor> {
        Ok(match self {
            Self::Disco(caminho) => Box::new(File::open(caminho).await?),
            Self::Memoria(bytes) => Box::new(io::Cursor::new(Arc::clone(bytes))),
        })
    }
}

struct Escolhido {
    conteudo: Conteudo,
    nome: String,
    mime: &'static str,
    tamanho: u64,
}

#[derive(Deserialize)]
struct Subidos {
    attachments: Vec<Value>,
}

fn indice_de(posicao: usize) -> u32 {
    u32::try_from(posicao).unwrap_or(u32::MAX)
}

fn mime_da_extensao(caminho: &Path) -> Option<&'static str> {
    let extensao = caminho.extension()?.to_str()?.to_ascii_lowercase();
    Some(match extensao.as_str() {
        "png" => "image/png",
        "jpg" | "jpeg" => "image/jpeg",
        "gif" => "image/gif",
        "webp" => "image/webp",
        "avif" => "image/avif",
        "mp4" => "video/mp4",
        "webm" => "video/webm",
        "mov" => "video/quicktime",
        "mp3" => "audio/mpeg",
        "wav" => "audio/wav",
        "ogg" => "audio/ogg",
        "weba" => "audio/webm",
        "m4a" => "audio/mp4",
        "aac" => "audio/aac",
        "pdf" => "application/pdf",
        "txt" => "text/plain",
        "zip" => "application/zip",
        "json" => "application/json",
        _ => return None,
    })
}

async fn conferir(arquivos: &[Arquivo]) -> Result<Vec<Escolhido>, FalhaDoEnvio> {
    if arquivos.len() > MAXIMO_DE_ARQUIVOS {
        return Err(FalhaDoEnvio::ArquivosDemais);
    }
    let mut escolhidos = Vec::with_capacity(arquivos.len());
    for (posicao, arquivo) in arquivos.iter().enumerate() {
        escolhidos.push(escolher(arquivo, indice_de(posicao)).await?);
    }
    Ok(escolhidos)
}

async fn escolher(arquivo: &Arquivo, indice: u32) -> Result<Escolhido, FalhaDoEnvio> {
    let (conteudo, nome, tamanho) = match arquivo {
        Arquivo::Caminho(texto) => {
            let caminho = PathBuf::from(texto);
            let metadados = tokio::fs::metadata(&caminho)
                .await
                .ok()
                .filter(std::fs::Metadata::is_file)
                .ok_or(FalhaDoEnvio::ArquivoIndisponivel(indice))?;
            let nome = caminho
                .file_name()
                .and_then(|nome| nome.to_str())
                .unwrap_or("arquivo")
                .to_owned();
            (Conteudo::Disco(caminho), nome, metadados.len())
        }
        Arquivo::Memoria { nome, bytes } => (
            Conteudo::Memoria(Arc::clone(bytes)),
            nome.clone(),
            bytes.len() as u64,
        ),
    };
    if tamanho > MAXIMO_DE_BYTES {
        return Err(FalhaDoEnvio::ArquivoGrande(indice));
    }
    let mime = mime_da_extensao(Path::new(&nome)).ok_or(FalhaDoEnvio::TipoNaoPermitido(indice))?;
    Ok(Escolhido {
        conteudo,
        nome: nome.replace(['"', '\r', '\n'], "_"),
        mime,
        tamanho,
    })
}

struct Leitura {
    conteudo: Conteudo,
    arquivo: Option<Leitor>,
    indice: u32,
    total: u64,
    enviados: u64,
    ultimo_aviso: Option<Instant>,
    aviso: Aviso,
}

impl Leitura {
    fn avisar(&mut self) {
        let terminou = self.enviados >= self.total;
        let passou = self
            .ultimo_aviso
            .is_none_or(|quando| quando.elapsed() >= INTERVALO_DO_PROGRESSO);
        if terminou || passou {
            (self.aviso)(self.indice, self.enviados, self.total);
            self.ultimo_aviso = Some(Instant::now());
        }
    }
}

fn fluxo_do_arquivo(leitura: Leitura) -> impl Stream<Item = io::Result<Vec<u8>>> {
    stream::unfold(leitura, |mut leitura| async move {
        if leitura.arquivo.is_none() {
            match leitura.conteudo.abrir().await {
                Ok(aberto) => leitura.arquivo = Some(aberto),
                Err(erro) => return Some((Err(erro), leitura)),
            }
        }
        let mut pedaco = vec![0; TAMANHO_DO_PEDACO];
        let lidos = match leitura.arquivo.as_mut()?.read(&mut pedaco).await {
            Ok(0) => return None,
            Ok(lidos) => lidos,
            Err(erro) => return Some((Err(erro), leitura)),
        };
        pedaco.truncate(lidos);
        leitura.enviados += lidos as u64;
        leitura.avisar();
        Some((Ok(pedaco), leitura))
    })
}

fn parte_do_arquivo(escolhido: &Escolhido, indice: u32, aviso: &Aviso) -> Part {
    let corpo = Body::wrap_stream(fluxo_do_arquivo(Leitura {
        conteudo: escolhido.conteudo.clone(),
        arquivo: None,
        indice,
        total: escolhido.tamanho,
        enviados: 0,
        ultimo_aviso: None,
        aviso: Arc::clone(aviso),
    }));
    let mut cabecalhos = HeaderMap::new();
    cabecalhos.insert(CONTENT_TYPE, HeaderValue::from_static(escolhido.mime));
    Part::stream_with_length(corpo, escolhido.tamanho)
        .file_name(escolhido.nome.clone())
        .headers(cabecalhos)
}

async fn subir(escolhidos: &[Escolhido], aviso: &Aviso) -> Result<Vec<Value>, FalhaDoEnvio> {
    let resposta = autenticada(|acesso| {
        let formulario =
            escolhidos
                .iter()
                .enumerate()
                .fold(Form::new(), |formulario, (posicao, escolhido)| {
                    formulario.part(
                        "files",
                        parte_do_arquivo(escolhido, indice_de(posicao), aviso),
                    )
                });
        pedido(Method::POST, "/api/upload")
            .bearer_auth(acesso)
            .timeout(LIMITE_DO_ENVIO)
            .multipart(formulario)
    })
    .await
    .map_err(FalhaDoEnvio::Acesso)?;
    let subidos: Subidos = ler_dados(resposta).await.map_err(FalhaDoEnvio::Acesso)?;
    Ok(subidos.attachments)
}

fn dono_da_sessao() -> Option<String> {
    usuario_atual().map(|usuario| usuario.id)
}

async fn enviar_com_arquivos(
    base: Result<String, ErroDeAcesso>,
    conteudo: String,
    responde_a: Option<String>,
    arquivos: Vec<Arquivo>,
    aviso: &Aviso,
    recibo: Option<String>,
) -> Result<Mensagem, FalhaDoEnvio> {
    let base = base.map_err(FalhaDoEnvio::Acesso)?;
    let valido = texto_com_anexos(&conteudo, !arquivos.is_empty()).is_some()
        && responde_a.as_deref().is_none_or(identificador_valido);
    if !valido {
        return Err(FalhaDoEnvio::Acesso(ErroDeAcesso::DadosInvalidos));
    }
    let escolhidos = conferir(&arquivos).await?;
    let dono = dono_da_sessao();
    let anexos = if escolhidos.is_empty() {
        Vec::new()
    } else {
        subir(&escolhidos, aviso).await?
    };
    if dono_da_sessao() != dono {
        return Err(FalhaDoEnvio::Acesso(ErroDeAcesso::Credenciais));
    }
    enviar_com_anexos_em(&base, conteudo, responde_a, anexos, recibo)
        .await
        .map_err(FalhaDoEnvio::Acesso)
}

async fn executar(
    base: Result<String, ErroDeAcesso>,
    conteudo: String,
    responde_a: Option<String>,
    arquivos: Vec<Arquivo>,
    recibo: Option<String>,
    avisar: impl Fn(EventoDoEnvio) + Send + Sync + 'static,
) {
    let avisar = Arc::new(avisar);
    let aviso: Aviso = {
        let avisar = Arc::clone(&avisar);
        Arc::new(move |indice, enviados, total| {
            avisar(EventoDoEnvio::progresso(indice, enviados, total));
        })
    };
    let desfecho = enviar_com_arquivos(base, conteudo, responde_a, arquivos, &aviso, recibo).await;
    avisar(match desfecho {
        Ok(mensagem) => EventoDoEnvio::concluido(mensagem),
        Err(falha) => EventoDoEnvio::falhou(&falha),
    });
}

pub async fn enviar_mensagem_com_anexos(
    canal: String,
    conteudo: String,
    responde_a: Option<String>,
    arquivos: Vec<Arquivo>,
    recibo: Option<String>,
    avisar: impl Fn(EventoDoEnvio) + Send + Sync + 'static,
) {
    let base = identificador_valido(&canal)
        .then(|| format!("/api/channels/{canal}"))
        .ok_or(ErroDeAcesso::DadosInvalidos);
    executar(base, conteudo, responde_a, arquivos, recibo, avisar).await;
}

pub async fn enviar_no_sussurro_com_anexos(
    conversa: String,
    conteudo: String,
    responde_a: Option<String>,
    arquivos: Vec<Arquivo>,
    recibo: Option<String>,
    avisar: impl Fn(EventoDoEnvio) + Send + Sync + 'static,
) {
    executar(
        base_da_conversa(&conversa),
        conteudo,
        responde_a,
        arquivos,
        recibo,
        avisar,
    )
    .await;
}

#[cfg(test)]
mod testes {
    use std::sync::Mutex;

    use std::sync::atomic::{AtomicU32, Ordering};

    use serde_json::json;

    use super::*;
    use crate::acesso::abrir_sessao;
    use crate::acesso::apoio::*;
    use crate::api::sessao::Usuario;
    use crate::servidor_falso::{Recebido, Resposta};

    const SUBIDOS: &str = r#"{"data":{"attachments":[
        {"url":"/uploads/h1.png","type":"image/png","name":"foto.png","size":16}]}}"#;
    const ENVIADA: &str = r#"{"data":{"id":"m20","content":"olá","createdAt":"2026-12-15T10:00:00.000Z",
        "attachments":[{"url":"/uploads/h1.png","type":"image/png","name":"foto.png","size":16}],
        "author":{"id":"u","username":"pessoa","displayName":"Pessoa Nova","avatarUrl":null}}}"#;

    static PASTAS_CRIADAS: AtomicU32 = AtomicU32::new(0);

    struct Temporario(PathBuf);

    impl Temporario {
        fn com(nome: &str, bytes: &[u8]) -> Self {
            let pasta = std::env::temp_dir().join(format!(
                "astra-envio-{}-{}",
                std::process::id(),
                PASTAS_CRIADAS.fetch_add(1, Ordering::Relaxed)
            ));
            std::fs::create_dir_all(&pasta).unwrap();
            let caminho = pasta.join(nome);
            std::fs::write(&caminho, bytes).unwrap();
            Self(caminho)
        }

        fn arquivo(&self) -> Arquivo {
            Arquivo::Caminho(self.0.to_string_lossy().into_owned())
        }
    }

    impl Drop for Temporario {
        fn drop(&mut self) {
            if let Some(pasta) = self.0.parent() {
                let _ = std::fs::remove_dir_all(pasta);
            }
        }
    }

    #[test]
    fn arquivos_temporarios_de_mesmo_tamanho_nao_dividem_a_pasta() {
        let primeiro = Temporario::com("a.txt", b"x");
        let segundo = Temporario::com("b.txt", b"y");
        drop(primeiro);
        assert!(segundo.0.is_file());
    }

    fn api_de_envio(recebido: &Recebido) -> Resposta {
        match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("POST", "/api/upload", Some("velho")) => Resposta::com(200, SUBIDOS),
            ("POST", "/api/channels/ch1/messages", Some("velho")) => Resposta::com(201, ENVIADA),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn api_que_troca_de_conta_durante_a_subida(recebido: &Recebido) -> Resposta {
        if recebido.caminho == "/api/upload" {
            let outra = Usuario {
                id: "outra".into(),
                username: "outra".into(),
                nome_de_exibicao: "Outra".into(),
                email: "outra@exemplo.com".into(),
                email_confirmado: false,
                avatar: None,
            };
            abrir_sessao(outra, "velho".into(), "renovacao-velha".into());
        }
        api_de_envio(recebido)
    }

    #[tokio::test]
    async fn troca_de_conta_durante_a_subida_nao_manda_a_mensagem_pela_conta_nova() {
        let (_serie, servidor) = preparar(api_que_troca_de_conta_durante_a_subida).await;
        let foto = Temporario::com("foto.png", b"conteudo-da-foto");
        let enviada = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            "olá".into(),
            None,
            vec![foto.arquivo()],
            &sem_aviso(),
            None,
        )
        .await;
        assert_eq!(
            enviada,
            Err(FalhaDoEnvio::Acesso(ErroDeAcesso::Credenciais))
        );
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn imagem_colada_sobe_da_memoria_sem_arquivo_no_disco() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let colada = Arquivo::Memoria {
            nome: "imagem-colada.png".into(),
            bytes: b"bytes-colados".to_vec().into(),
        };
        let _ = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            String::new(),
            None,
            vec![colada],
            &sem_aviso(),
            None,
        )
        .await
        .unwrap();
        let subida = &servidor.recebidos()[0];
        assert!(subida
            .corpo
            .contains("name=\"files\"; filename=\"imagem-colada.png\""));
        assert!(subida.corpo.contains("content-type: image/png"));
        assert!(subida.corpo.contains("bytes-colados"));
    }

    fn sem_aviso() -> Aviso {
        Arc::new(|_, _, _| {})
    }

    fn corpo_do_pedido(recebido: &Recebido) -> Value {
        serde_json::from_str(&recebido.corpo).unwrap()
    }

    #[tokio::test]
    async fn arquivo_sobe_em_multipart_com_nome_e_tipo_e_a_mensagem_leva_o_que_o_servidor_devolveu()
    {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let foto = Temporario::com("foto.png", b"conteudo-da-foto");
        let enviada = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            "olá".into(),
            None,
            vec![foto.arquivo()],
            &sem_aviso(),
            Some("recibo-1".into()),
        )
        .await
        .unwrap();
        assert_eq!(enviada.anexos.len(), 1);
        let recebidos = servidor.recebidos();
        let subida = &recebidos[0];
        assert!(subida.cabecalhos["content-type"].starts_with("multipart/form-data; boundary="));
        assert!(subida
            .corpo
            .contains("name=\"files\"; filename=\"foto.png\""));
        assert!(subida.corpo.contains("content-type: image/png"));
        assert!(subida.corpo.contains("conteudo-da-foto"));
        assert_eq!(
            corpo_do_pedido(&recebidos[1]),
            json!({
                "content": "olá",
                "clientNonce": "recibo-1",
                "attachments": [
                    {"url": "/uploads/h1.png", "type": "image/png", "name": "foto.png", "size": 16}
                ]
            })
        );
    }

    #[tokio::test]
    async fn so_anexo_sem_texto_vai_com_content_vazio() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let foto = Temporario::com("foto.png", b"conteudo-da-foto");
        let enviada = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            "   ".into(),
            None,
            vec![foto.arquivo()],
            &sem_aviso(),
            None,
        )
        .await;
        assert!(enviada.is_ok());
        assert_eq!(corpo_do_pedido(&servidor.recebidos()[1])["content"], "");
    }

    #[tokio::test]
    async fn nome_com_acento_segue_cru_no_multipart() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let relatorio = Temporario::com("relatório.txt", b"abc");
        let _ = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            String::new(),
            None,
            vec![relatorio.arquivo()],
            &sem_aviso(),
            None,
        )
        .await;
        assert!(servidor.recebidos()[0]
            .corpo
            .contains("filename=\"relatório.txt\""));
    }

    #[test]
    fn cada_falha_vira_o_motivo_e_o_indice_certos() {
        let casos = [
            (
                FalhaDoEnvio::Acesso(ErroDeAcesso::DadosInvalidos),
                MotivoDaFalha::DadosInvalidos,
                0,
            ),
            (
                FalhaDoEnvio::Acesso(ErroDeAcesso::Credenciais),
                MotivoDaFalha::Credenciais,
                0,
            ),
            (
                FalhaDoEnvio::Acesso(ErroDeAcesso::MuitasTentativas),
                MotivoDaFalha::MuitasTentativas,
                0,
            ),
            (
                FalhaDoEnvio::Acesso(ErroDeAcesso::SemConexao),
                MotivoDaFalha::SemConexao,
                0,
            ),
            (
                FalhaDoEnvio::Acesso(ErroDeAcesso::Servidor),
                MotivoDaFalha::Servidor,
                0,
            ),
            (
                FalhaDoEnvio::Acesso(ErroDeAcesso::Recusado),
                MotivoDaFalha::Recusado,
                0,
            ),
            (
                FalhaDoEnvio::ArquivoIndisponivel(3),
                MotivoDaFalha::ArquivoIndisponivel,
                3,
            ),
            (
                FalhaDoEnvio::ArquivoGrande(4),
                MotivoDaFalha::ArquivoGrande,
                4,
            ),
            (
                FalhaDoEnvio::TipoNaoPermitido(5),
                MotivoDaFalha::TipoNaoPermitido,
                5,
            ),
            (
                FalhaDoEnvio::ArquivosDemais,
                MotivoDaFalha::ArquivosDemais,
                0,
            ),
        ];
        for (falha, motivo, indice) in casos {
            let evento = EventoDoEnvio::falhou(&falha);
            assert_eq!(evento.falha, Some(motivo), "{falha:?}");
            assert_eq!(evento.indice, indice, "{falha:?}");
            assert!(evento.enviada.is_none());
        }
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn aspas_e_quebras_de_linha_no_nome_viram_sublinhado_no_multipart() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let estranho = Temporario::com("a\"b\nc.txt", b"abc");
        let _ = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            String::new(),
            None,
            vec![estranho.arquivo()],
            &sem_aviso(),
            None,
        )
        .await;
        assert!(servidor.recebidos()[0]
            .corpo
            .contains("filename=\"a_b_c.txt\""));
    }

    #[tokio::test]
    async fn progresso_termina_com_todos_os_bytes_de_cada_arquivo_em_ordem() {
        let (_serie, _servidor) = preparar(api_de_envio).await;
        let pequeno = Temporario::com("a.txt", &[b'a'; 10]);
        let grande = Temporario::com("b.zip", &vec![b'b'; 200_000]);
        let avisos = Arc::new(Mutex::new(Vec::new()));
        let anotados = Arc::clone(&avisos);
        let aviso: Aviso = Arc::new(move |indice, enviados, total| {
            anotados.lock().unwrap().push((indice, enviados, total));
        });
        let _ = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            String::new(),
            None,
            vec![pequeno.arquivo(), grande.arquivo()],
            &aviso,
            None,
        )
        .await;
        let avisos = avisos.lock().unwrap();
        let ultimo_de = |indice| avisos.iter().rfind(|(i, _, _)| *i == indice).copied();
        assert_eq!(ultimo_de(0), Some((0, 10, 10)));
        assert_eq!(ultimo_de(1), Some((1, 200_000, 200_000)));
        let do_grande: Vec<u64> = avisos
            .iter()
            .filter(|(i, _, _)| *i == 1)
            .map(|(_, enviados, _)| *enviados)
            .collect();
        assert!(do_grande.is_sorted());
    }

    #[tokio::test]
    async fn mais_de_dez_arquivos_nem_chegam_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let caminhos = vec![Arquivo::Caminho("/nao/importa.png".into()); 11];
        let enviada = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            String::new(),
            None,
            caminhos,
            &sem_aviso(),
            None,
        )
        .await;
        assert_eq!(enviada, Err(FalhaDoEnvio::ArquivosDemais));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn arquivo_acima_de_25_mb_e_recusado_antes_do_envio() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let enorme = Temporario::com("filme.mp4", b"x");
        let aberto = std::fs::OpenOptions::new()
            .write(true)
            .open(&enorme.0)
            .unwrap();
        aberto.set_len(MAXIMO_DE_BYTES + 1).unwrap();
        let enviada = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            String::new(),
            None,
            vec![enorme.arquivo()],
            &sem_aviso(),
            None,
        )
        .await;
        assert_eq!(enviada, Err(FalhaDoEnvio::ArquivoGrande(0)));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn arquivo_com_exatamente_25_mb_passa_na_conferencia() {
        let limite = Temporario::com("limite.mp4", b"x");
        let aberto = std::fs::OpenOptions::new()
            .write(true)
            .open(&limite.0)
            .unwrap();
        aberto.set_len(MAXIMO_DE_BYTES).unwrap();
        let escolhidos = conferir(&[limite.arquivo()]).await.unwrap();
        assert_eq!(escolhidos[0].tamanho, MAXIMO_DE_BYTES);
    }

    #[tokio::test]
    async fn extensao_fora_da_lista_e_arquivo_que_sumiu_apontam_o_indice() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let foto = Temporario::com("foto.png", b"abc");
        let programa = Temporario::com("instalar.exe", b"abc");
        let fora_da_lista = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            String::new(),
            None,
            vec![foto.arquivo(), programa.arquivo()],
            &sem_aviso(),
            None,
        )
        .await;
        assert_eq!(fora_da_lista, Err(FalhaDoEnvio::TipoNaoPermitido(1)));
        let sumido = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            String::new(),
            None,
            vec![Arquivo::Caminho("/nao/existe/foto.png".into())],
            &sem_aviso(),
            None,
        )
        .await;
        assert_eq!(sumido, Err(FalhaDoEnvio::ArquivoIndisponivel(0)));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn texto_longo_demais_ou_vazio_sem_anexo_nao_sobe_arquivo() {
        let (_serie, servidor) = preparar(api_de_envio).await;
        let foto = Temporario::com("foto.png", b"abc");
        let longo = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            "a".repeat(4001),
            None,
            vec![foto.arquivo()],
            &sem_aviso(),
            None,
        )
        .await;
        let vazio = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            "  ".into(),
            None,
            vec![],
            &sem_aviso(),
            None,
        )
        .await;
        let dados_invalidos = Err(FalhaDoEnvio::Acesso(ErroDeAcesso::DadosInvalidos));
        assert_eq!(longo, dados_invalidos);
        assert_eq!(vazio, dados_invalidos);
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn sessao_vencida_no_envio_renova_e_refaz_o_envio_com_o_arquivo_inteiro() {
        let (_serie, servidor) = preparar(|recebido| {
            match (
                recebido.metodo.as_str(),
                recebido.caminho.as_str(),
                recebido.portador(),
            ) {
                ("POST", "/api/auth/refresh", Some("renovacao-velha")) => {
                    Resposta::com(200, RENOVADOS)
                }
                ("POST", "/api/upload", Some("novo")) => Resposta::com(200, SUBIDOS),
                ("POST", "/api/channels/ch1/messages", Some("novo")) => Resposta::com(201, ENVIADA),
                _ => Resposta::com(401, RECUSADO),
            }
        })
        .await;
        let foto = Temporario::com("foto.png", b"conteudo-da-foto");
        let enviada = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            String::new(),
            None,
            vec![foto.arquivo()],
            &sem_aviso(),
            None,
        )
        .await;
        assert!(enviada.is_ok());
        let subidas: Vec<Recebido> = servidor
            .recebidos()
            .into_iter()
            .filter(|pedido| pedido.caminho == "/api/upload")
            .collect();
        assert_eq!(subidas.len(), 2);
        assert!(subidas[1].corpo.contains("conteudo-da-foto"));
    }

    #[tokio::test]
    async fn upload_recusado_pelo_servidor_vira_falha_de_acesso() {
        let (_serie, _servidor) =
            preparar(
                |recebido| match (recebido.metodo.as_str(), recebido.caminho.as_str()) {
                    ("POST", "/api/upload") => Resposta::com(413, r#"{"error":"grande"}"#),
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        let foto = Temporario::com("foto.png", b"abc");
        let enviada = enviar_com_arquivos(
            Ok("/api/channels/ch1".into()),
            String::new(),
            None,
            vec![foto.arquivo()],
            &sem_aviso(),
            None,
        )
        .await;
        assert_eq!(enviada, Err(FalhaDoEnvio::Acesso(ErroDeAcesso::Servidor)));
    }

    #[test]
    fn extensao_e_lida_sem_distinguir_maiusculas_e_toda_a_tabela_cabe_em_cabecalho() {
        assert_eq!(mime_da_extensao(Path::new("FOTO.PNG")), Some("image/png"));
        assert_eq!(mime_da_extensao(Path::new("sem-extensao")), None);
        for extensao in [
            "png", "jpg", "jpeg", "gif", "webp", "avif", "mp4", "webm", "mov", "mp3", "wav", "ogg",
            "weba", "m4a", "aac", "pdf", "txt", "zip", "json",
        ] {
            let mime = mime_da_extensao(Path::new(&format!("a.{extensao}"))).unwrap();
            assert!(HeaderValue::from_str(mime).is_ok());
        }
    }
}
