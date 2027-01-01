use crate::fonte::Fonte;
use crate::{Acoes, LinhaDeAnexo, LinhaDePendente, Principal};
use astra_nucleo::api::anexos::Anexo as Recebido;
use astra_nucleo::api::envio_de_anexos::Arquivo;
use slint::{ComponentHandle, ModelRc, VecModel};
use std::cell::RefCell;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::rc::Rc;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::sync::Arc;

const MAXIMO_DE_ARQUIVOS: usize = 10;
const MAXIMO_DE_BYTES: u64 = 25 * 1024 * 1024;
pub const CAIXA: (u32, u32) = (320, 240);
const LADO_DA_FIGURINHA: f32 = 150.0;

pub type Pendentes = Rc<RefCell<Vec<Anexo>>>;

#[derive(Clone, Debug, PartialEq)]
pub struct Anexo {
    pub chave: String,
    pub nome: String,
    pub tamanho: u64,
    pub caminho: PathBuf,
    pub dimensoes: Option<(u32, u32)>,
    imagem: bool,
    figurinha: bool,
    de_rede: bool,
    miniatura: Option<String>,
    conteudo: Option<Arc<[u8]>>,
}

#[derive(Clone, Default)]
pub struct Anexos {
    pub itens: Vec<Anexo>,
    pub linhas: ModelRc<LinhaDeAnexo>,
}

impl Anexos {
    pub fn new(itens: Vec<Anexo>) -> Self {
        if itens.is_empty() {
            return Self::default();
        }
        let linhas = ModelRc::new(VecModel::from(itens.iter().map(linha).collect::<Vec<_>>()));
        Self { itens, linhas }
    }

    pub fn falados(&self) -> String {
        self.itens
            .iter()
            .map(|anexo| format!(", anexo {}", anexo.nome))
            .collect()
    }
}

impl Anexo {
    pub fn imagem(&self) -> bool {
        self.imagem
    }

    pub fn figurinha(&self) -> bool {
        self.figurinha
    }

    pub fn arquivo(&self) -> Arquivo {
        match &self.conteudo {
            Some(bytes) => Arquivo::Memoria {
                nome: self.nome.clone(),
                bytes: bytes.clone(),
            },
            None => Arquivo::Caminho(self.caminho.to_string_lossy().into_owned()),
        }
    }

    pub fn inteira(&self) -> Fonte {
        if let Some(bytes) = &self.conteudo {
            Fonte::Memoria(bytes.clone())
        } else if self.de_rede {
            Fonte::Rede(self.caminho.to_string_lossy().into_owned())
        } else {
            Fonte::Disco(self.caminho.clone())
        }
    }

    pub fn previa(&self) -> Fonte {
        match &self.miniatura {
            Some(endereco) => Fonte::Rede(endereco.clone()),
            None => self.inteira(),
        }
    }
}

fn mostravel(mime: &str) -> bool {
    matches!(
        mime,
        "image/png" | "image/jpeg" | "image/gif" | "image/webp"
    )
}

fn linha(anexo: &Anexo) -> LinhaDeAnexo {
    let (largura, altura) = if anexo.figurinha {
        caixa_da_figurinha(anexo.dimensoes)
    } else {
        caixa(anexo.dimensoes)
    };
    LinhaDeAnexo {
        chave: anexo.chave.as_str().into(),
        nome: anexo.nome.as_str().into(),
        tamanho: if anexo.tamanho > 0 {
            rotulo_do_tamanho(anexo.tamanho).into()
        } else {
            Default::default()
        },
        imagem: anexo.imagem,
        figurinha: anexo.figurinha,
        largura,
        altura,
    }
}

pub fn remoto(chave: String, nome: String, recebido: Recebido) -> Anexo {
    Anexo {
        chave,
        nome,
        tamanho: recebido.tamanho.map_or(0, u64::from),
        caminho: PathBuf::from(recebido.url),
        dimensoes: recebido.largura.zip(recebido.altura),
        imagem: mostravel(&recebido.tipo),
        figurinha: recebido.figurinha,
        de_rede: true,
        miniatura: recebido.miniatura,
        conteudo: None,
    }
}

pub fn pendentes(itens: &[Anexo]) -> Vec<LinhaDePendente> {
    itens
        .iter()
        .map(|anexo| LinhaDePendente {
            nome: anexo.nome.as_str().into(),
            tamanho: rotulo_do_tamanho(anexo.tamanho).into(),
            imagem: anexo.imagem,
        })
        .collect()
}

pub fn mostrar(tela: &Principal, itens: &[Anexo], aviso: Option<String>) {
    let acoes = tela.global::<Acoes>();
    acoes.set_pendentes(ModelRc::new(VecModel::from(pendentes(itens))));
    acoes.set_aviso_do_anexo(aviso.unwrap_or_default().into());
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

fn chave_nova() -> String {
    static CHAVES: AtomicU32 = AtomicU32::new(0);
    format!("anexo-{}", CHAVES.fetch_add(1, Ordering::Relaxed))
}

fn cheio(pendentes: &[Anexo]) -> Option<String> {
    (pendentes.len() >= MAXIMO_DE_ARQUIVOS)
        .then(|| format!("Máximo de {MAXIMO_DE_ARQUIVOS} arquivos por mensagem"))
}

pub fn juntar_imagem(pendentes: &mut Vec<Anexo>, png: Vec<u8>, momento: i64) -> Option<String> {
    if let Some(aviso) = cheio(pendentes) {
        return Some(aviso);
    }
    let tamanho = png.len() as u64;
    if tamanho > MAXIMO_DE_BYTES {
        return Some("A imagem colada passa de 25 MB".into());
    }
    pendentes.push(Anexo {
        chave: chave_nova(),
        nome: format!("imagem-colada-{momento}.png"),
        tamanho,
        caminho: PathBuf::new(),
        dimensoes: image::ImageReader::new(std::io::Cursor::new(&png))
            .with_guessed_format()
            .ok()
            .and_then(|leitor| leitor.into_dimensions().ok()),
        imagem: true,
        figurinha: false,
        de_rede: false,
        miniatura: None,
        conteudo: Some(png.into()),
    });
    None
}

fn anexo(caminho: PathBuf, mime: &str, tamanho: u64) -> Anexo {
    let imagem = mostravel(mime);
    Anexo {
        chave: chave_nova(),
        nome: caminho.file_name().map_or_else(
            || "arquivo".into(),
            |nome| nome.to_string_lossy().into_owned(),
        ),
        tamanho,
        dimensoes: imagem
            .then(|| image::image_dimensions(&caminho).ok())
            .flatten(),
        caminho,
        imagem,
        figurinha: false,
        de_rede: false,
        miniatura: None,
        conteudo: None,
    }
}

pub fn juntar(pendentes: &mut Vec<Anexo>, caminhos: Vec<PathBuf>) -> Option<String> {
    let mut aviso = None;
    for caminho in caminhos {
        if let Some(aviso) = cheio(pendentes) {
            return Some(aviso);
        }
        let Some(metadados) = std::fs::metadata(&caminho)
            .ok()
            .filter(std::fs::Metadata::is_file)
        else {
            continue;
        };
        let nome = caminho.file_name().unwrap_or_default().to_string_lossy();
        let Some(mime) = mime_da_extensao(&caminho) else {
            aviso = Some(format!("Tipo não suportado: {nome}"));
            continue;
        };
        if metadados.len() > MAXIMO_DE_BYTES {
            aviso = Some(format!("{nome} passa de 25 MB"));
            continue;
        }
        pendentes.push(anexo(caminho, mime, metadados.len()));
    }
    aviso
}

pub fn rotulo_do_tamanho(bytes: u64) -> String {
    const KB: u64 = 1024;
    const MB: u64 = 1024 * 1024;
    if bytes >= MB {
        format!("{:.1} MB", bytes as f64 / MB as f64).replace('.', ",")
    } else if bytes >= KB {
        format!("{} KB", bytes / KB)
    } else {
        format!("{bytes} B")
    }
}

pub fn caixa(dimensoes: Option<(u32, u32)>) -> (f32, f32) {
    let (limite_largura, limite_altura) = (CAIXA.0 as f32, CAIXA.1 as f32);
    let Some((largura, altura)) = dimensoes.filter(|(l, a)| *l > 0 && *a > 0) else {
        return (limite_largura, limite_altura);
    };
    let (largura, altura) = (largura as f32, altura as f32);
    let escala = (limite_largura / largura)
        .min(limite_altura / altura)
        .min(1.0);
    (
        (largura * escala).round().max(24.0),
        (altura * escala).round().max(24.0),
    )
}

fn caixa_da_figurinha(dimensoes: Option<(u32, u32)>) -> (f32, f32) {
    let Some((largura, altura)) = dimensoes.filter(|(l, a)| *l > 0 && *a > 0) else {
        return (LADO_DA_FIGURINHA, LADO_DA_FIGURINHA);
    };
    let escala = LADO_DA_FIGURINHA / largura.max(altura) as f32;
    (
        (largura as f32 * escala).round().max(24.0),
        (altura as f32 * escala).round().max(24.0),
    )
}

pub fn abrir_fora(caminho: &Path) {
    let mut comando = if cfg!(windows) {
        Command::new("explorer")
    } else {
        Command::new("xdg-open")
    };
    let filho = comando
        .arg(caminho)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
    if let Ok(mut filho) = filho {
        std::thread::spawn(move || filho.wait());
    }
}

static SELETOR_FALHOU: AtomicBool = AtomicBool::new(false);

struct EscutaDoSeletor;

impl log::Log for EscutaDoSeletor {
    fn enabled(&self, dados: &log::Metadata) -> bool {
        dados.level() <= log::Level::Error
    }

    fn log(&self, registro: &log::Record) {
        if !self.enabled(registro.metadata()) {
            return;
        }
        if registro.target().starts_with("rfd") {
            SELETOR_FALHOU.store(true, Ordering::Relaxed);
        }
        eprintln!("{}: {}", registro.target(), registro.args());
    }

    fn flush(&self) {}
}

pub fn escutar_o_seletor() {
    if log::set_logger(&EscutaDoSeletor).is_ok() {
        log::set_max_level(log::LevelFilter::Error);
    }
}

pub fn seletor_falhou() -> bool {
    SELETOR_FALHOU.swap(false, Ordering::Relaxed)
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn recusa_tipo_de_fora_da_lista_arquivo_grande_e_passar_de_dez() {
        let pasta = std::env::temp_dir().join(format!("astra-anexos-{}", std::process::id()));
        std::fs::create_dir_all(&pasta).unwrap();
        let criar = |nome: &str, bytes: u64| {
            let caminho = pasta.join(nome);
            std::fs::File::create(&caminho)
                .unwrap()
                .set_len(bytes)
                .unwrap();
            caminho
        };
        let mut pendentes = Vec::new();

        let aviso = juntar(&mut pendentes, vec![criar("programa.exe", 1)]);
        assert_eq!(aviso.as_deref(), Some("Tipo não suportado: programa.exe"));

        let aviso = juntar(
            &mut pendentes,
            vec![criar("grande.zip", MAXIMO_DE_BYTES + 1)],
        );
        assert_eq!(aviso.as_deref(), Some("grande.zip passa de 25 MB"));
        assert!(pendentes.is_empty());

        let notas = criar("notas.txt", 2048);
        let aviso = juntar(&mut pendentes, vec![notas; 11]);
        assert_eq!(aviso.as_deref(), Some("Máximo de 10 arquivos por mensagem"));
        assert_eq!(pendentes.len(), 10);

        std::fs::remove_dir_all(&pasta).unwrap();
    }

    #[test]
    fn reduz_para_a_caixa_sem_ampliar() {
        assert_eq!(caixa(Some((1600, 900))), (320.0, 180.0));
        assert_eq!(caixa(Some((900, 1600))), (135.0, 240.0));
        assert_eq!(caixa(Some((64, 48))), (64.0, 48.0));
        assert_eq!(caixa(None), (320.0, 240.0));
        assert_eq!(caixa_da_figurinha(Some((64, 48))), (150.0, 113.0));
        assert_eq!(caixa_da_figurinha(Some((300, 600))), (75.0, 150.0));
        assert_eq!(caixa_da_figurinha(None), (150.0, 150.0));
        assert_eq!(rotulo_do_tamanho(1_258_291), "1,2 MB");
    }
}
