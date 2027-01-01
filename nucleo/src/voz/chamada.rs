use std::collections::BTreeSet;
use std::future::{pending, Future};
use std::pin::Pin;
use std::time::Duration;

use tokio::sync::mpsc;
use tokio::time::{sleep_until, Instant};

use super::aparelhos::Escolhidos;
use super::credencial::Credencial;
use super::motor::Motor;
use super::presentes::Presentes;
use super::protocolo::{Comando, Evento};
use crate::api::sessao::ErroDeAcesso;
use crate::api::voz::{EstadoDaVoz, FaseDaVoz, MotivoDaFalhaDaVoz};
use crate::som::Som;

mod avisos;
mod pedidos;

pub(crate) enum Pedido {
    Entrar(String),
    Sair,
    Mudo(bool),
    Surdo(bool),
    Silenciar { pessoa: String, silenciado: bool },
    Aparelhos(Escolhidos),
}

pub(crate) type Busca = Pin<Box<dyn Future<Output = Result<Credencial, ErroDeAcesso>> + Send>>;
pub(crate) type Eventos = mpsc::UnboundedReceiver<Evento>;

pub(crate) trait Fabrica: Send + 'static {
    fn ligar(&mut self) -> Result<(Motor, Eventos), String>;
}

pub(crate) trait Credenciais: Send + 'static {
    fn obter(&self, canal: &str) -> Busca;
}

#[derive(Clone, Copy)]
pub(crate) struct Prazos {
    pub sala: Duration,
    pub volta_inicial: Duration,
    pub volta_maxima: Duration,
    pub tentativas_de_voltar: u32,
}

impl Default for Prazos {
    fn default() -> Self {
        Self {
            sala: Duration::from_secs(20),
            volta_inicial: Duration::from_secs(1),
            volta_maxima: Duration::from_secs(15),
            tentativas_de_voltar: 6,
        }
    }
}

pub(crate) struct Pecas<F, C> {
    pub fabrica: F,
    pub credenciais: C,
    pub prazos: Prazos,
    pub publicar: Box<dyn Fn(EstadoDaVoz) + Send>,
    pub mudar_sala: Box<dyn Fn(Option<String>) + Send>,
    pub tocar: Box<dyn Fn(Som) + Send>,
}

async fn proximo_evento(eventos: &mut Option<Eventos>) -> Option<Evento> {
    match eventos {
        Some(eventos) => eventos.recv().await,
        None => pending().await,
    }
}

async fn resultado_da_busca(busca: &mut Option<Busca>) -> Result<Credencial, ErroDeAcesso> {
    match busca {
        Some(busca) => busca.await,
        None => pending().await,
    }
}

async fn esperar(instante: Option<Instant>) {
    match instante {
        Some(instante) => sleep_until(instante).await,
        None => pending().await,
    }
}

pub(crate) struct Chamada<F, C> {
    fabrica: F,
    credenciais: C,
    prazos: Prazos,
    saida: Box<dyn Fn(EstadoDaVoz) + Send>,
    mudar_sala: Box<dyn Fn(Option<String>) + Send>,
    tocar: Box<dyn Fn(Som) + Send>,
    sossego: Option<Instant>,
    ultimo_aviso: Option<(Som, Instant)>,
    estado: EstadoDaVoz,
    publicado: Option<EstadoDaVoz>,
    presentes: Presentes,
    escolhidos: Escolhidos,
    mudo_antes_de_ensurdecer: bool,
    silenciados: BTreeSet<String>,
    motor: Option<Motor>,
    eventos: Option<Eventos>,
    busca: Option<Busca>,
    pronto: bool,
    aguardando: bool,
    instavel: bool,
    tentativa: u32,
    volta: Option<Instant>,
    prazo: Option<Instant>,
}

impl<F: Fabrica, C: Credenciais> Chamada<F, C> {
    pub(crate) fn nova(pecas: Pecas<F, C>) -> Self {
        Self {
            fabrica: pecas.fabrica,
            credenciais: pecas.credenciais,
            prazos: pecas.prazos,
            saida: pecas.publicar,
            mudar_sala: pecas.mudar_sala,
            tocar: pecas.tocar,
            sossego: None,
            ultimo_aviso: None,
            estado: EstadoDaVoz {
                fase: FaseDaVoz::Fora,
                canal: None,
                motivo: None,
                participantes: Vec::new(),
                eu_falando: false,
                mudo: false,
                surdo: false,
            },
            publicado: None,
            presentes: Presentes::default(),
            escolhidos: Escolhidos::default(),
            mudo_antes_de_ensurdecer: false,
            silenciados: BTreeSet::new(),
            motor: None,
            eventos: None,
            busca: None,
            pronto: false,
            aguardando: false,
            instavel: false,
            tentativa: 0,
            volta: None,
            prazo: None,
        }
    }

    pub(crate) async fn rodar(mut self, mut pedidos: mpsc::UnboundedReceiver<Pedido>) {
        self.publicar();
        loop {
            tokio::select! {
                pedido = pedidos.recv() => match pedido {
                    Some(pedido) => self.pedido(pedido),
                    None => break,
                },
                evento = proximo_evento(&mut self.eventos) => match evento {
                    Some(evento) => self.evento(evento),
                    None => self.motor_acabou(),
                },
                resultado = resultado_da_busca(&mut self.busca) => self.credencial(resultado),
                () = esperar(self.volta) => self.voltar(),
                () = esperar(self.prazo) => self.estourar(),
            }
        }
    }

    fn entrar(&mut self, canal: String) {
        let mesma = self.estado.canal.as_deref() == Some(canal.as_str());
        if mesma && self.estado.fase != FaseDaVoz::Falhou {
            return;
        }
        self.encerrar_chamada();
        self.estado.motivo = None;
        self.estado.canal = Some(canal.clone());
        self.estado.fase = FaseDaVoz::Entrando;
        (self.mudar_sala)(Some(canal));
        if self.ligar_motor() {
            self.publicar();
        }
    }

    fn sair(&mut self) {
        if self.estado.canal.is_none() {
            return;
        }
        (self.mudar_sala)(None);
        self.encerrar_chamada();
        self.estado.canal = None;
        self.estado.motivo = None;
        self.estado.fase = FaseDaVoz::Fora;
        self.publicar();
    }

    fn falhar(&mut self, motivo: MotivoDaFalhaDaVoz) {
        (self.mudar_sala)(None);
        self.encerrar_chamada();
        self.estado.motivo = Some(motivo);
        self.estado.fase = FaseDaVoz::Falhou;
        self.publicar();
    }

    fn encerrar_chamada(&mut self) {
        if matches!(self.estado.fase, FaseDaVoz::NaSala | FaseDaVoz::Voltando) {
            (self.tocar)(Som::Saiu);
        }
        self.limpar_tentativa();
        self.volta = None;
        self.tentativa = 0;
        self.presentes = Presentes::default();
        self.estado.eu_falando = false;
        self.descartar_motor();
    }

    fn limpar_tentativa(&mut self) {
        self.busca = None;
        self.prazo = None;
        self.aguardando = false;
        self.instavel = false;
    }

    fn ligar_motor(&mut self) -> bool {
        match self.fabrica.ligar() {
            Ok((motor, eventos)) => {
                self.motor = Some(motor);
                self.eventos = Some(eventos);
                self.pronto = false;
                true
            }
            Err(_) => {
                self.falhar(MotivoDaFalhaDaVoz::SemMotor);
                false
            }
        }
    }

    fn descartar_motor(&mut self) {
        self.eventos = None;
        self.pronto = false;
        if let Some(motor) = self.motor.take() {
            tokio::spawn(motor.encerrar());
        }
    }

    fn comandar(&self, comando: Comando) {
        if let Some(motor) = &self.motor {
            motor.enviar(comando);
        }
    }

    fn pedir_credencial(&mut self) {
        if let Some(canal) = self.estado.canal.as_deref() {
            self.busca = Some(self.credenciais.obter(canal));
        }
    }

    fn credencial(&mut self, resultado: Result<Credencial, ErroDeAcesso>) {
        self.busca = None;
        match resultado {
            Ok(credencial) => {
                self.comandar(Comando::Mudo(self.estado.mudo));
                self.comandar(Comando::Surdo(self.estado.surdo));
                for pessoa in &self.silenciados {
                    self.comandar(Comando::Silenciar {
                        pessoa: pessoa.clone(),
                        silenciado: true,
                    });
                }
                for comando in self.escolhidos.comandos_desde(&Escolhidos::default()) {
                    self.comandar(comando);
                }
                self.comandar(Comando::Sala {
                    url: credencial.url,
                    token: credencial.token,
                });
                self.aguardando = true;
                self.prazo = Some(Instant::now() + self.prazos.sala);
            }
            Err(_) if self.estado.fase == FaseDaVoz::Entrando => {
                self.falhar(MotivoDaFalhaDaVoz::SemCredencial);
            }
            Err(_) => {}
        }
    }

    fn evento(&mut self, evento: Evento) {
        match evento {
            Evento::Pronto => self.ao_ficar_pronto(),
            Evento::NaSala => self.ao_entrar(),
            Evento::Reconectando => self.ao_oscilar(),
            Evento::Reconectou => {
                self.instavel = false;
                self.sossegar();
                self.publicar();
            }
            Evento::CaiuDaSala { queda, .. } => self.ao_cair(queda),
            Evento::Chegou(par) => {
                if self.presentes.chegou(par) {
                    self.avisar_dos_outros(Som::Entrou);
                }
                self.publicar();
            }
            Evento::Saiu(par) => {
                if self.presentes.esquecer(&par) {
                    self.avisar_dos_outros(Som::Saiu);
                }
                self.publicar();
            }
            Evento::Falando { par: None, falando } => {
                self.estado.eu_falando = falando && !self.estado.mudo;
                self.publicar();
            }
            Evento::Falando {
                par: Some(par),
                falando,
            } => {
                self.presentes.marcar_fala(par, falando);
                self.publicar();
            }
            Evento::SinalDoPar { par, sinal, ligado } => {
                self.presentes.marcar_sinal(par, sinal, ligado);
                self.publicar();
            }
            Evento::Aparelhos { .. } => {}
            Evento::Erro(_) => self.ao_errar(),
            Evento::MotorCaiu(_) => self.ao_perder_o_motor(),
            Evento::SemMotor(_) => self.falhar(MotivoDaFalhaDaVoz::SemMotor),
        }
    }

    fn ao_ficar_pronto(&mut self) {
        self.pronto = true;
        if self.pode_tentar() {
            self.pedir_credencial();
        }
    }

    fn pode_tentar(&self) -> bool {
        let tentando = matches!(self.estado.fase, FaseDaVoz::Entrando | FaseDaVoz::Voltando);
        tentando && self.pronto && !self.aguardando && self.busca.is_none()
    }

    fn ao_entrar(&mut self) {
        let ativa = matches!(
            self.estado.fase,
            FaseDaVoz::Entrando | FaseDaVoz::Voltando | FaseDaVoz::NaSala
        );
        if !ativa {
            return;
        }
        let antes = self.estado.fase;
        self.limpar_tentativa();
        self.volta = None;
        self.tentativa = 0;
        self.estado.fase = FaseDaVoz::NaSala;
        self.estado.motivo = None;
        if antes != FaseDaVoz::NaSala {
            self.sossegar();
        }
        if antes == FaseDaVoz::Entrando {
            (self.tocar)(Som::Entrou);
        }
        self.publicar();
    }

    fn ao_oscilar(&mut self) {
        self.instavel = true;
        self.presentes.calar_todos();
        self.estado.eu_falando = false;
        self.publicar();
    }

    fn ao_cair(&mut self, queda: bool) {
        self.presentes = Presentes::default();
        self.estado.eu_falando = false;
        self.limpar_tentativa();
        match (self.estado.fase, queda) {
            (FaseDaVoz::NaSala, true) => {
                self.estado.fase = FaseDaVoz::Voltando;
                self.tentativa = 0;
                self.agendar_volta();
                self.publicar();
            }
            (FaseDaVoz::NaSala, false) => self.falhar(MotivoDaFalhaDaVoz::Encerrada),
            _ => self.publicar(),
        }
    }

    fn ao_errar(&mut self) {
        if !self.aguardando {
            return;
        }
        self.limpar_tentativa();
        if self.estado.fase == FaseDaVoz::Entrando {
            self.falhar(MotivoDaFalhaDaVoz::NaoEntrou);
        }
    }

    fn ao_perder_o_motor(&mut self) {
        self.pronto = false;
        self.presentes = Presentes::default();
        self.estado.eu_falando = false;
        self.limpar_tentativa();
        match self.estado.fase {
            FaseDaVoz::NaSala => {
                self.estado.fase = FaseDaVoz::Voltando;
                self.tentativa = 0;
                self.agendar_volta();
                self.publicar();
            }
            FaseDaVoz::Entrando => self.falhar(MotivoDaFalhaDaVoz::NaoEntrou),
            _ => self.publicar(),
        }
    }

    fn motor_acabou(&mut self) {
        self.eventos = None;
        self.motor = None;
        self.pronto = false;
        if self.estado.canal.is_some() && self.estado.fase != FaseDaVoz::Falhou {
            self.falhar(MotivoDaFalhaDaVoz::SemMotor);
        }
    }

    fn agendar_volta(&mut self) {
        let espera = self
            .prazos
            .volta_inicial
            .saturating_mul(2_u32.saturating_pow(self.tentativa))
            .min(self.prazos.volta_maxima);
        self.volta = Some(Instant::now() + espera);
    }

    fn voltar(&mut self) {
        self.volta = None;
        if self.estado.fase != FaseDaVoz::Voltando {
            return;
        }
        self.tentativa += 1;
        if self.tentativa > self.prazos.tentativas_de_voltar {
            self.falhar(MotivoDaFalhaDaVoz::NaoVoltou);
            return;
        }
        self.agendar_volta();
        if self.pode_tentar() {
            self.pedir_credencial();
        }
    }

    fn estourar(&mut self) {
        self.prazo = None;
        if !self.aguardando {
            return;
        }
        self.aguardando = false;
        match self.estado.fase {
            FaseDaVoz::Entrando => self.falhar(MotivoDaFalhaDaVoz::SemResposta),
            FaseDaVoz::Voltando => {
                self.descartar_motor();
                self.ligar_motor();
            }
            _ => {}
        }
    }

    fn publicar(&mut self) {
        let mut atual = self.estado.clone();
        if self.instavel && atual.fase == FaseDaVoz::NaSala {
            atual.fase = FaseDaVoz::Voltando;
        }
        atual.participantes = self.presentes.lista();
        for pessoa in &mut atual.participantes {
            pessoa.silenciado = self.silenciados.contains(&pessoa.id);
        }
        if self.publicado.as_ref() != Some(&atual) {
            (self.saida)(atual.clone());
            self.publicado = Some(atual);
        }
    }
}

#[cfg(test)]
mod testes {
    use std::collections::VecDeque;
    use std::sync::{Arc, Mutex};

    use serde_json::Value;
    use tokio::sync::oneshot;
    use tokio::task::JoinHandle;
    use tokio::time::sleep;

    use super::*;
    use crate::api::voz::ParticipanteDaVoz;
    use crate::voz::motor::{Filho, Lancador, Politica};

    const PRONTO: &str = r#"{"ev":"pronto"}"#;
    const NA_SALA: &str = r#"{"ev":"estado","v":"connected"}"#;
    const RECONECTANDO: &str = r#"{"ev":"estado","v":"reconnecting"}"#;
    const RECONECTOU: &str = r#"{"ev":"estado","v":"reconnected"}"#;
    const QUEDA: &str = r#"{"ev":"estado","tipo":"queda","v":"disconnected","msg":"SIGNAL_CLOSE"}"#;
    const FIM: &str = r#"{"ev":"estado","tipo":"fim","v":"disconnected"}"#;
    const ANA_CHEGOU: &str = r#"{"ev":"estado","par":"ana","v":"connected"}"#;
    const BIA_CHEGOU: &str = r#"{"ev":"estado","par":"bia","v":"connected"}"#;
    const ANA_SAIU: &str = r#"{"ev":"estado","par":"ana","v":"closed"}"#;
    const ANA_FALA: &str = r#"{"ev":"fala","par":"ana","v":"1"}"#;
    const BIA_MUDA: &str = r#"{"ev":"estado-da-voz","par":"bia","tipo":"mudo","v":"1"}"#;
    const ANA_ENSURDECEU: &str = r#"{"ev":"estado-da-voz","par":"ana","tipo":"surdo","v":"1"}"#;
    const EU_FALO: &str = r#"{"ev":"fala","v":"1"}"#;
    const ERRO: &str = r#"{"ev":"erro","msg":"entrar na sala: tempo esgotado"}"#;

    #[derive(Clone)]
    struct Sidecar {
        comandos: Arc<Mutex<Vec<String>>>,
        saida: Arc<Mutex<Option<mpsc::UnboundedSender<String>>>>,
        fim: Arc<Mutex<Option<oneshot::Sender<i32>>>>,
    }

    impl Sidecar {
        fn dizer(&self, linha: &str) {
            let saida = self.saida.lock().unwrap();
            let _ = saida
                .as_ref()
                .expect("a saída já fechou")
                .send(linha.into());
        }

        fn terminar(&self, codigo: i32) {
            drop(self.saida.lock().unwrap().take());
            if let Some(fim) = self.fim.lock().unwrap().take() {
                let _ = fim.send(codigo);
            }
        }

        fn comandos(&self) -> Vec<Value> {
            let linhas = self.comandos.lock().unwrap();
            linhas
                .iter()
                .map(|linha| serde_json::from_str(linha).unwrap())
                .collect()
        }

        fn nomes(&self) -> Vec<String> {
            let nome = |comando: &Value| comando["cmd"].as_str().unwrap().to_owned();
            self.comandos().iter().map(nome).collect()
        }

        fn tokens_da_sala(&self) -> Vec<String> {
            let token = |comando: &Value| comando["token"].as_str().map(str::to_owned);
            self.comandos().iter().filter_map(token).collect()
        }
    }

    fn sidecar_falso() -> (Filho, Sidecar) {
        let (entrada, mut recebe) = mpsc::unbounded_channel::<String>();
        let (envia, saida) = mpsc::unbounded_channel();
        let (informa, fim) = oneshot::channel();
        let sidecar = Sidecar {
            comandos: Arc::default(),
            saida: Arc::new(Mutex::new(Some(envia))),
            fim: Arc::new(Mutex::new(Some(informa))),
        };
        let anotados = Arc::clone(&sidecar.comandos);
        let ao_sair = sidecar.clone();
        tokio::spawn(async move {
            while let Some(linha) = recebe.recv().await {
                let sair = linha.contains(r#""cmd":"sair""#);
                anotados.lock().unwrap().push(linha);
                if sair {
                    ao_sair.terminar(0);
                }
            }
        });
        let filho = Filho {
            entrada,
            saida,
            fim,
            matar: Box::new(|| {}),
        };
        (filho, sidecar)
    }

    struct LancadorFalso {
        sidecars: Arc<Mutex<Vec<Sidecar>>>,
        recusa: bool,
    }

    impl Lancador for LancadorFalso {
        fn lancar(&mut self) -> Result<Filho, String> {
            if self.recusa {
                return Err("não abre".into());
            }
            let (filho, sidecar) = sidecar_falso();
            self.sidecars.lock().unwrap().push(sidecar);
            Ok(filho)
        }
    }

    struct FabricaFalsa {
        sidecars: Arc<Mutex<Vec<Sidecar>>>,
        sem_fabrica: bool,
        motor_que_nao_abre: bool,
    }

    impl Fabrica for FabricaFalsa {
        fn ligar(&mut self) -> Result<(Motor, Eventos), String> {
            if self.sem_fabrica {
                return Err("sem motor".into());
            }
            let lancador = LancadorFalso {
                sidecars: Arc::clone(&self.sidecars),
                recusa: self.motor_que_nao_abre,
            };
            Ok(Motor::ligar(lancador, Politica::default()))
        }
    }

    type Fila = Arc<Mutex<VecDeque<Result<Credencial, ErroDeAcesso>>>>;

    struct CredenciaisFalsas {
        canais: Arc<Mutex<Vec<String>>>,
        fila: Fila,
        atraso: Arc<Mutex<Duration>>,
    }

    impl Credenciais for CredenciaisFalsas {
        fn obter(&self, canal: &str) -> Busca {
            let mut canais = self.canais.lock().unwrap();
            canais.push(canal.to_owned());
            let numero = canais.len();
            let atraso = *self.atraso.lock().unwrap();
            let resultado = self.fila.lock().unwrap().pop_front().unwrap_or_else(|| {
                Ok(Credencial {
                    url: "wss://sala.exemplo.test".into(),
                    token: format!("jwt-{numero}"),
                })
            });
            Box::pin(async move {
                sleep(atraso).await;
                resultado
            })
        }
    }

    struct Teste {
        sons: Arc<Mutex<Vec<Som>>>,
        pedidos: mpsc::UnboundedSender<Pedido>,
        estados: Arc<Mutex<Vec<EstadoDaVoz>>>,
        salas: Arc<Mutex<Vec<Option<String>>>>,
        sidecars: Arc<Mutex<Vec<Sidecar>>>,
        canais: Arc<Mutex<Vec<String>>>,
        fila: Fila,
        atraso: Arc<Mutex<Duration>>,
        tarefa: JoinHandle<()>,
    }

    impl Drop for Teste {
        fn drop(&mut self) {
            self.tarefa.abort();
        }
    }

    async fn assentar() {
        sleep(Duration::from_millis(1)).await;
    }

    impl Teste {
        fn novo() -> Self {
            Self::montar(false, false)
        }

        fn montar(sem_fabrica: bool, motor_que_nao_abre: bool) -> Self {
            let sidecars = Arc::new(Mutex::new(Vec::new()));
            let estados = Arc::new(Mutex::new(Vec::new()));
            let salas = Arc::new(Mutex::new(Vec::new()));
            let canais = Arc::new(Mutex::new(Vec::new()));
            let fila = Fila::default();
            let atraso = Arc::new(Mutex::new(Duration::ZERO));
            let (anota_estado, anota_sala) = (Arc::clone(&estados), Arc::clone(&salas));
            let sons = Arc::new(Mutex::new(Vec::new()));
            let anota_som = Arc::clone(&sons);
            let chamada = Chamada::nova(Pecas {
                fabrica: FabricaFalsa {
                    sidecars: Arc::clone(&sidecars),
                    sem_fabrica,
                    motor_que_nao_abre,
                },
                credenciais: CredenciaisFalsas {
                    canais: Arc::clone(&canais),
                    fila: Arc::clone(&fila),
                    atraso: Arc::clone(&atraso),
                },
                prazos: Prazos::default(),
                publicar: Box::new(move |e| anota_estado.lock().unwrap().push(e)),
                mudar_sala: Box::new(move |s| anota_sala.lock().unwrap().push(s)),
                tocar: Box::new(move |som| anota_som.lock().unwrap().push(som)),
            });
            let (pedidos, recebidos) = mpsc::unbounded_channel();
            let tarefa = tokio::spawn(chamada.rodar(recebidos));
            Self {
                sons,
                pedidos,
                estados,
                salas,
                sidecars,
                canais,
                fila,
                atraso,
                tarefa,
            }
        }

        fn pedir(&self, pedido: Pedido) {
            self.pedidos.send(pedido).unwrap();
        }

        fn entrar(&self, canal: &str) {
            self.pedir(Pedido::Entrar(canal.into()));
        }

        fn ultimo(&self) -> EstadoDaVoz {
            self.estados.lock().unwrap().last().cloned().unwrap()
        }

        fn sons(&self) -> Vec<Som> {
            self.sons.lock().unwrap().clone()
        }

        fn publicacoes(&self) -> usize {
            self.estados.lock().unwrap().len()
        }

        fn sidecar(&self, numero: usize) -> Sidecar {
            self.sidecars.lock().unwrap()[numero].clone()
        }

        fn motores_abertos(&self) -> usize {
            self.sidecars.lock().unwrap().len()
        }

        fn credenciais_pedidas(&self) -> Vec<String> {
            self.canais.lock().unwrap().clone()
        }

        fn salas_pedidas(&self) -> Vec<Option<String>> {
            self.salas.lock().unwrap().clone()
        }

        fn falhar_proxima_credencial(&self) {
            self.fila
                .lock()
                .unwrap()
                .push_back(Err(ErroDeAcesso::Servidor));
        }

        async fn entrar_na_sala(&self, canal: &str) -> Sidecar {
            let abertos = self.motores_abertos();
            self.entrar(canal);
            assentar().await;
            let sidecar = self.sidecar(abertos);
            sidecar.dizer(PRONTO);
            assentar().await;
            sidecar.dizer(NA_SALA);
            assentar().await;
            sidecar
        }
    }

    fn participante(id: &str, falando: bool, mudo: bool, surdo: bool) -> ParticipanteDaVoz {
        ParticipanteDaVoz {
            id: id.into(),
            falando,
            mudo,
            surdo,
            silenciado: false,
        }
    }

    const CAIO_CHEGOU: &str = r#"{"ev":"estado","par":"caio","v":"connected"}"#;

    async fn passar_o_sossego() {
        sleep(Duration::from_secs(2)).await;
    }

    #[tokio::test(start_paused = true)]
    async fn os_tons_seguem_a_sala_e_calam_a_lista_de_quem_ja_estava() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        sidecar.dizer(ANA_CHEGOU);
        assentar().await;
        assert_eq!(teste.sons(), [Som::Entrou]);
        passar_o_sossego().await;
        sidecar.dizer(BIA_CHEGOU);
        sidecar.dizer(CAIO_CHEGOU);
        sidecar.dizer(ANA_SAIU);
        sidecar.dizer(ANA_SAIU);
        assentar().await;
        assert_eq!(teste.sons(), [Som::Entrou, Som::Entrou, Som::Saiu]);
        passar_o_sossego().await;
        teste.pedir(Pedido::Sair);
        assentar().await;
        assert_eq!(
            teste.sons(),
            [Som::Entrou, Som::Entrou, Som::Saiu, Som::Saiu]
        );
    }

    #[tokio::test(start_paused = true)]
    async fn sem_audio_os_tons_dos_outros_calam_e_os_seus_continuam() {
        let teste = Teste::novo();
        teste.pedir(Pedido::Surdo(true));
        let sidecar = teste.entrar_na_sala("v1").await;
        passar_o_sossego().await;
        sidecar.dizer(ANA_CHEGOU);
        assentar().await;
        teste.pedir(Pedido::Sair);
        assentar().await;
        assert_eq!(teste.sons(), [Som::Entrou, Som::Saiu]);
    }

    #[tokio::test(start_paused = true)]
    async fn oscilar_cair_e_voltar_nao_tocam_nada() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        sidecar.dizer(ANA_CHEGOU);
        passar_o_sossego().await;
        sidecar.dizer(RECONECTANDO);
        sidecar.dizer(ANA_SAIU);
        sidecar.dizer(RECONECTOU);
        sidecar.dizer(ANA_CHEGOU);
        passar_o_sossego().await;
        sidecar.dizer(QUEDA);
        passar_o_sossego().await;
        sidecar.dizer(NA_SALA);
        sidecar.dizer(ANA_CHEGOU);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::NaSala);
        assert_eq!(teste.sons(), [Som::Entrou]);
    }

    #[tokio::test(start_paused = true)]
    async fn entrada_que_falha_nao_toca_nada() {
        let teste = Teste::novo();
        teste.falhar_proxima_credencial();
        teste.entrar("v1");
        assentar().await;
        teste.sidecar(0).dizer(PRONTO);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        assert_eq!(teste.sons(), []);
    }

    #[tokio::test(start_paused = true)]
    async fn estado_inicial_e_fora_da_voz_sem_sala() {
        let teste = Teste::novo();
        assentar().await;
        let esperado = EstadoDaVoz {
            fase: FaseDaVoz::Fora,
            canal: None,
            motivo: None,
            participantes: vec![],
            eu_falando: false,
            mudo: false,
            surdo: false,
        };
        assert_eq!(*teste.estados.lock().unwrap(), vec![esperado]);
        assert_eq!(teste.salas_pedidas(), Vec::<Option<String>>::new());
    }

    #[tokio::test(start_paused = true)]
    async fn entrar_liga_o_motor_e_so_pede_a_sala_depois_do_pronto() {
        let teste = Teste::novo();
        teste.entrar("v1");
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Entrando);
        assert_eq!(teste.ultimo().canal.as_deref(), Some("v1"));
        assert_eq!(teste.salas_pedidas(), vec![Some("v1".to_string())]);
        assert_eq!(teste.credenciais_pedidas(), Vec::<String>::new());
        let sidecar = teste.sidecar(0);
        sidecar.dizer(PRONTO);
        assentar().await;
        assert_eq!(teste.credenciais_pedidas(), vec!["v1".to_string()]);
        assert_eq!(sidecar.nomes(), ["mudo", "surdo", "sala"]);
        assert_eq!(sidecar.tokens_da_sala(), ["jwt-1"]);
        assert_eq!(sidecar.comandos()[2]["url"], "wss://sala.exemplo.test");
        sidecar.dizer(NA_SALA);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::NaSala);
    }

    #[tokio::test(start_paused = true)]
    async fn entrar_manda_o_microfone_e_o_fone_escolhidos_antes_da_sala() {
        let teste = Teste::novo();
        teste.pedir(Pedido::Mudo(false));
        teste.pedir(Pedido::Surdo(true));
        let sidecar = {
            teste.entrar("v1");
            assentar().await;
            teste.sidecar(0)
        };
        sidecar.dizer(PRONTO);
        assentar().await;
        let comandos = sidecar.comandos();
        assert_eq!(sidecar.nomes(), ["mudo", "surdo", "sala"]);
        assert_eq!(comandos[0]["ligado"], true);
        assert_eq!(comandos[1]["ligado"], true);
        assert!(teste.ultimo().mudo && teste.ultimo().surdo);
    }

    #[tokio::test(start_paused = true)]
    async fn aparelho_escolhido_vai_antes_da_sala_e_a_volta_ao_padrao_vai_na_hora() {
        let teste = Teste::novo();
        teste.pedir(Pedido::Aparelhos(Escolhidos {
            saida: "Caixa".into(),
            entrada: String::new(),
        }));
        let sidecar = teste.entrar_na_sala("v1").await;
        assert_eq!(sidecar.nomes(), ["mudo", "surdo", "usar", "sala"]);
        assert_eq!(sidecar.comandos()[2]["id"], "Caixa");
        teste.pedir(Pedido::Aparelhos(Escolhidos::default()));
        assentar().await;
        assert_eq!(sidecar.nomes()[4..], ["usar"]);
        assert_eq!(sidecar.comandos()[4]["id"], "");
    }

    #[tokio::test(start_paused = true)]
    async fn mudo_e_surdo_durante_a_chamada_vao_ao_motor_e_ao_estado_sem_repetir() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        teste.pedir(Pedido::Mudo(true));
        teste.pedir(Pedido::Surdo(true));
        assentar().await;
        assert_eq!(sidecar.nomes()[3..], ["mudo", "surdo"]);
        assert!(teste.ultimo().mudo && teste.ultimo().surdo);
        let publicacoes = teste.publicacoes();
        teste.pedir(Pedido::Surdo(true));
        assentar().await;
        assert_eq!(teste.publicacoes(), publicacoes);
        teste.pedir(Pedido::Mudo(false));
        assentar().await;
        assert!(!teste.ultimo().mudo);
        assert_eq!(sidecar.comandos().last().unwrap()["ligado"], false);
    }

    #[tokio::test(start_paused = true)]
    async fn a_primeira_entrada_abre_o_microfone_e_a_troca_de_sala_mantem_o_que_a_pessoa_deixou() {
        let teste = Teste::novo();
        let primeiro = teste.entrar_na_sala("v1").await;
        assert_eq!(primeiro.comandos()[0]["ligado"], false);
        assert!(!teste.ultimo().mudo);
        teste.pedir(Pedido::Mudo(true));
        assentar().await;
        let segundo = teste.entrar_na_sala("v2").await;
        assert_eq!(segundo.comandos()[0]["ligado"], true);
        assert!(teste.ultimo().mudo);
    }

    #[tokio::test(start_paused = true)]
    async fn ensurdecer_fecha_o_microfone_e_voltar_a_ouvir_devolve_o_estado_anterior() {
        let teste = Teste::novo();
        teste.entrar_na_sala("v1").await;
        for mudo_antes in [false, true] {
            teste.pedir(Pedido::Mudo(mudo_antes));
            teste.pedir(Pedido::Surdo(true));
            assentar().await;
            assert!(teste.ultimo().mudo && teste.ultimo().surdo);
            teste.pedir(Pedido::Surdo(false));
            assentar().await;
            assert_eq!(teste.ultimo().mudo, mudo_antes);
            assert!(!teste.ultimo().surdo);
        }
    }

    #[tokio::test(start_paused = true)]
    async fn abrir_o_microfone_ensurdecido_volta_a_ouvir() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        teste.pedir(Pedido::Surdo(true));
        teste.pedir(Pedido::Mudo(false));
        assentar().await;
        assert!(!teste.ultimo().mudo && !teste.ultimo().surdo);
        let comandos = sidecar.comandos();
        let ultimos = &comandos[comandos.len() - 2..];
        assert_eq!(ultimos[0]["cmd"], "surdo");
        assert_eq!(ultimos[0]["ligado"], false);
        assert_eq!(ultimos[1]["cmd"], "mudo");
        assert_eq!(ultimos[1]["ligado"], false);
    }

    #[tokio::test(start_paused = true)]
    async fn voltar_depois_de_uma_queda_mantem_o_microfone_que_a_pessoa_abriu() {
        let teste = Teste::novo();
        let primeiro = teste.entrar_na_sala("v1").await;
        teste.pedir(Pedido::Mudo(false));
        assentar().await;
        primeiro.terminar(1);
        assentar().await;
        sleep(Duration::from_secs(1)).await;
        let segundo = teste.sidecar(1);
        segundo.dizer(PRONTO);
        assentar().await;
        assert_eq!(segundo.nomes(), ["mudo", "surdo", "sala"]);
        assert_eq!(segundo.comandos()[0]["ligado"], false);
        assert!(!teste.ultimo().mudo);
    }

    #[tokio::test(start_paused = true)]
    async fn silenciar_uma_pessoa_vale_na_hora_e_na_chamada_seguinte() {
        let teste = Teste::novo();
        let primeiro = teste.entrar_na_sala("v1").await;
        primeiro.dizer(ANA_CHEGOU);
        assentar().await;
        let silenciar = |silenciado| Pedido::Silenciar {
            pessoa: "ana".into(),
            silenciado,
        };
        teste.pedir(silenciar(true));
        assentar().await;
        assert!(teste.ultimo().participantes[0].silenciado);
        let comando = primeiro.comandos().pop().unwrap();
        assert_eq!(comando["cmd"], "volume");
        assert_eq!(comando["par"], "ana");
        assert_eq!(comando["volume"], 0);
        teste.pedir(Pedido::Sair);
        let segundo = teste.entrar_na_sala("v2").await;
        assert_eq!(segundo.nomes(), ["mudo", "surdo", "volume", "sala"]);
        teste.pedir(silenciar(false));
        assentar().await;
        assert_eq!(segundo.comandos().pop().unwrap()["volume"], 100);
    }

    #[tokio::test(start_paused = true)]
    async fn minha_fala_so_conta_com_o_microfone_aberto() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        teste.pedir(Pedido::Mudo(false));
        assentar().await;
        sidecar.dizer(EU_FALO);
        assentar().await;
        assert!(teste.ultimo().eu_falando);
        teste.pedir(Pedido::Mudo(true));
        assentar().await;
        assert!(!teste.ultimo().eu_falando);
        sidecar.dizer(EU_FALO);
        assentar().await;
        assert!(!teste.ultimo().eu_falando);
    }

    #[tokio::test(start_paused = true)]
    async fn quem_chega_fala_muda_e_sai_vira_a_lista_de_participantes() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        for linha in [BIA_CHEGOU, ANA_CHEGOU, ANA_FALA, BIA_MUDA, ANA_ENSURDECEU] {
            sidecar.dizer(linha);
        }
        assentar().await;
        assert_eq!(
            teste.ultimo().participantes,
            vec![
                participante("ana", true, false, true),
                participante("bia", false, true, false)
            ]
        );
        sidecar.dizer(ANA_SAIU);
        sidecar.dizer(ANA_CHEGOU);
        assentar().await;
        assert_eq!(
            teste.ultimo().participantes,
            vec![
                participante("ana", false, false, false),
                participante("bia", false, true, false)
            ]
        );
    }

    #[tokio::test(start_paused = true)]
    async fn credencial_negada_na_primeira_vez_falha_sem_tentar_de_novo() {
        let teste = Teste::novo();
        teste.falhar_proxima_credencial();
        teste.entrar("v1");
        assentar().await;
        let sidecar = teste.sidecar(0);
        sidecar.dizer(PRONTO);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        assert_eq!(
            teste.ultimo().motivo,
            Some(MotivoDaFalhaDaVoz::SemCredencial)
        );
        assert_eq!(teste.ultimo().canal.as_deref(), Some("v1"));
        assert_eq!(teste.salas_pedidas(), vec![Some("v1".to_string()), None]);
        assert_eq!(sidecar.nomes(), ["sair"]);
        sleep(Duration::from_secs(120)).await;
        assert_eq!(teste.credenciais_pedidas().len(), 1);
    }

    #[tokio::test(start_paused = true)]
    async fn erro_do_sidecar_ao_pedir_a_sala_falha_como_nao_entrou_mas_antes_disso_e_ignorado() {
        let teste = Teste::novo();
        teste.entrar("v1");
        assentar().await;
        let sidecar = teste.sidecar(0);
        sidecar.dizer(ERRO);
        sidecar.dizer(PRONTO);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Entrando);
        sidecar.dizer(ERRO);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        assert_eq!(teste.ultimo().motivo, Some(MotivoDaFalhaDaVoz::NaoEntrou));
        assert_eq!(sidecar.nomes().last().unwrap(), "sair");
    }

    #[tokio::test(start_paused = true)]
    async fn sala_sem_resposta_em_vinte_segundos_falha_e_desliga_o_motor() {
        let teste = Teste::novo();
        teste.entrar("v1");
        assentar().await;
        let sidecar = teste.sidecar(0);
        sidecar.dizer(PRONTO);
        assentar().await;
        sleep(Duration::from_secs(19)).await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Entrando);
        sleep(Duration::from_secs(2)).await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        assert_eq!(teste.ultimo().motivo, Some(MotivoDaFalhaDaVoz::SemResposta));
        assert_eq!(sidecar.nomes().last().unwrap(), "sair");
    }

    #[tokio::test(start_paused = true)]
    async fn queda_limpa_os_participantes_e_volta_com_credencial_nova() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        sidecar.dizer(ANA_CHEGOU);
        assentar().await;
        sidecar.dizer(QUEDA);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Voltando);
        assert_eq!(teste.ultimo().participantes, vec![]);
        sleep(Duration::from_millis(900)).await;
        assert_eq!(teste.credenciais_pedidas().len(), 1);
        sleep(Duration::from_millis(200)).await;
        assert_eq!(sidecar.tokens_da_sala(), ["jwt-1", "jwt-2"]);
        sidecar.dizer(NA_SALA);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::NaSala);
        sleep(Duration::from_secs(120)).await;
        assert_eq!(teste.credenciais_pedidas().len(), 2);
        assert_eq!(teste.motores_abertos(), 1);
    }

    #[tokio::test(start_paused = true)]
    async fn reconexao_do_proprio_motor_aparece_como_voltando_sem_pedir_credencial() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        for linha in [ANA_CHEGOU, ANA_FALA, EU_FALO, RECONECTANDO] {
            sidecar.dizer(linha);
        }
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Voltando);
        assert!(!teste.ultimo().eu_falando);
        assert_eq!(
            teste.ultimo().participantes,
            vec![participante("ana", false, false, false)]
        );
        sleep(Duration::from_secs(120)).await;
        assert_eq!(teste.credenciais_pedidas().len(), 1);
        sidecar.dizer(RECONECTOU);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::NaSala);
    }

    #[tokio::test(start_paused = true)]
    async fn queda_no_meio_da_reconexao_do_motor_volta_com_credencial_nova() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        sidecar.dizer(RECONECTANDO);
        sidecar.dizer(QUEDA);
        assentar().await;
        sleep(Duration::from_millis(1100)).await;
        assert_eq!(sidecar.tokens_da_sala(), ["jwt-1", "jwt-2"]);
        sidecar.dizer(NA_SALA);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::NaSala);
    }

    #[tokio::test(start_paused = true)]
    async fn queda_que_nunca_volta_tenta_seis_vezes_com_espera_dobrada_e_desiste() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        sidecar.dizer(QUEDA);
        assentar().await;
        let comeco = Instant::now();
        let tentativas_em = [1, 3, 7, 15, 30, 45];
        for (indice, segundos) in tentativas_em.into_iter().enumerate() {
            let marca = comeco + Duration::from_secs(segundos);
            sleep_until(marca - Duration::from_millis(10)).await;
            assert_eq!(teste.credenciais_pedidas().len(), indice + 1);
            sleep_until(marca + Duration::from_millis(10)).await;
            assert_eq!(teste.credenciais_pedidas().len(), indice + 2);
            assert_eq!(teste.ultimo().fase, FaseDaVoz::Voltando);
            sidecar.dizer(ERRO);
        }
        sleep_until(comeco + Duration::from_secs(60) + Duration::from_millis(10)).await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        assert_eq!(teste.ultimo().motivo, Some(MotivoDaFalhaDaVoz::NaoVoltou));
        assert_eq!(teste.salas_pedidas().last(), Some(&None));
        assert_eq!(teste.credenciais_pedidas().len(), 7);
    }

    #[tokio::test(start_paused = true)]
    async fn fim_da_sala_pelo_servidor_encerra_sem_tentar_voltar() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        sidecar.dizer(FIM);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        assert_eq!(teste.ultimo().motivo, Some(MotivoDaFalhaDaVoz::Encerrada));
        sleep(Duration::from_secs(60)).await;
        assert_eq!(teste.credenciais_pedidas().len(), 1);
    }

    #[tokio::test(start_paused = true)]
    async fn motor_que_cai_na_sala_volta_quando_o_motor_novo_ficar_pronto() {
        let teste = Teste::novo();
        let primeiro = teste.entrar_na_sala("v1").await;
        primeiro.terminar(1);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Voltando);
        sleep(Duration::from_secs(1)).await;
        assert_eq!(teste.motores_abertos(), 2);
        let segundo = teste.sidecar(1);
        segundo.dizer(PRONTO);
        assentar().await;
        assert_eq!(segundo.nomes(), ["mudo", "surdo", "sala"]);
        assert_eq!(segundo.tokens_da_sala(), ["jwt-2"]);
        segundo.dizer(NA_SALA);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::NaSala);
    }

    #[tokio::test(start_paused = true)]
    async fn motor_que_cai_antes_de_entrar_na_sala_falha_como_nao_entrou() {
        let teste = Teste::novo();
        teste.entrar("v1");
        assentar().await;
        teste.sidecar(0).terminar(1);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        assert_eq!(teste.ultimo().motivo, Some(MotivoDaFalhaDaVoz::NaoEntrou));
    }

    #[tokio::test(start_paused = true)]
    async fn sair_deixa_a_sala_desliga_o_motor_e_esquece_a_sala_de_voz() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        sidecar.dizer(ANA_CHEGOU);
        assentar().await;
        teste.pedir(Pedido::Sair);
        assentar().await;
        let estado = teste.ultimo();
        assert_eq!(estado.fase, FaseDaVoz::Fora);
        assert_eq!((estado.canal, estado.participantes), (None, vec![]));
        assert_eq!(teste.salas_pedidas(), vec![Some("v1".to_string()), None]);
        assert_eq!(sidecar.nomes().last().unwrap(), "sair");
        let publicacoes = teste.publicacoes();
        teste.pedir(Pedido::Sair);
        assentar().await;
        assert_eq!(teste.publicacoes(), publicacoes);
        assert_eq!(teste.salas_pedidas().len(), 2);
    }

    #[tokio::test(start_paused = true)]
    async fn sair_com_a_credencial_a_caminho_nao_manda_a_sala_depois() {
        let teste = Teste::novo();
        *teste.atraso.lock().unwrap() = Duration::from_secs(5);
        teste.entrar("v1");
        assentar().await;
        let sidecar = teste.sidecar(0);
        sidecar.dizer(PRONTO);
        assentar().await;
        teste.pedir(Pedido::Sair);
        sleep(Duration::from_secs(10)).await;
        assert_eq!(sidecar.nomes(), ["sair"]);
    }

    #[tokio::test(start_paused = true)]
    async fn entrar_em_outro_canal_troca_de_motor_e_pede_outra_credencial() {
        let teste = Teste::novo();
        let antigo = teste.entrar_na_sala("v1").await;
        antigo.dizer(ANA_CHEGOU);
        assentar().await;
        let novo = teste.entrar_na_sala("v2").await;
        assert_eq!(antigo.nomes().last().unwrap(), "sair");
        assert_eq!(novo.nomes(), ["mudo", "surdo", "sala"]);
        assert_eq!(teste.credenciais_pedidas(), ["v1", "v2"]);
        assert_eq!(teste.ultimo().canal.as_deref(), Some("v2"));
        assert_eq!(teste.ultimo().participantes, vec![]);
        assert_eq!(
            teste.salas_pedidas(),
            vec![Some("v1".to_string()), Some("v2".to_string())]
        );
    }

    #[tokio::test(start_paused = true)]
    async fn entrar_de_novo_no_mesmo_canal_nao_recomeca() {
        let teste = Teste::novo();
        teste.entrar_na_sala("v1").await;
        let publicacoes = teste.publicacoes();
        teste.entrar("v1");
        assentar().await;
        assert_eq!(teste.motores_abertos(), 1);
        assert_eq!(teste.credenciais_pedidas().len(), 1);
        assert_eq!(teste.publicacoes(), publicacoes);
    }

    #[tokio::test(start_paused = true)]
    async fn depois_de_falhar_entrar_no_mesmo_canal_tenta_do_zero() {
        let teste = Teste::novo();
        teste.falhar_proxima_credencial();
        teste.entrar("v1");
        assentar().await;
        teste.sidecar(0).dizer(PRONTO);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        let segundo = teste.entrar_na_sala("v1").await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::NaSala);
        assert_eq!(teste.ultimo().motivo, None);
        assert_eq!(segundo.tokens_da_sala(), ["jwt-2"]);
    }

    #[tokio::test(start_paused = true)]
    async fn sem_como_ligar_o_motor_falha_na_hora_e_nao_fica_na_sala() {
        let teste = Teste::montar(true, false);
        teste.entrar("v1");
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        assert_eq!(teste.ultimo().motivo, Some(MotivoDaFalhaDaVoz::SemMotor));
        assert_eq!(teste.salas_pedidas(), vec![Some("v1".to_string()), None]);
    }

    #[tokio::test(start_paused = true)]
    async fn motor_que_nao_abre_em_tres_tentativas_falha_como_sem_motor() {
        let teste = Teste::montar(false, true);
        teste.entrar("v1");
        sleep(Duration::from_secs(10)).await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        assert_eq!(teste.ultimo().motivo, Some(MotivoDaFalhaDaVoz::SemMotor));
        assert_eq!(teste.salas_pedidas().last(), Some(&None));
    }

    #[tokio::test(start_paused = true)]
    async fn credencial_negada_ao_voltar_nao_derruba_a_chamada_e_a_tentativa_seguinte_entra() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        sidecar.dizer(QUEDA);
        assentar().await;
        teste.falhar_proxima_credencial();
        sleep(Duration::from_millis(1_100)).await;
        assert_eq!(teste.credenciais_pedidas().len(), 2);
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Voltando);
        assert_eq!(sidecar.tokens_da_sala(), ["jwt-1"]);
        sleep(Duration::from_secs(2)).await;
        assert_eq!(sidecar.tokens_da_sala(), ["jwt-1", "jwt-3"]);
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Voltando);
    }

    #[tokio::test(start_paused = true)]
    async fn tentativa_sem_resposta_nao_empilha_outra_e_o_prazo_reinicia_o_motor() {
        let teste = Teste::novo();
        let antigo = teste.entrar_na_sala("v1").await;
        antigo.dizer(QUEDA);
        assentar().await;
        sleep(Duration::from_secs(10)).await;
        assert_eq!(teste.credenciais_pedidas().len(), 2);
        assert_eq!(antigo.tokens_da_sala(), ["jwt-1", "jwt-2"]);
        assert_eq!(teste.motores_abertos(), 1);
        sleep(Duration::from_secs(12)).await;
        assert_eq!(teste.motores_abertos(), 2);
        assert_eq!(antigo.nomes().last().unwrap(), "sair");
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Voltando);
        let novo = teste.sidecar(1);
        novo.dizer(PRONTO);
        assentar().await;
        assert_eq!(novo.nomes(), ["mudo", "surdo", "sala"]);
    }

    #[tokio::test(start_paused = true)]
    async fn motor_que_sai_sozinho_com_zero_falha_a_chamada() {
        let teste = Teste::novo();
        let sidecar = teste.entrar_na_sala("v1").await;
        sidecar.terminar(0);
        assentar().await;
        assert_eq!(teste.ultimo().fase, FaseDaVoz::Falhou);
        assert_eq!(teste.ultimo().motivo, Some(MotivoDaFalhaDaVoz::SemMotor));
        assert_eq!(teste.salas_pedidas().last(), Some(&None));
    }
}
