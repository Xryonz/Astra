use std::collections::{HashMap, VecDeque};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::{Duration, Instant};

use reqwest::header::CONTENT_TYPE;
use tokio::sync::{OnceCell, Semaphore};

use crate::acesso::{enviar, pedido_publico};
use crate::api::sessao::ErroDeAcesso;

const TETO_DA_MEMORIA: usize = 16 * 1024 * 1024;
const TETO_DE_UMA_IMAGEM: usize = 8 * 1024 * 1024;
const PEDIDOS_AO_MESMO_TEMPO: usize = 6;
const MEMORIA_DA_FALHA: Duration = Duration::from_secs(60);
const FALHAS_LEMBRADAS: usize = 512;

type Resultado = Result<Arc<Vec<u8>>, ErroDeAcesso>;
type Fila = Arc<OnceCell<Resultado>>;

struct Estado {
    guardadas: HashMap<String, Arc<Vec<u8>>>,
    ordem: VecDeque<String>,
    bytes: usize,
    falhas: HashMap<String, (Instant, ErroDeAcesso)>,
    em_andamento: HashMap<String, Fila>,
}

impl Estado {
    fn vazio() -> Self {
        Self {
            guardadas: HashMap::new(),
            ordem: VecDeque::new(),
            bytes: 0,
            falhas: HashMap::new(),
            em_andamento: HashMap::new(),
        }
    }

    fn tocar(&mut self, endereco: &str) {
        let Some(posicao) = self.ordem.iter().position(|item| item == endereco) else {
            return;
        };
        if let Some(item) = self.ordem.remove(posicao) {
            self.ordem.push_back(item);
        }
    }

    fn guardar(&mut self, endereco: &str, bytes: &Arc<Vec<u8>>, teto: usize) {
        if bytes.len() > teto || self.guardadas.contains_key(endereco) {
            return;
        }
        self.guardadas
            .insert(endereco.to_owned(), Arc::clone(bytes));
        self.ordem.push_back(endereco.to_owned());
        self.bytes += bytes.len();
        while self.bytes > teto {
            let Some(antiga) = self.ordem.pop_front() else {
                break;
            };
            if let Some(solta) = self.guardadas.remove(&antiga) {
                self.bytes -= solta.len();
            }
        }
    }

    fn lembrar_falha(&mut self, endereco: &str, erro: ErroDeAcesso) {
        if self.falhas.len() >= FALHAS_LEMBRADAS {
            self.falhas.clear();
        }
        self.falhas
            .insert(endereco.to_owned(), (Instant::now(), erro));
    }
}

pub(crate) struct Imagens {
    estado: Mutex<Estado>,
    vagas: Semaphore,
    teto_da_memoria: usize,
    teto_de_uma_imagem: usize,
    memoria_da_falha: Duration,
}

impl Imagens {
    pub(crate) fn novo(
        teto_da_memoria: usize,
        teto_de_uma_imagem: usize,
        pedidos_ao_mesmo_tempo: usize,
        memoria_da_falha: Duration,
    ) -> Self {
        Self {
            estado: Mutex::new(Estado::vazio()),
            vagas: Semaphore::new(pedidos_ao_mesmo_tempo),
            teto_da_memoria,
            teto_de_uma_imagem,
            memoria_da_falha,
        }
    }

    fn estado(&self) -> MutexGuard<'_, Estado> {
        self.estado.lock().unwrap_or_else(PoisonError::into_inner)
    }

    pub(crate) async fn obter(&self, endereco: &str) -> Resultado {
        if !endereco.starts_with("https://") && !endereco.starts_with("http://") {
            return Err(ErroDeAcesso::DadosInvalidos);
        }
        let fila = {
            let mut estado = self.estado();
            if let Some(bytes) = estado.guardadas.get(endereco).cloned() {
                estado.tocar(endereco);
                return Ok(bytes);
            }
            let lembrada = estado
                .falhas
                .get(endereco)
                .filter(|(quando, _)| quando.elapsed() < self.memoria_da_falha)
                .map(|(_, erro)| *erro);
            if let Some(erro) = lembrada {
                return Err(erro);
            }
            Arc::clone(estado.em_andamento.entry(endereco.to_owned()).or_default())
        };
        let resultado = fila.get_or_init(|| self.buscar(endereco)).await.clone();
        self.concluir(endereco, &fila, &resultado);
        resultado
    }

    fn concluir(&self, endereco: &str, fila: &Fila, resultado: &Resultado) {
        let mut estado = self.estado();
        let ainda_e_a_mesma = estado
            .em_andamento
            .get(endereco)
            .is_some_and(|atual| Arc::ptr_eq(atual, fila));
        if ainda_e_a_mesma {
            estado.em_andamento.remove(endereco);
        }
        match resultado {
            Ok(bytes) => {
                estado.falhas.remove(endereco);
                estado.guardar(endereco, bytes, self.teto_da_memoria);
            }
            Err(erro) => estado.lembrar_falha(endereco, *erro),
        }
    }

    async fn buscar(&self, endereco: &str) -> Resultado {
        let _vaga = self
            .vagas
            .acquire()
            .await
            .map_err(|_| ErroDeAcesso::Servidor)?;
        let mut resposta = enviar(pedido_publico(endereco)).await?;
        let e_imagem = resposta
            .headers()
            .get(CONTENT_TYPE)
            .and_then(|tipo| tipo.to_str().ok())
            .is_some_and(|tipo| tipo.starts_with("image/"));
        let declarada_cabe = resposta
            .content_length()
            .is_none_or(|tamanho| tamanho <= self.teto_de_uma_imagem as u64);
        if !resposta.status().is_success() || !e_imagem || !declarada_cabe {
            return Err(ErroDeAcesso::Servidor);
        }
        let mut bytes = Vec::new();
        while let Some(pedaco) = resposta
            .chunk()
            .await
            .map_err(|_| ErroDeAcesso::SemConexao)?
        {
            if bytes.len() + pedaco.len() > self.teto_de_uma_imagem {
                return Err(ErroDeAcesso::Servidor);
            }
            bytes.extend_from_slice(&pedaco);
        }
        Ok(Arc::new(bytes))
    }
}

fn memoria() -> &'static Imagens {
    static MEMORIA: OnceLock<Imagens> = OnceLock::new();
    MEMORIA.get_or_init(|| {
        Imagens::novo(
            TETO_DA_MEMORIA,
            TETO_DE_UMA_IMAGEM,
            PEDIDOS_AO_MESMO_TEMPO,
            MEMORIA_DA_FALHA,
        )
    })
}

pub async fn baixar_imagem(endereco: String) -> Result<Vec<u8>, ErroDeAcesso> {
    memoria()
        .obter(&endereco)
        .await
        .map(|bytes| bytes.as_ref().clone())
}

#[cfg(test)]
mod testes {
    use std::sync::atomic::{AtomicBool, Ordering};

    use futures_util::future::join_all;

    use super::*;
    use crate::acesso::apoio::preparar;
    use crate::servidor_falso::{Recebido, Resposta, ServidorFalso};

    const PNG: &[u8] = b"\x89PNG\r\n\x1a\nimagem";
    const SOBRA: usize = 1 << 20;
    const UMA_IMAGEM: usize = 1 << 10;
    const SEM_ESPERA: Duration = Duration::ZERO;

    fn api_de_imagens(recebido: &Recebido) -> Resposta {
        match recebido.caminho.as_str() {
            caminho if caminho.starts_with("/ausente") => {
                Resposta::com_bytes(404, "image/png", PNG)
            }
            "/pagina.png" => Resposta::com_bytes(200, "text/html", b"<html></html>"),
            "/grande.png" => Resposta::com_bytes(200, "image/png", &[1u8; 2 * UMA_IMAGEM]),
            "/sem_tamanho.png" => {
                Resposta::com_bytes(200, "image/png", &[1u8; 2 * UMA_IMAGEM]).sem_tamanho()
            }
            "/cortada.png" => Resposta::com_bytes(200, "image/png", PNG).anunciando(UMA_IMAGEM),
            "/pequena_sem_tamanho.png" => Resposta::com_bytes(200, "image/png", PNG).sem_tamanho(),
            caminho if caminho.starts_with("/lenta.png") => {
                Resposta::com_bytes(200, "image/png", PNG).depois_de(Duration::from_millis(150))
            }
            caminho if caminho.starts_with("/img/") => {
                Resposta::com_bytes(200, "image/png", &[7u8; 100])
            }
            _ => Resposta::com_bytes(200, "image/png", PNG),
        }
    }

    async fn servidor() -> ServidorFalso {
        ServidorFalso::iniciar(api_de_imagens).await
    }

    fn imagens() -> Imagens {
        Imagens::novo(SOBRA, UMA_IMAGEM, PEDIDOS_AO_MESMO_TEMPO, MEMORIA_DA_FALHA)
    }

    #[tokio::test]
    async fn devolve_os_bytes_que_o_servidor_mandou() {
        let servidor = servidor().await;

        let bytes = imagens()
            .obter(&format!("{}/a.png", servidor.endereco))
            .await;

        assert_eq!(bytes.as_deref().map(Vec::as_slice), Ok(PNG));
    }

    #[tokio::test]
    async fn a_segunda_chamada_sai_da_memoria_sem_novo_pedido() {
        let servidor = servidor().await;
        let imagens = imagens();
        let endereco = format!("{}/a.png", servidor.endereco);

        imagens.obter(&endereco).await.unwrap();
        let segunda = imagens.obter(&endereco).await;

        assert_eq!(servidor.quantos("GET", "/a.png"), 1);
        assert_eq!(segunda.as_deref().map(Vec::as_slice), Ok(PNG));
    }

    #[tokio::test]
    async fn chamadas_ao_mesmo_tempo_para_o_mesmo_endereco_fazem_um_pedido_so() {
        let servidor = servidor().await;
        let imagens = imagens();
        let endereco = format!("{}/lenta.png", servidor.endereco);

        let todas = join_all((0..8).map(|_| imagens.obter(&endereco))).await;

        assert!(todas.iter().all(|resultado| resultado.is_ok()));
        assert_eq!(servidor.quantos("GET", "/lenta.png"), 1);
        assert_eq!(imagens.estado().bytes, PNG.len());
    }

    #[tokio::test]
    async fn o_pedido_nao_leva_a_sessao_nem_o_identificador_do_aparelho() {
        let (_serie, servidor) = preparar(api_de_imagens).await;

        imagens()
            .obter(&format!("{}/a.png", servidor.endereco))
            .await
            .unwrap();

        let recebido = servidor.recebidos().into_iter().next().unwrap();
        assert_eq!(recebido.portador(), None);
        assert!(!recebido.cabecalhos.contains_key("x-device-id"));
    }

    #[tokio::test]
    async fn resposta_que_nao_e_imagem_e_recusada() {
        let servidor = servidor().await;

        let resultado = imagens()
            .obter(&format!("{}/pagina.png", servidor.endereco))
            .await;

        assert_eq!(resultado, Err(ErroDeAcesso::Servidor));
    }

    #[tokio::test]
    async fn status_de_erro_vira_servidor() {
        let servidor = servidor().await;

        let resultado = imagens()
            .obter(&format!("{}/ausente.png", servidor.endereco))
            .await;

        assert_eq!(resultado, Err(ErroDeAcesso::Servidor));
    }

    #[tokio::test]
    async fn imagem_acima_do_teto_de_uma_imagem_e_recusada() {
        let servidor = servidor().await;

        let resultado = imagens()
            .obter(&format!("{}/grande.png", servidor.endereco))
            .await;

        assert_eq!(resultado, Err(ErroDeAcesso::Servidor));
    }

    #[tokio::test]
    async fn imagem_do_tamanho_exato_do_teto_passa() {
        let servidor = servidor().await;
        let imagens = Imagens::novo(
            SOBRA,
            2 * UMA_IMAGEM,
            PEDIDOS_AO_MESMO_TEMPO,
            MEMORIA_DA_FALHA,
        );

        let resultado = imagens
            .obter(&format!("{}/grande.png", servidor.endereco))
            .await;

        assert_eq!(resultado.map(|bytes| bytes.len()), Ok(2 * UMA_IMAGEM));
    }

    #[tokio::test]
    async fn corpo_sem_tamanho_anunciado_que_passa_do_teto_e_recusado() {
        let servidor = servidor().await;

        let resultado = imagens()
            .obter(&format!("{}/sem_tamanho.png", servidor.endereco))
            .await;

        assert_eq!(resultado, Err(ErroDeAcesso::Servidor));
    }

    #[tokio::test]
    async fn corpo_sem_tamanho_anunciado_dentro_do_teto_passa() {
        let servidor = servidor().await;

        let resultado = imagens()
            .obter(&format!("{}/pequena_sem_tamanho.png", servidor.endereco))
            .await;

        assert_eq!(resultado.as_deref().map(Vec::as_slice), Ok(PNG));
    }

    #[tokio::test]
    async fn corpo_cortado_no_meio_vira_sem_conexao() {
        let servidor = servidor().await;

        let resultado = imagens()
            .obter(&format!("{}/cortada.png", servidor.endereco))
            .await;

        assert_eq!(resultado, Err(ErroDeAcesso::SemConexao));
    }

    #[tokio::test]
    async fn sem_servidor_vira_sem_conexao() {
        let resultado = imagens().obter("http://127.0.0.1:1/a.png").await;

        assert_eq!(resultado, Err(ErroDeAcesso::SemConexao));
    }

    #[tokio::test]
    async fn endereco_que_nao_e_http_e_recusado_sem_pedir_nada() {
        let servidor = servidor().await;
        let imagens = imagens();

        for endereco in [
            "/uploads/a.webp",
            "file:///etc/passwd",
            "ftp://servidor/a.png",
            "",
        ] {
            assert_eq!(
                imagens.obter(endereco).await,
                Err(ErroDeAcesso::DadosInvalidos)
            );
        }

        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn a_falha_fica_lembrada_e_nao_repete_o_pedido() {
        let servidor = servidor().await;
        let imagens = imagens();
        let endereco = format!("{}/ausente.png", servidor.endereco);

        let primeira = imagens.obter(&endereco).await;
        let segunda = imagens.obter(&endereco).await;

        assert_eq!(
            (primeira, segunda),
            (Err(ErroDeAcesso::Servidor), Err(ErroDeAcesso::Servidor))
        );
        assert_eq!(servidor.quantos("GET", "/ausente.png"), 1);
    }

    #[tokio::test]
    async fn passado_o_tempo_da_falha_o_pedido_se_repete_e_o_acerto_apaga_a_falha() {
        let consertado = Arc::new(AtomicBool::new(false));
        let vigia = Arc::clone(&consertado);
        let servidor = ServidorFalso::iniciar(move |_| {
            if vigia.load(Ordering::SeqCst) {
                Resposta::com_bytes(200, "image/png", PNG)
            } else {
                Resposta::com(500, "{}")
            }
        })
        .await;
        let imagens = Imagens::novo(SOBRA, UMA_IMAGEM, PEDIDOS_AO_MESMO_TEMPO, SEM_ESPERA);
        let endereco = format!("{}/a.png", servidor.endereco);

        assert_eq!(imagens.obter(&endereco).await, Err(ErroDeAcesso::Servidor));
        consertado.store(true, Ordering::SeqCst);
        let depois = imagens.obter(&endereco).await;
        imagens.obter(&endereco).await.unwrap();

        assert_eq!(depois.as_deref().map(Vec::as_slice), Ok(PNG));
        assert_eq!(servidor.quantos("GET", "/a.png"), 2);
        assert!(imagens.estado().falhas.is_empty());
    }

    #[tokio::test]
    async fn a_memoria_solta_a_menos_usada_ao_passar_do_teto() {
        let servidor = servidor().await;
        let imagens = Imagens::novo(300, UMA_IMAGEM, PEDIDOS_AO_MESMO_TEMPO, MEMORIA_DA_FALHA);
        let endereco = |numero: u8| format!("{}/img/{numero}.png", servidor.endereco);
        let pedidos = |numero: u8| servidor.quantos("GET", &format!("/img/{numero}.png"));

        for numero in 1..=3 {
            imagens.obter(&endereco(numero)).await.unwrap();
        }
        imagens.obter(&endereco(1)).await.unwrap();
        imagens.obter(&endereco(4)).await.unwrap();
        imagens.obter(&endereco(1)).await.unwrap();
        imagens.obter(&endereco(2)).await.unwrap();

        assert_eq!(
            [pedidos(1), pedidos(2), pedidos(3), pedidos(4)],
            [1, 2, 1, 1]
        );
        assert_eq!(imagens.estado().bytes, 300);
    }

    #[tokio::test]
    async fn imagem_maior_que_a_memoria_inteira_e_devolvida_mas_nao_guardada() {
        let servidor = servidor().await;
        let imagens = Imagens::novo(
            UMA_IMAGEM,
            4 * UMA_IMAGEM,
            PEDIDOS_AO_MESMO_TEMPO,
            MEMORIA_DA_FALHA,
        );
        let endereco = format!("{}/grande.png", servidor.endereco);

        let primeira = imagens.obter(&endereco).await;
        imagens.obter(&endereco).await.unwrap();

        assert_eq!(primeira.map(|bytes| bytes.len()), Ok(2 * UMA_IMAGEM));
        assert_eq!(servidor.quantos("GET", "/grande.png"), 2);
        assert_eq!(imagens.estado().bytes, 0);
    }

    #[tokio::test]
    async fn imagem_do_tamanho_exato_da_memoria_e_guardada() {
        let servidor = servidor().await;
        let imagens = Imagens::novo(100, UMA_IMAGEM, PEDIDOS_AO_MESMO_TEMPO, MEMORIA_DA_FALHA);
        let endereco = format!("{}/img/1.png", servidor.endereco);

        imagens.obter(&endereco).await.unwrap();
        imagens.obter(&endereco).await.unwrap();

        assert_eq!(servidor.quantos("GET", "/img/1.png"), 1);
    }

    #[tokio::test]
    async fn a_lista_de_falhas_lembradas_nao_cresce_sem_limite() {
        let servidor = servidor().await;
        let imagens = imagens();

        for numero in 0..=FALHAS_LEMBRADAS {
            let endereco = format!("{}/ausente/{numero}.png", servidor.endereco);
            assert_eq!(imagens.obter(&endereco).await, Err(ErroDeAcesso::Servidor));
        }

        assert!(imagens.estado().falhas.len() <= FALHAS_LEMBRADAS);
        assert_eq!(imagens.estado().falhas.len(), 1);
    }

    #[tokio::test]
    async fn so_alguns_pedidos_ficam_abertos_ao_mesmo_tempo() {
        let servidor = servidor().await;
        let imagens = Imagens::novo(SOBRA, UMA_IMAGEM, 2, MEMORIA_DA_FALHA);
        let enderecos: Vec<String> = (0..6)
            .map(|numero| format!("{}/lenta.png?n={numero}", servidor.endereco))
            .collect();
        let inicio = Instant::now();

        join_all(enderecos.iter().map(|endereco| imagens.obter(endereco))).await;

        assert!(inicio.elapsed() >= Duration::from_millis(3 * 150 - 10));
    }

    #[tokio::test]
    async fn a_funcao_exposta_devolve_os_bytes_e_recusa_endereco_relativo() {
        let servidor = servidor().await;

        let bytes = baixar_imagem(format!("{}/exposta.png", servidor.endereco)).await;
        let relativo = baixar_imagem("/uploads/a.webp".into()).await;

        assert_eq!(bytes, Ok(PNG.to_vec()));
        assert_eq!(relativo, Err(ErroDeAcesso::DadosInvalidos));
    }
}
