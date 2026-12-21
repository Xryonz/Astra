use std::collections::HashMap;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};

const FIM_DO_CABECALHO: &[u8] = b"\r\n\r\n";

#[derive(Clone, Debug)]
pub struct Recebido {
    pub metodo: String,
    pub caminho: String,
    pub cabecalhos: HashMap<String, String>,
    pub corpo: String,
}

impl Recebido {
    pub fn portador(&self) -> Option<&str> {
        self.cabecalhos
            .get("authorization")
            .and_then(|valor| valor.strip_prefix("Bearer "))
    }
}

pub struct Resposta {
    pub status: u16,
    pub tipo: String,
    pub corpo: Vec<u8>,
    pub atraso: Duration,
    pub tamanho_anunciado: Option<usize>,
}

impl Resposta {
    pub fn com(status: u16, corpo: &str) -> Self {
        Self::com_bytes(status, "application/json", corpo.as_bytes())
    }

    pub fn com_bytes(status: u16, tipo: &str, corpo: &[u8]) -> Self {
        Self {
            status,
            tipo: tipo.to_string(),
            corpo: corpo.to_vec(),
            atraso: Duration::ZERO,
            tamanho_anunciado: Some(corpo.len()),
        }
    }

    pub fn sem_tamanho(mut self) -> Self {
        self.tamanho_anunciado = None;
        self
    }

    pub fn anunciando(mut self, tamanho: usize) -> Self {
        self.tamanho_anunciado = Some(tamanho);
        self
    }

    pub fn depois_de(mut self, atraso: Duration) -> Self {
        self.atraso = atraso;
        self
    }
}

pub struct ServidorFalso {
    pub endereco: String,
    recebidos: Arc<Mutex<Vec<Recebido>>>,
}

impl ServidorFalso {
    pub async fn iniciar(rotas: impl Fn(&Recebido) -> Resposta + Send + Sync + 'static) -> Self {
        let ouvinte = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let endereco = format!("http://{}", ouvinte.local_addr().unwrap());
        let recebidos = Arc::new(Mutex::new(Vec::new()));
        let rotas = Arc::new(rotas);
        let anotados = Arc::clone(&recebidos);
        tokio::spawn(async move {
            while let Ok((conexao, _)) = ouvinte.accept().await {
                tokio::spawn(atender(conexao, Arc::clone(&rotas), Arc::clone(&anotados)));
            }
        });
        Self {
            endereco,
            recebidos,
        }
    }

    pub fn recebidos(&self) -> Vec<Recebido> {
        self.recebidos
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .clone()
    }

    pub fn quantos(&self, metodo: &str, caminho: &str) -> usize {
        self.recebidos()
            .iter()
            .filter(|pedido| pedido.metodo == metodo && pedido.caminho == caminho)
            .count()
    }
}

async fn atender<F>(mut conexao: TcpStream, rotas: Arc<F>, anotados: Arc<Mutex<Vec<Recebido>>>)
where
    F: Fn(&Recebido) -> Resposta,
{
    let Some(pedido) = ler_pedido(&mut conexao).await else {
        return;
    };
    anotados
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .push(pedido.clone());
    let resposta = rotas(&pedido);
    tokio::time::sleep(resposta.atraso).await;
    let tamanho = resposta
        .tamanho_anunciado
        .map(|tamanho| format!("Content-Length: {tamanho}\r\n"))
        .unwrap_or_default();
    let cabecalho = format!(
        "HTTP/1.1 {} X\r\nContent-Type: {}\r\n{tamanho}Connection: close\r\n\r\n",
        resposta.status, resposta.tipo
    );
    let mut texto = cabecalho.into_bytes();
    texto.extend_from_slice(&resposta.corpo);
    let _ = conexao.write_all(&texto).await;
    let _ = conexao.shutdown().await;
}

async fn receber_mais(conexao: &mut TcpStream, lido: &mut Vec<u8>) -> Option<()> {
    let mut pedaco = [0u8; 1024];
    let tamanho = conexao.read(&mut pedaco).await.ok()?;
    if tamanho == 0 {
        return None;
    }
    lido.extend_from_slice(&pedaco[..tamanho]);
    Some(())
}

async fn ler_pedido(conexao: &mut TcpStream) -> Option<Recebido> {
    let mut lido = Vec::new();
    let fim_do_cabecalho = loop {
        let achado = lido
            .windows(FIM_DO_CABECALHO.len())
            .position(|janela| janela == FIM_DO_CABECALHO);
        if let Some(posicao) = achado {
            break posicao + FIM_DO_CABECALHO.len();
        }
        receber_mais(conexao, &mut lido).await?;
    };
    let cabecalho = String::from_utf8_lossy(&lido[..fim_do_cabecalho]).into_owned();
    let mut linhas = cabecalho.split("\r\n");
    let mut inicio = linhas.next()?.split(' ');
    let metodo = inicio.next()?.to_string();
    let caminho = inicio.next()?.to_string();
    let cabecalhos: HashMap<String, String> = linhas
        .take_while(|linha| !linha.is_empty())
        .filter_map(|linha| linha.split_once(':'))
        .map(|(nome, valor)| (nome.trim().to_lowercase(), valor.trim().to_string()))
        .collect();
    let tamanho_do_corpo = cabecalhos
        .get("content-length")
        .and_then(|valor| valor.parse::<usize>().ok())
        .unwrap_or(0);
    while lido.len() < fim_do_cabecalho + tamanho_do_corpo {
        receber_mais(conexao, &mut lido).await?;
    }
    let corpo =
        String::from_utf8_lossy(&lido[fim_do_cabecalho..fim_do_cabecalho + tamanho_do_corpo])
            .into_owned();
    Some(Recebido {
        metodo,
        caminho,
        cabecalhos,
        corpo,
    })
}
