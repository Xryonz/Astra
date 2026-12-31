use std::time::Duration;

use tokio::sync::{mpsc, oneshot};
use tokio::task::JoinHandle;
use tokio::time::{sleep, timeout, Instant};

use super::protocolo::{interpretar, Comando, Evento};

#[derive(Debug, Clone, Copy)]
pub struct Politica {
    pub espera_inicial: Duration,
    pub espera_maxima: Duration,
    pub tentativas_de_abrir: u32,
    pub prazo_do_sair: Duration,
}

impl Default for Politica {
    fn default() -> Self {
        Self {
            espera_inicial: Duration::from_millis(500),
            espera_maxima: Duration::from_secs(15),
            tentativas_de_abrir: 3,
            prazo_do_sair: Duration::from_secs(2),
        }
    }
}

pub struct Filho {
    pub entrada: mpsc::UnboundedSender<String>,
    pub saida: mpsc::UnboundedReceiver<String>,
    pub fim: oneshot::Receiver<i32>,
    pub matar: Box<dyn FnOnce() + Send>,
}

pub trait Lancador: Send + 'static {
    fn lancar(&mut self) -> Result<Filho, String>;
}

enum Pedido {
    Comando(Comando),
    Encerrar,
}

enum Desfecho {
    Encerrado,
    Terminou(i32),
}

pub struct Motor {
    pedidos: mpsc::UnboundedSender<Pedido>,
    tarefa: JoinHandle<()>,
}

impl Motor {
    pub fn ligar<L: Lancador>(
        lancador: L,
        politica: Politica,
    ) -> (Self, mpsc::UnboundedReceiver<Evento>) {
        let (pedidos, recebidos) = mpsc::unbounded_channel();
        let (eventos, ouvinte) = mpsc::unbounded_channel();
        let tarefa = tokio::spawn(supervisionar(lancador, politica, recebidos, eventos));
        (Self { pedidos, tarefa }, ouvinte)
    }

    pub fn enviar(&self, comando: Comando) -> bool {
        self.pedidos.send(Pedido::Comando(comando)).is_ok()
    }

    pub async fn encerrar(self) {
        let _ = self.pedidos.send(Pedido::Encerrar);
        let _ = self.tarefa.await;
    }
}

async fn supervisionar<L: Lancador>(
    mut lancador: L,
    politica: Politica,
    mut pedidos: mpsc::UnboundedReceiver<Pedido>,
    eventos: mpsc::UnboundedSender<Evento>,
) {
    let mut espera = politica.espera_inicial;
    let mut falhas_ao_abrir = 0;
    loop {
        let comeco = Instant::now();
        match lancador.lancar() {
            Err(motivo) => {
                falhas_ao_abrir += 1;
                if falhas_ao_abrir >= politica.tentativas_de_abrir {
                    let _ = eventos.send(Evento::SemMotor(motivo));
                    return;
                }
            }
            Ok(filho) => {
                falhas_ao_abrir = 0;
                match rodar(filho, politica, &mut pedidos, &eventos).await {
                    Desfecho::Encerrado | Desfecho::Terminou(0) => return,
                    Desfecho::Terminou(codigo) => {
                        let _ = eventos.send(Evento::MotorCaiu(format!("código {codigo}")));
                    }
                }
            }
        }
        let desta_vez = espera_desta_vez(espera, comeco.elapsed(), &politica);
        if !esperar(desta_vez, &mut pedidos).await {
            return;
        }
        espera = (desta_vez * 2).min(politica.espera_maxima);
    }
}

fn espera_desta_vez(atual: Duration, durou: Duration, politica: &Politica) -> Duration {
    if durou >= politica.espera_maxima {
        politica.espera_inicial
    } else {
        atual
    }
}

async fn esperar(espera: Duration, pedidos: &mut mpsc::UnboundedReceiver<Pedido>) -> bool {
    let fim = sleep(espera);
    tokio::pin!(fim);
    loop {
        tokio::select! {
            () = &mut fim => return true,
            pedido = pedidos.recv() => match pedido {
                Some(Pedido::Comando(_)) => {}
                Some(Pedido::Encerrar) | None => return false,
            },
        }
    }
}

async fn rodar(
    mut filho: Filho,
    politica: Politica,
    pedidos: &mut mpsc::UnboundedReceiver<Pedido>,
    eventos: &mpsc::UnboundedSender<Evento>,
) -> Desfecho {
    loop {
        tokio::select! {
            linha = filho.saida.recv() => match linha {
                Some(linha) => {
                    if let Some(evento) = interpretar(&linha) {
                        let _ = eventos.send(evento);
                    }
                }
                None => break,
            },
            pedido = pedidos.recv() => match pedido {
                Some(Pedido::Comando(comando)) => {
                    let _ = filho.entrada.send(comando.linha());
                }
                Some(Pedido::Encerrar) | None => {
                    fechar(filho, politica.prazo_do_sair).await;
                    return Desfecho::Encerrado;
                }
            },
        }
    }
    match timeout(politica.prazo_do_sair, &mut filho.fim).await {
        Ok(codigo) => Desfecho::Terminou(codigo.unwrap_or(-1)),
        Err(_) => {
            (filho.matar)();
            Desfecho::Terminou(-1)
        }
    }
}

async fn fechar(mut filho: Filho, prazo: Duration) {
    let _ = filho.entrada.send(Comando::Sair.linha());
    if timeout(prazo, &mut filho.fim).await.is_err() {
        (filho.matar)();
    }
}

#[cfg(test)]
mod testes {
    use std::collections::VecDeque;
    use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
    use std::sync::{Arc, Mutex};

    use super::*;

    struct ControleDoFalso {
        saida: Option<mpsc::UnboundedSender<String>>,
        entrada: mpsc::UnboundedReceiver<String>,
        fim: Option<oneshot::Sender<i32>>,
        morto: Arc<AtomicBool>,
    }

    impl ControleDoFalso {
        fn dizer(&self, linha: &str) {
            let saida = self.saida.as_ref().expect("a saída já fechou");
            saida
                .send(linha.into())
                .expect("o motor falso deveria ouvir");
        }

        fn terminar(&mut self, codigo: i32) {
            drop(self.saida.take());
            let fim = self.fim.take().expect("o fim já foi dado");
            fim.send(codigo).expect("o motor falso deveria ouvir o fim");
        }
    }

    fn falso() -> (Filho, ControleDoFalso) {
        let (entrada, recebe) = mpsc::unbounded_channel();
        let (envia, saida) = mpsc::unbounded_channel();
        let (informa, fim) = oneshot::channel();
        let morto = Arc::new(AtomicBool::new(false));
        let marca = Arc::clone(&morto);
        let filho = Filho {
            entrada,
            saida,
            fim,
            matar: Box::new(move || marca.store(true, Ordering::SeqCst)),
        };
        let controle = ControleDoFalso {
            saida: Some(envia),
            entrada: recebe,
            fim: Some(informa),
            morto,
        };
        (filho, controle)
    }

    struct Roteiro {
        fila: VecDeque<Result<Filho, String>>,
        lancamentos: Arc<AtomicUsize>,
        instantes: Arc<Mutex<Vec<Instant>>>,
    }

    impl Roteiro {
        fn nova(fila: Vec<Result<Filho, String>>) -> Self {
            Self {
                fila: fila.into(),
                lancamentos: Arc::new(AtomicUsize::new(0)),
                instantes: Arc::new(Mutex::new(Vec::new())),
            }
        }
    }

    impl Lancador for Roteiro {
        fn lancar(&mut self) -> Result<Filho, String> {
            self.lancamentos.fetch_add(1, Ordering::SeqCst);
            self.instantes
                .lock()
                .expect("o relógio do roteiro travou")
                .push(Instant::now());
            self.fila
                .pop_front()
                .unwrap_or_else(|| Err("sem motor no roteiro".into()))
        }
    }

    fn roteiro(fila: Vec<Result<Filho, String>>) -> (Roteiro, Arc<AtomicUsize>) {
        let roteiro = Roteiro::nova(fila);
        let lancamentos = Arc::clone(&roteiro.lancamentos);
        (roteiro, lancamentos)
    }

    fn lancamentos_em(instantes: &Arc<Mutex<Vec<Instant>>>) -> Vec<Instant> {
        instantes
            .lock()
            .expect("o relógio do roteiro travou")
            .clone()
    }

    fn intervalos(instantes: &[Instant]) -> Vec<Duration> {
        instantes
            .windows(2)
            .map(|par| par[1].duration_since(par[0]))
            .collect()
    }

    fn rapida() -> Politica {
        Politica {
            espera_inicial: Duration::from_millis(5),
            espera_maxima: Duration::from_millis(40),
            tentativas_de_abrir: 3,
            prazo_do_sair: Duration::from_millis(60),
        }
    }

    async fn proximo(ouvinte: &mut mpsc::UnboundedReceiver<Evento>) -> Option<Evento> {
        timeout(Duration::from_secs(2), ouvinte.recv())
            .await
            .expect("o evento deveria chegar a tempo")
    }

    #[tokio::test]
    async fn evento_do_motor_chega_interpretado() {
        let (filho, controle) = falso();
        let (roteiro, _) = roteiro(vec![Ok(filho)]);
        let (_motor, mut ouvinte) = Motor::ligar(roteiro, rapida());
        controle.dizer(r#"{"ev":"pronto"}"#);
        assert_eq!(proximo(&mut ouvinte).await, Some(Evento::Pronto));
    }

    #[tokio::test]
    async fn linha_ilegivel_e_ignorada_e_a_seguinte_chega() {
        let (filho, controle) = falso();
        let (roteiro, _) = roteiro(vec![Ok(filho)]);
        let (_motor, mut ouvinte) = Motor::ligar(roteiro, rapida());
        controle.dizer("isto não é json");
        controle.dizer(r#"{"ev":"estado","v":"connected"}"#);
        assert_eq!(proximo(&mut ouvinte).await, Some(Evento::NaSala));
    }

    #[tokio::test]
    async fn comando_vira_uma_linha_na_entrada_do_motor() {
        let (filho, mut controle) = falso();
        let (roteiro, _) = roteiro(vec![Ok(filho)]);
        let (motor, _ouvinte) = Motor::ligar(roteiro, rapida());
        assert!(motor.enviar(Comando::Mudo(true)));
        let linha = controle
            .entrada
            .recv()
            .await
            .expect("a linha deveria chegar");
        assert_eq!(linha, r#"{"cmd":"mudo","ligado":true}"#);
    }

    #[tokio::test]
    async fn queda_avisa_e_abre_o_motor_de_novo() {
        let (primeiro, mut queda) = falso();
        let (segundo, volta) = falso();
        let (roteiro, lancamentos) = roteiro(vec![Ok(primeiro), Ok(segundo)]);
        let (_motor, mut ouvinte) = Motor::ligar(roteiro, rapida());
        queda.terminar(139);
        assert_eq!(
            proximo(&mut ouvinte).await,
            Some(Evento::MotorCaiu("código 139".into()))
        );
        volta.dizer(r#"{"ev":"pronto"}"#);
        assert_eq!(proximo(&mut ouvinte).await, Some(Evento::Pronto));
        assert_eq!(lancamentos.load(Ordering::SeqCst), 2);
    }

    #[tokio::test]
    async fn saida_com_codigo_zero_nao_abre_o_motor_de_novo() {
        let (filho, mut controle) = falso();
        let (roteiro, lancamentos) = roteiro(vec![Ok(filho)]);
        let (_motor, mut ouvinte) = Motor::ligar(roteiro, rapida());
        controle.terminar(0);
        assert_eq!(proximo(&mut ouvinte).await, None);
        assert_eq!(lancamentos.load(Ordering::SeqCst), 1);
    }

    #[tokio::test]
    async fn tres_falhas_ao_abrir_desistem_e_avisam() {
        let falha = || Err("o sistema recusou".to_string());
        let (roteiro, lancamentos) = roteiro(vec![falha(), falha(), falha(), falha()]);
        let (_motor, mut ouvinte) = Motor::ligar(roteiro, rapida());
        assert_eq!(
            proximo(&mut ouvinte).await,
            Some(Evento::SemMotor("o sistema recusou".into()))
        );
        assert_eq!(lancamentos.load(Ordering::SeqCst), 3);
    }

    #[tokio::test]
    async fn uma_falha_ao_abrir_seguida_de_sucesso_nao_desiste() {
        let (filho, controle) = falso();
        let (roteiro, lancamentos) = roteiro(vec![Err("ocupado".into()), Ok(filho)]);
        let (_motor, mut ouvinte) = Motor::ligar(roteiro, rapida());
        controle.dizer(r#"{"ev":"pronto"}"#);
        assert_eq!(proximo(&mut ouvinte).await, Some(Evento::Pronto));
        assert_eq!(lancamentos.load(Ordering::SeqCst), 2);
    }

    #[tokio::test]
    async fn falhas_ao_abrir_recomecam_depois_de_um_motor_que_abriu() {
        let (filho, mut controle) = falso();
        controle.terminar(1);
        let (roteiro, lancamentos) = roteiro(vec![Err("ocupado".into()), Ok(filho)]);
        let (_motor, mut ouvinte) = Motor::ligar(roteiro, rapida());
        let queda = proximo(&mut ouvinte).await;
        assert!(matches!(queda, Some(Evento::MotorCaiu(_))));
        let desistencia = proximo(&mut ouvinte).await;
        assert!(matches!(desistencia, Some(Evento::SemMotor(_))));
        assert_eq!(lancamentos.load(Ordering::SeqCst), 5);
    }

    #[tokio::test]
    async fn encerrar_manda_sair_e_nao_mata_quem_sai_a_tempo() {
        let (filho, mut controle) = falso();
        let (roteiro, _) = roteiro(vec![Ok(filho)]);
        let (motor, _ouvinte) = Motor::ligar(roteiro, rapida());
        let encerrando = tokio::spawn(motor.encerrar());
        let linha = controle
            .entrada
            .recv()
            .await
            .expect("o sair deveria chegar");
        assert_eq!(linha, r#"{"cmd":"sair"}"#);
        controle.terminar(0);
        encerrando.await.expect("o encerramento deveria terminar");
        assert!(!controle.morto.load(Ordering::SeqCst));
    }

    #[tokio::test]
    async fn encerrar_mata_o_motor_que_nao_responde_ao_sair() {
        let (filho, controle) = falso();
        let (roteiro, _) = roteiro(vec![Ok(filho)]);
        let (motor, _ouvinte) = Motor::ligar(roteiro, rapida());
        motor.encerrar().await;
        assert!(controle.morto.load(Ordering::SeqCst));
    }

    #[tokio::test]
    async fn motor_solto_sem_encerrar_tambem_recebe_o_sair() {
        let (filho, mut controle) = falso();
        let (roteiro, _) = roteiro(vec![Ok(filho)]);
        let (motor, ouvinte) = Motor::ligar(roteiro, rapida());
        drop(motor);
        drop(ouvinte);
        let linha = controle
            .entrada
            .recv()
            .await
            .expect("o sair deveria chegar");
        assert_eq!(linha, r#"{"cmd":"sair"}"#);
    }

    #[tokio::test]
    async fn encerrar_na_espera_da_queda_nao_cumpre_a_espera() {
        let (filho, mut controle) = falso();
        let (roteiro, _) = roteiro(vec![Ok(filho)]);
        let lenta = Politica {
            espera_inicial: Duration::from_secs(30),
            ..rapida()
        };
        let (motor, mut ouvinte) = Motor::ligar(roteiro, lenta);
        controle.terminar(1);
        assert!(matches!(
            proximo(&mut ouvinte).await,
            Some(Evento::MotorCaiu(_))
        ));
        timeout(Duration::from_secs(2), motor.encerrar())
            .await
            .expect("o encerramento não deveria esperar os 30 s");
    }

    #[tokio::test]
    async fn motor_que_fecha_a_saida_sem_terminar_e_morto_depois_do_prazo() {
        let (filho, mut controle) = falso();
        let (roteiro, _) = roteiro(vec![Ok(filho)]);
        let (_motor, mut ouvinte) = Motor::ligar(roteiro, rapida());
        drop(controle.saida.take());
        assert!(matches!(
            proximo(&mut ouvinte).await,
            Some(Evento::MotorCaiu(_))
        ));
        assert!(controle.morto.load(Ordering::SeqCst));
    }

    #[tokio::test]
    async fn espera_descarta_comando_e_acaba_no_prazo() {
        let (pedidos, mut recebidos) = mpsc::unbounded_channel();
        pedidos
            .send(Pedido::Comando(Comando::Deixar))
            .expect("o canal deveria estar aberto");
        assert!(esperar(Duration::from_millis(20), &mut recebidos).await);
    }

    #[tokio::test]
    async fn espera_acaba_ao_encerrar_ou_ao_perder_o_dono() {
        let (pedidos, mut recebidos) = mpsc::unbounded_channel();
        pedidos
            .send(Pedido::Encerrar)
            .expect("o canal deveria estar aberto");
        assert!(!esperar(Duration::from_secs(30), &mut recebidos).await);
        let (pedidos, mut recebidos) = mpsc::unbounded_channel::<Pedido>();
        drop(pedidos);
        assert!(!esperar(Duration::from_secs(30), &mut recebidos).await);
    }

    #[test]
    fn motor_que_viveu_mais_que_a_espera_maxima_volta_a_espera_inicial() {
        let politica = Politica::default();
        let atual = Duration::from_secs(8);
        assert_eq!(
            espera_desta_vez(atual, Duration::from_secs(20), &politica),
            politica.espera_inicial
        );
        assert_eq!(
            espera_desta_vez(atual, Duration::from_secs(2), &politica),
            atual
        );
    }

    #[tokio::test(start_paused = true)]
    async fn espera_entre_aberturas_dobra_ate_o_teto() {
        let mut fila = Vec::new();
        for _ in 0..5 {
            let (filho, mut controle) = falso();
            controle.terminar(1);
            fila.push(Ok(filho));
        }
        let (ultimo, vivo) = falso();
        fila.push(Ok(ultimo));
        let roteiro = Roteiro::nova(fila);
        let instantes = Arc::clone(&roteiro.instantes);
        let (_motor, mut ouvinte) = Motor::ligar(roteiro, rapida());
        vivo.dizer(r#"{"ev":"pronto"}"#);
        for _ in 0..5 {
            let evento = proximo(&mut ouvinte).await;
            assert!(matches!(evento, Some(Evento::MotorCaiu(_))));
        }
        assert_eq!(proximo(&mut ouvinte).await, Some(Evento::Pronto));
        let esperadas: Vec<Duration> = [5, 10, 20, 40, 40]
            .into_iter()
            .map(Duration::from_millis)
            .collect();
        assert_eq!(intervalos(&lancamentos_em(&instantes)), esperadas);
    }

    #[tokio::test(start_paused = true)]
    async fn motor_que_viveu_bastante_volta_a_espera_inicial_ao_cair() {
        let (primeiro, mut cai_logo) = falso();
        cai_logo.terminar(1);
        let (segundo, mut cai_depois) = falso();
        let (terceiro, volta) = falso();
        let roteiro = Roteiro::nova(vec![Ok(primeiro), Ok(segundo), Ok(terceiro)]);
        let instantes = Arc::clone(&roteiro.instantes);
        let (_motor, mut ouvinte) = Motor::ligar(roteiro, rapida());
        let primeira_queda = proximo(&mut ouvinte).await;
        assert!(matches!(primeira_queda, Some(Evento::MotorCaiu(_))));
        sleep(Duration::from_millis(100)).await;
        cai_depois.terminar(1);
        let caiu_em = Instant::now();
        let segunda_queda = proximo(&mut ouvinte).await;
        assert!(matches!(segunda_queda, Some(Evento::MotorCaiu(_))));
        volta.dizer(r#"{"ev":"pronto"}"#);
        assert_eq!(proximo(&mut ouvinte).await, Some(Evento::Pronto));
        let lancados = lancamentos_em(&instantes);
        assert_eq!(
            lancados[2].duration_since(caiu_em),
            Duration::from_millis(5)
        );
    }

    #[test]
    fn politica_de_fabrica_segue_a_do_kotlin() {
        let politica = Politica::default();
        assert_eq!(politica.espera_inicial, Duration::from_millis(500));
        assert_eq!(politica.espera_maxima, Duration::from_secs(15));
        assert_eq!(politica.tentativas_de_abrir, 3);
        assert_eq!(politica.prazo_do_sair, Duration::from_secs(2));
    }
}
