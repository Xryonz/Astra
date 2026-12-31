use std::time::Duration;

use tokio::time::timeout;

use super::chamada::{Eventos, Fabrica};
use super::motor::Motor;
use super::protocolo::{Comando, Evento, Sentido};
use crate::api::voz::{AparelhosDeVoz, FalhaDosAparelhos};

const ENTRADA_QUE_REPETE_O_PADRAO: &str = "default: ";

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Escolhidos {
    pub saida: String,
    pub entrada: String,
}

impl Escolhidos {
    pub(crate) fn comandos_desde(&self, anteriores: &Self) -> Vec<Comando> {
        [
            (Sentido::Saida, &self.saida, &anteriores.saida),
            (Sentido::Entrada, &self.entrada, &anteriores.entrada),
        ]
        .into_iter()
        .filter(|(_, agora, antes)| agora != antes)
        .map(|(sentido, nome, _)| Comando::Usar {
            sentido,
            nome: nome.clone(),
        })
        .collect()
    }
}

pub(crate) async fn listar<F: Fabrica>(
    fabrica: &mut F,
    prazo: Duration,
) -> Result<AparelhosDeVoz, FalhaDosAparelhos> {
    let (motor, mut eventos) = fabrica.ligar().map_err(|_| FalhaDosAparelhos::SemMotor)?;
    let lidos = timeout(prazo, perguntar(&motor, &mut eventos)).await;
    motor.encerrar().await;
    lidos.unwrap_or(Err(FalhaDosAparelhos::NaoListou))
}

async fn perguntar(
    motor: &Motor,
    eventos: &mut Eventos,
) -> Result<AparelhosDeVoz, FalhaDosAparelhos> {
    let (mut saidas, mut entradas) = (None, None);
    loop {
        match eventos.recv().await {
            Some(Evento::Pronto) => {
                motor.enviar(Comando::Aparelhos);
            }
            Some(Evento::Aparelhos { sentido, nomes }) => {
                let destino = match sentido {
                    Sentido::Saida => &mut saidas,
                    Sentido::Entrada => &mut entradas,
                };
                *destino = Some(sem_a_entrada_do_padrao(nomes));
            }
            Some(Evento::Erro(_)) => return Err(FalhaDosAparelhos::NaoListou),
            Some(Evento::MotorCaiu(_) | Evento::SemMotor(_)) | None => {
                return Err(FalhaDosAparelhos::SemMotor)
            }
            Some(_) => {}
        }
        if let (Some(saidas), Some(entradas)) = (&saidas, &entradas) {
            return Ok(AparelhosDeVoz {
                saidas: saidas.clone(),
                entradas: entradas.clone(),
            });
        }
    }
}

fn sem_a_entrada_do_padrao(nomes: Vec<String>) -> Vec<String> {
    nomes
        .into_iter()
        .filter(|nome| !nome.starts_with(ENTRADA_QUE_REPETE_O_PADRAO))
        .collect()
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn a_entrada_que_repete_o_padrao_nao_vai_para_a_tela() {
        let nomes = vec!["default: Fone".to_owned(), "Fone".to_owned()];
        assert_eq!(sem_a_entrada_do_padrao(nomes), ["Fone"]);
    }
}
