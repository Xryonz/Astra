use super::Leitura;
use crate::aparelhos::montar;
use crate::canais::espelhar;
use crate::{Aparelhos, Principal};
use astra_nucleo::api::preferencias::{carregar_preferencias, definir_preferencias};
use astra_nucleo::api::sessao::ErroDeAcesso;
use astra_nucleo::api::voz::{listar_aparelhos_de_voz, AparelhosDeVoz, FalhaDosAparelhos};
use slint::{ComponentHandle, ModelRc, SharedString, VecModel};
use std::rc::Rc;

#[derive(Default)]
pub(super) struct AbaDeVoz {
    saidas: Rc<VecModel<SharedString>>,
    entradas: Rc<VecModel<SharedString>>,
    lidos: Option<AparelhosDeVoz>,
    pedido: u32,
}

#[derive(Clone, Copy)]
enum Sentido {
    Saida,
    Entrada,
}

impl Leitura {
    pub(super) fn ligar_a_aba_de_voz(self: &Rc<Self>, tela: &Principal) {
        let aparelhos = tela.global::<Aparelhos>();
        {
            let aba = self.aba_de_voz.borrow();
            aparelhos.set_saidas(ModelRc::from(aba.saidas.clone()));
            aparelhos.set_entradas(ModelRc::from(aba.entradas.clone()));
        }
        let leitura = self.clone();
        aparelhos.on_procurar(move || {
            leitura.com_a_tela(|leitura, tela| leitura.procurar_aparelhos(tela));
        });
        let leitura = self.clone();
        aparelhos.on_escolher_saida(move |indice| {
            leitura.com_a_tela(|leitura, tela| {
                leitura.escolher_aparelho(tela, Sentido::Saida, indice)
            });
        });
        let leitura = self.clone();
        aparelhos.on_escolher_entrada(move |indice| {
            leitura.com_a_tela(|leitura, tela| {
                leitura.escolher_aparelho(tela, Sentido::Entrada, indice)
            });
        });
    }

    fn procurar_aparelhos(self: &Rc<Self>, tela: &Principal) {
        let pedido = {
            let mut aba = self.aba_de_voz.borrow_mut();
            aba.pedido = aba.pedido.wrapping_add(1);
            aba.pedido
        };
        let aparelhos = tela.global::<Aparelhos>();
        aparelhos.set_situacao("procurando".into());
        aparelhos.set_aviso("".into());
        self.buscar(
            async { Ok::<_, ErroDeAcesso>(listar_aparelhos_de_voz().await) },
            move |leitura, tela, resposta| {
                if leitura.aba_de_voz.borrow().pedido != pedido {
                    return;
                }
                let situacao = match resposta {
                    Ok(Ok(lidos)) => {
                        leitura.aba_de_voz.borrow_mut().lidos = Some(lidos);
                        leitura.mostrar_aparelhos(tela);
                        "pronto"
                    }
                    Ok(Err(FalhaDosAparelhos::SemMotor)) => "sem-motor",
                    _ => "nao-listou",
                };
                tela.global::<Aparelhos>().set_situacao(situacao.into());
            },
        );
    }

    fn mostrar_aparelhos(&self, tela: &Principal) {
        let aba = self.aba_de_voz.borrow();
        let Some(lidos) = &aba.lidos else {
            return;
        };
        let preferencias = carregar_preferencias();
        let saidas = montar(&lidos.saidas, &preferencias.saida_de_voz);
        let entradas = montar(&lidos.entradas, &preferencias.entrada_de_voz);
        espelhar(&aba.saidas, textos(saidas.rotulos));
        espelhar(&aba.entradas, textos(entradas.rotulos));
        let aparelhos = tela.global::<Aparelhos>();
        aparelhos.set_saida(saidas.escolhida as i32);
        aparelhos.set_entrada(entradas.escolhida as i32);
    }

    fn escolher_aparelho(&self, tela: &Principal, sentido: Sentido, indice: i32) {
        let mut preferencias = carregar_preferencias();
        let valor = {
            let aba = self.aba_de_voz.borrow();
            let Some(lidos) = &aba.lidos else {
                return;
            };
            let opcoes = match sentido {
                Sentido::Saida => montar(&lidos.saidas, &preferencias.saida_de_voz),
                Sentido::Entrada => montar(&lidos.entradas, &preferencias.entrada_de_voz),
            };
            usize::try_from(indice)
                .ok()
                .and_then(|indice| opcoes.valores.get(indice).cloned())
        };
        let Some(valor) = valor else {
            return;
        };
        match sentido {
            Sentido::Saida => preferencias.saida_de_voz = valor,
            Sentido::Entrada => preferencias.entrada_de_voz = valor,
        }
        let aparelhos = tela.global::<Aparelhos>();
        match definir_preferencias(preferencias) {
            Ok(()) => {
                aparelhos.set_aviso("".into());
                self.mostrar_aparelhos(tela);
            }
            Err(_) => aparelhos.set_aviso("Não foi possível guardar a escolha.".into()),
        }
    }
}

fn textos(rotulos: Vec<String>) -> Vec<SharedString> {
    rotulos.into_iter().map(SharedString::from).collect()
}
