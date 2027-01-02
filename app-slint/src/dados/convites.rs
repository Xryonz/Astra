use super::{explicar, Leitura};
use crate::conversa::inicial;
use crate::{Acoes, Convites, Principal};
use astra_nucleo::api::constelacoes;
use astra_nucleo::api::convites::{self, ErroDeConvite, Previa};
use astra_nucleo::api::sessao::ErroDeAcesso;
use slint::ComponentHandle;
use std::future::Future;
use std::rc::Rc;
use std::time::Duration;
use tokio::task::AbortHandle;

const ESPERA_DA_PREVIA: Duration = Duration::from_millis(350);

#[derive(Default)]
pub(super) struct Estado {
    procura: u32,
    parar_procura: Option<AbortHandle>,
    previa: Option<Previa>,
    convidando: String,
}

impl Leitura {
    pub(super) fn ligar_os_convites(self: &Rc<Self>, tela: &Principal) {
        let painel = tela.global::<Convites>();
        let leitura = self.clone();
        painel.on_abrir_entrada(move || {
            leitura.com_a_tela(|leitura, tela| leitura.abrir_entrada(tela));
        });
        let leitura = self.clone();
        painel.on_mudou(move |texto| {
            leitura.com_a_tela(|leitura, tela| leitura.procurar_convite(tela, &texto));
        });
        let leitura = self.clone();
        painel.on_entrar(move || {
            leitura.com_a_tela(|leitura, tela| leitura.entrar_na_constelacao(tela));
        });
        let leitura = self.clone();
        painel.on_criar(move || {
            leitura.com_a_tela(|leitura, tela| leitura.criar_a_constelacao(tela));
        });
        let leitura = self.clone();
        painel.on_abrir_convite(move || {
            leitura.com_a_tela(|leitura, tela| leitura.abrir_convite(tela));
        });
        let leitura = self.clone();
        painel.on_copiar(move || {
            leitura.com_a_tela(|leitura, tela| leitura.copiar_convite(tela));
        });
        let leitura = self.clone();
        painel.on_gerar(move || {
            leitura.com_a_tela(|leitura, tela| leitura.gerar_convite(tela));
        });
    }

    fn pedir_convite<T: Send + 'static>(
        self: &Rc<Self>,
        pedido: impl Future<Output = Result<T, ErroDeConvite>> + Send + 'static,
        entregar: impl FnOnce(&Rc<Self>, &Principal, Result<T, ErroDeConvite>) + 'static,
    ) -> AbortHandle {
        self.buscar(
            async move { Ok(pedido.await) },
            move |leitura, tela, resposta| {
                entregar(
                    leitura,
                    tela,
                    resposta.unwrap_or_else(|erro| Err(erro.into())),
                );
            },
        )
    }

    fn largar_procura(&self) {
        let mut estado = self.convites.borrow_mut();
        estado.procura = estado.procura.wrapping_add(1);
        estado.previa = None;
        if let Some(parar) = estado.parar_procura.take() {
            parar.abort();
        }
    }

    fn abrir_entrada(&self, tela: &Principal) {
        self.largar_procura();
        let painel = tela.global::<Convites>();
        painel.set_criando(false);
        painel.set_texto(Default::default());
        painel.set_nome(Default::default());
        painel.set_erro(Default::default());
        painel.set_esperando(false);
        painel.set_procurando(false);
        painel.set_tem_previa(false);
        painel.set_participa(false);
        tela.global::<Acoes>()
            .set_camada("entrada-de-constelacao".into());
    }

    fn procurar_convite(self: &Rc<Self>, tela: &Principal, texto: &str) {
        self.largar_procura();
        let painel = tela.global::<Convites>();
        painel.set_erro(Default::default());
        painel.set_tem_previa(false);
        painel.set_participa(false);
        let codigo = convites::codigo_do_convite(texto);
        painel.set_procurando(codigo.is_some());
        let Some(codigo) = codigo else {
            return;
        };
        let pedido = self.convites.borrow().procura;
        let parar = self.pedir_convite(
            async move {
                tokio::time::sleep(ESPERA_DA_PREVIA).await;
                convites::ver_convite(codigo).await
            },
            move |leitura, tela, resposta| {
                if leitura.convites.borrow().procura != pedido {
                    return;
                }
                let painel = tela.global::<Convites>();
                painel.set_procurando(false);
                match resposta {
                    Ok(previa) => leitura.mostrar_previa(tela, previa),
                    Err(erro) => painel.set_erro(explicar_convite(&erro).into()),
                }
            },
        );
        self.convites.borrow_mut().parar_procura = Some(parar);
    }

    fn mostrar_previa(&self, tela: &Principal, previa: Previa) {
        let participa = self
            .constelacoes
            .borrow()
            .iter()
            .any(|constelacao| constelacao.id == previa.id);
        let painel = tela.global::<Convites>();
        painel.set_previa_nome(previa.nome.as_str().into());
        painel.set_previa_inicial(inicial(&previa.nome).into());
        painel.set_previa_foto(previa.icone.as_deref().unwrap_or_default().into());
        painel.set_previa_detalhe(detalhe(&previa, participa).into());
        painel.set_previa_fechada(previa.privada && !participa);
        painel.set_participa(participa);
        painel.set_tem_previa(true);
        self.convites.borrow_mut().previa = Some(previa);
    }

    fn entrar_na_constelacao(self: &Rc<Self>, tela: &Principal) {
        let painel = tela.global::<Convites>();
        let Some(previa) = self.convites.borrow().previa.clone() else {
            return;
        };
        if painel.get_esperando() {
            return;
        }
        if painel.get_participa() {
            tela.global::<Acoes>().invoke_fechar();
            self.abrir_constelacao(tela, &previa.id);
            return;
        }
        painel.set_esperando(true);
        painel.set_erro(Default::default());
        self.pedir_convite(
            convites::entrar_por_convite(previa.codigo),
            move |leitura, tela, resposta| {
                let resposta = match resposta {
                    Err(ErroDeConvite::JaParticipa) => Ok(previa.id),
                    outra => outra,
                };
                leitura.chegar_na_constelacao(tela, resposta);
            },
        );
    }

    fn criar_a_constelacao(self: &Rc<Self>, tela: &Principal) {
        let painel = tela.global::<Convites>();
        if painel.get_esperando() {
            return;
        }
        painel.set_esperando(true);
        painel.set_erro(Default::default());
        self.pedir_convite(
            convites::criar_constelacao(painel.get_nome().into()),
            |leitura, tela, resposta| leitura.chegar_na_constelacao(tela, resposta),
        );
    }

    fn chegar_na_constelacao(
        self: &Rc<Self>,
        tela: &Principal,
        resposta: Result<String, ErroDeConvite>,
    ) {
        let painel = tela.global::<Convites>();
        painel.set_esperando(false);
        match resposta {
            Ok(id) => {
                tela.global::<Acoes>().invoke_fechar();
                self.trazer_constelacoes(Some(id));
            }
            Err(erro) => painel.set_erro(explicar_convite(&erro).into()),
        }
    }

    fn abrir_constelacao(self: &Rc<Self>, tela: &Principal, id: &str) {
        let posicao = self
            .constelacoes
            .borrow()
            .iter()
            .position(|constelacao| constelacao.id == id);
        if let Some(indice) = posicao {
            self.mostrar_constelacao(tela, indice);
        }
    }

    fn abrir_convite(self: &Rc<Self>, tela: &Principal) {
        let indice: usize = tela.get_constelacao().try_into().unwrap_or_default();
        let Some(constelacao) = self.constelacoes.borrow().get(indice).cloned() else {
            return;
        };
        let painel = tela.global::<Convites>();
        painel.set_constelacao(constelacao.nome.as_str().into());
        painel.set_erro(Default::default());
        painel.set_esperando(false);
        painel.set_copiado(false);
        painel.set_confirmando(false);
        painel.set_pode_gerar(false);
        let link = constelacao.convite.as_deref().map(abreviado);
        if link.is_none() {
            painel.set_erro("Esta constelação não tem link de convite.".into());
        }
        painel.set_link(link.unwrap_or_default().into());
        self.convites.borrow_mut().convidando = constelacao.id.clone();
        tela.global::<Acoes>().set_camada("convite".into());
        let id = constelacao.id.clone();
        self.buscar(
            constelacoes::pode_gerir(constelacao.id),
            move |leitura, tela, resposta| {
                if leitura.convites.borrow().convidando == id {
                    tela.global::<Convites>()
                        .set_pode_gerar(resposta == Ok(true));
                }
            },
        );
    }

    fn copiar_convite(&self, tela: &Principal) {
        let convidando = self.convites.borrow().convidando.clone();
        let codigo = self
            .constelacoes
            .borrow()
            .iter()
            .find(|constelacao| constelacao.id == convidando)
            .and_then(|constelacao| constelacao.convite.clone());
        let Some(codigo) = codigo else {
            return;
        };
        tela.invoke_copiar(convites::link_do_convite(&codigo).into());
        tela.global::<Convites>().set_copiado(true);
    }

    fn gerar_convite(self: &Rc<Self>, tela: &Principal) {
        let painel = tela.global::<Convites>();
        if painel.get_esperando() || !painel.get_pode_gerar() {
            return;
        }
        if !painel.get_confirmando() {
            painel.set_confirmando(true);
            return;
        }
        painel.set_esperando(true);
        painel.set_erro(Default::default());
        let id = self.convites.borrow().convidando.clone();
        self.pedir_convite(
            convites::gerar_novo_convite(id.clone()),
            move |leitura, tela, resposta| {
                let painel = tela.global::<Convites>();
                painel.set_esperando(false);
                painel.set_confirmando(false);
                match resposta {
                    Ok(codigo) => {
                        painel.set_link(abreviado(&codigo).into());
                        painel.set_copiado(false);
                        if let Some(constelacao) = leitura
                            .constelacoes
                            .borrow_mut()
                            .iter_mut()
                            .find(|constelacao| constelacao.id == id)
                        {
                            constelacao.convite = Some(codigo);
                        }
                    }
                    Err(erro) => painel.set_erro(explicar_convite(&erro).into()),
                }
            },
        );
    }
}

fn detalhe(previa: &Previa, participa: bool) -> String {
    if participa {
        "Você já participa.".into()
    } else if previa.privada {
        "Grupo privado: peça a quem administra para adicionar você.".into()
    } else if previa.membros == 1 {
        "1 pessoa".into()
    } else {
        format!("{} pessoas", previa.membros)
    }
}

fn abreviado(codigo: &str) -> String {
    let letras: Vec<char> = codigo.chars().collect();
    if letras.len() <= 8 {
        return format!("…/i/{codigo}");
    }
    let inicio: String = letras[..4].iter().collect();
    let fim: String = letras[letras.len() - 2..].iter().collect();
    format!("…/i/{inicio}…{fim}")
}

fn explicar_convite(erro: &ErroDeConvite) -> String {
    match erro {
        ErroDeConvite::Inexistente => "Convite inválido ou expirado.".into(),
        ErroDeConvite::JaParticipa => "Você já está nesta constelação.".into(),
        ErroDeConvite::Recusado(motivo) if !motivo.is_empty() => motivo.clone(),
        ErroDeConvite::Recusado(_) => "O servidor recusou o pedido.".into(),
        ErroDeConvite::Acesso(ErroDeAcesso::DadosInvalidos) => {
            "O nome precisa ter de 1 a 100 caracteres.".into()
        }
        ErroDeConvite::Acesso(erro) => explicar(erro).into(),
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn o_link_longo_aparece_abreviado_para_nao_ser_lido_de_uma_tela_compartilhada() {
        assert_eq!(abreviado("k3f9abcdefgha2"), "…/i/k3f9…a2");
        assert_eq!(abreviado("curto123"), "…/i/curto123");
    }
}
