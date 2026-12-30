use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use tokio::sync::mpsc;
use tokio::task::AbortHandle;

use super::preferencias::{carregar_preferencias, Preferencias};
use super::voz_ao_vivo::SALA_DE_VOZ;
use crate::frb_generated::StreamSink;
use crate::voz::aparelhos::{self, Escolhidos};
use crate::voz::chamada::{Chamada, Pecas, Pedido, Prazos};
use crate::voz::credencial::CredenciaisDaApi;
use crate::voz::localizador::FabricaDoSidecar;

const PRAZO_PARA_LISTAR: Duration = Duration::from_secs(8);

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AparelhosDeVoz {
    pub saidas: Vec<String>,
    pub entradas: Vec<String>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FalhaDosAparelhos {
    SemMotor,
    NaoListou,
}

pub async fn listar_aparelhos_de_voz() -> Result<AparelhosDeVoz, FalhaDosAparelhos> {
    aparelhos::listar(&mut FabricaDoSidecar, PRAZO_PARA_LISTAR).await
}

fn escolhidos(preferencias: &Preferencias) -> Escolhidos {
    Escolhidos {
        saida: preferencias.saida_de_voz.clone(),
        entrada: preferencias.entrada_de_voz.clone(),
    }
}

pub(crate) fn aplicar_os_aparelhos(preferencias: &Preferencias) {
    pedir(Pedido::Aparelhos(escolhidos(preferencias)));
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FaseDaVoz {
    Fora,
    Entrando,
    NaSala,
    Voltando,
    Falhou,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MotivoDaFalhaDaVoz {
    SemMotor,
    SemCredencial,
    NaoEntrou,
    SemResposta,
    Encerrada,
    NaoVoltou,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ParticipanteDaVoz {
    pub id: String,
    pub falando: bool,
    pub mudo: bool,
    pub surdo: bool,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct EstadoDaVoz {
    pub fase: FaseDaVoz,
    pub canal: Option<String>,
    pub motivo: Option<MotivoDaFalhaDaVoz>,
    pub participantes: Vec<ParticipanteDaVoz>,
    pub eu_falando: bool,
    pub mudo: bool,
    pub surdo: bool,
}

struct Controle {
    pedidos: mpsc::UnboundedSender<Pedido>,
    tarefa: AbortHandle,
}

static CONTROLE: Mutex<Option<Controle>> = Mutex::new(None);

fn controle() -> MutexGuard<'static, Option<Controle>> {
    CONTROLE.lock().unwrap_or_else(PoisonError::into_inner)
}

fn pedir(pedido: Pedido) {
    if let Some(controle) = controle().as_ref() {
        let _ = controle.pedidos.send(pedido);
    }
}

pub(crate) fn parar_a_voz() {
    if let Some(antigo) = controle().take() {
        antigo.tarefa.abort();
    }
    SALA_DE_VOZ.send_replace(None);
}

pub async fn iniciar_voz(estados: StreamSink<EstadoDaVoz>) {
    parar_a_voz();
    let (pedidos, recebidos) = mpsc::unbounded_channel();
    let chamada = Chamada::nova(Pecas {
        fabrica: FabricaDoSidecar,
        credenciais: CredenciaisDaApi,
        prazos: Prazos::default(),
        publicar: Box::new(move |estado| {
            let _ = estados.add(estado);
        }),
        mudar_sala: Box::new(|sala| {
            SALA_DE_VOZ.send_replace(sala);
        }),
    });
    let tarefa = tokio::spawn(chamada.rodar(recebidos)).abort_handle();
    *controle() = Some(Controle { pedidos, tarefa });
    aplicar_os_aparelhos(&carregar_preferencias());
}

#[flutter_rust_bridge::frb(sync)]
pub fn entrar_na_voz(canal: String) {
    pedir(Pedido::Entrar(canal));
}

#[flutter_rust_bridge::frb(sync)]
pub fn sair_da_voz() {
    pedir(Pedido::Sair);
}

#[flutter_rust_bridge::frb(sync)]
pub fn silenciar_microfone(silenciado: bool) {
    pedir(Pedido::Mudo(silenciado));
}

#[flutter_rust_bridge::frb(sync)]
pub fn ensurdecer(ensurdecido: bool) {
    pedir(Pedido::Surdo(ensurdecido));
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::{preparar, SERIE};
    use crate::api::sessao::sair as sair_da_conta;
    use crate::servidor_falso::Resposta;
    use std::time::Duration;
    use tokio::task::JoinHandle;

    async fn terminou_cancelada(tarefa: JoinHandle<()>) -> bool {
        matches!(
            tokio::time::timeout(Duration::from_secs(5), tarefa).await,
            Ok(Err(erro)) if erro.is_cancelled()
        )
    }

    #[tokio::test]
    async fn parar_aborta_a_chamada_e_esquece_a_sala_de_voz() {
        let _serie = SERIE.lock().await;
        let pendente = tokio::spawn(std::future::pending::<()>());
        let (pedidos, mut recebidos) = mpsc::unbounded_channel();
        *controle() = Some(Controle {
            pedidos,
            tarefa: pendente.abort_handle(),
        });
        SALA_DE_VOZ.send_replace(Some("v1".into()));
        entrar_na_voz("v1".into());
        assert!(matches!(recebidos.recv().await, Some(Pedido::Entrar(canal)) if canal == "v1"));
        parar_a_voz();
        assert!(terminou_cancelada(pendente).await);
        assert_eq!(*SALA_DE_VOZ.borrow(), None);
        assert!(controle().is_none());
        sair_da_voz();
    }

    #[tokio::test]
    async fn sair_da_conta_encerra_a_chamada_de_voz() {
        let (_serie, _api) = preparar(|_| Resposta::com(200, "{}")).await;
        let pendente = tokio::spawn(std::future::pending::<()>());
        let (pedidos, _recebidos) = mpsc::unbounded_channel();
        *controle() = Some(Controle {
            pedidos,
            tarefa: pendente.abort_handle(),
        });
        SALA_DE_VOZ.send_replace(Some("v1".into()));
        sair_da_conta().await;
        assert!(terminou_cancelada(pendente).await);
        assert_eq!(*SALA_DE_VOZ.borrow(), None);
    }

    #[tokio::test]
    async fn cada_pedido_chega_a_chamada_na_ordem() {
        let _serie = SERIE.lock().await;
        let pendente = tokio::spawn(std::future::pending::<()>());
        let (pedidos, mut recebidos) = mpsc::unbounded_channel();
        *controle() = Some(Controle {
            pedidos,
            tarefa: pendente.abort_handle(),
        });
        silenciar_microfone(true);
        ensurdecer(true);
        sair_da_voz();
        assert!(matches!(recebidos.recv().await, Some(Pedido::Mudo(true))));
        assert!(matches!(recebidos.recv().await, Some(Pedido::Surdo(true))));
        assert!(matches!(recebidos.recv().await, Some(Pedido::Sair)));
        parar_a_voz();
    }
}
