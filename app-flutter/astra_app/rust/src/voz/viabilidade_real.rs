use std::env;
use std::path::PathBuf;
use std::process::Command;
use std::time::{Duration, Instant};

use tokio::sync::mpsc::UnboundedReceiver;
use tokio::time::timeout;

use super::motor::{Motor, Politica};
use super::processo::ProcessoDoMotor;
use super::protocolo::{Comando, Evento};

struct Ambiente {
    motor_de_voz: PathBuf,
    url: String,
    credencial: String,
}

fn ambiente() -> Ambiente {
    let variavel = |nome: &str| env::var(nome).unwrap_or_else(|_| panic!("falta {nome}"));
    Ambiente {
        motor_de_voz: PathBuf::from(variavel("ASTRA_VOZ_EXE")),
        url: variavel("ASTRA_VOZ_URL"),
        credencial: variavel("ASTRA_VOZ_CREDENCIAL"),
    }
}

struct Observador {
    ouvinte: UnboundedReceiver<Evento>,
    vistos: Vec<Evento>,
}

impl Observador {
    async fn aguardar(
        &mut self,
        limite: Duration,
        quer: impl Fn(&Evento) -> bool,
    ) -> Option<Duration> {
        let comeco = Instant::now();
        if self.vistos.iter().any(&quer) {
            return Some(Duration::ZERO);
        }
        loop {
            let restante = limite.checked_sub(comeco.elapsed())?;
            let evento = timeout(restante, self.ouvinte.recv()).await.ok()??;
            let achou = quer(&evento);
            self.vistos.push(evento);
            if achou {
                return Some(comeco.elapsed());
            }
        }
    }
}

fn ligar(ambiente: &Ambiente) -> (Motor, Observador) {
    let lancador = ProcessoDoMotor::novo(ambiente.motor_de_voz.clone());
    let (motor, ouvinte) = Motor::ligar(lancador, Politica::default());
    let observador = Observador {
        ouvinte,
        vistos: Vec::new(),
    };
    (motor, observador)
}

async fn entrar(motor: &Motor, observador: &mut Observador, ambiente: &Ambiente) -> Duration {
    let pronto = observador
        .aguardar(Duration::from_secs(10), |e| *e == Evento::Pronto)
        .await;
    assert!(pronto.is_some(), "o motor não ficou pronto");
    observador.vistos.clear();
    motor.enviar(Comando::Mudo(true));
    motor.enviar(Comando::Sala {
        url: ambiente.url.clone(),
        token: ambiente.credencial.clone(),
    });
    observador
        .aguardar(Duration::from_secs(15), |e| *e == Evento::NaSala)
        .await
        .expect("não entrou na sala")
}

fn matar_o_motor_de_voz() {
    let nucleo = std::process::id().to_string();
    let filhos = Command::new("pgrep")
        .args(["-P", &nucleo])
        .output()
        .expect("pgrep");
    let texto = String::from_utf8_lossy(&filhos.stdout).into_owned();
    let pid = texto
        .lines()
        .next()
        .expect("o núcleo deveria ter um filho")
        .to_string();
    let morto = Command::new("kill")
        .args(["-9", &pid])
        .status()
        .expect("kill");
    assert!(morto.success());
}

fn quer_a_fala_da(par: &'static str) -> impl Fn(&Evento) -> bool {
    move |e| matches!(e, Evento::Falando { par: Some(p), falando: true } if p == par)
}

#[tokio::test]
#[ignore = "pede o motor de voz real, um LiveKit local e aparelhos virtuais: ver ESTADO 0-KE"]
async fn viabilidade_entrada_escuta_queda_e_saida() {
    let ambiente = ambiente();
    let (motor, mut observador) = ligar(&ambiente);
    let entrada = entrar(&motor, &mut observador, &ambiente).await;
    println!("VIAB entrou em {} ms", entrada.as_millis());
    let chegada = observador
        .aguardar(Duration::from_secs(10), |e| {
            *e == Evento::Chegou("bia".into())
        })
        .await;
    println!("VIAB chegada da parceira: {chegada:?}");
    let escuta = observador
        .aguardar(Duration::from_secs(20), quer_a_fala_da("bia"))
        .await;
    println!("VIAB primeira escuta: {escuta:?}");
    let queda = Instant::now();
    matar_o_motor_de_voz();
    let caiu = observador
        .aguardar(Duration::from_secs(10), |e| {
            matches!(e, Evento::MotorCaiu(_))
        })
        .await;
    println!("VIAB queda avisada em: {caiu:?}");
    observador.vistos.clear();
    entrar(&motor, &mut observador, &ambiente).await;
    println!(
        "VIAB de volta à sala {} ms depois do kill",
        queda.elapsed().as_millis()
    );
    let encerrando = Instant::now();
    motor.encerrar().await;
    println!(
        "VIAB encerrar levou {} ms",
        encerrando.elapsed().as_millis()
    );
    assert!(chegada.is_some() && escuta.is_some() && caiu.is_some());
}

#[tokio::test]
#[ignore = "pede o motor de voz real, um LiveKit local e aparelhos virtuais: ver ESTADO 0-KE"]
async fn viabilidade_nucleo_que_morre_nao_deixa_fantasma() {
    let ambiente = ambiente();
    let (motor, mut observador) = ligar(&ambiente);
    entrar(&motor, &mut observador, &ambiente).await;
    println!("VIAB dentro da sala; abortando o núcleo");
    std::process::abort();
}
