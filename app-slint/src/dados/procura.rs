use super::{explicar, rotulo_do_dia, Leitura};
use crate::busca::{self, CanalAchado, Filtro, Item};
use crate::{Acoes, Busca, Dados, LinhaDaBusca, Principal, Voz};
use astra_nucleo::api::busca::{
    buscar, procurar_no_historico, Achados, Alcance, Procura as NoHistorico, ResultadoDeBusca,
};
use astra_nucleo::api::sessao::{self, ErroDeAcesso};
use chrono::{DateTime, Local, NaiveDate};
use slint::{ComponentHandle, ModelRc, Timer, TimerMode, VecModel};
use std::rc::Rc;
use std::time::Duration;
use tokio::task::AbortHandle;

const ESPERA_DA_DIGITACAO: Duration = Duration::from_millis(300);

#[derive(Default)]
pub struct Procura {
    linhas: Rc<VecModel<LinhaDaBusca>>,
    itens: Vec<Item>,
    remotos: Achados,
    buscando: bool,
    pedido: u32,
    espera: Timer,
    salto: Option<AbortHandle>,
}

impl Procura {
    fn abandonar(&mut self) -> u32 {
        self.espera.stop();
        if let Some(salto) = self.salto.take() {
            salto.abort();
        }
        self.buscando = false;
        self.pedido = self.pedido.wrapping_add(1);
        self.pedido
    }
}

fn quando(criada_em: &str, hoje: NaiveDate) -> String {
    DateTime::parse_from_rfc3339(criada_em)
        .map(|momento| {
            let local = momento.with_timezone(&Local);
            let dia = rotulo_do_dia(local.date_naive(), hoje);
            format!("{dia}, {}", local.format("%H:%M"))
        })
        .unwrap_or_default()
}

impl Leitura {
    pub(super) fn ligar_a_busca(self: &Rc<Self>, tela: &Principal) {
        let busca = tela.global::<Busca>();
        busca.set_linhas(ModelRc::from(self.procura.borrow().linhas.clone()));

        let da_abertura = self.clone();
        busca.on_abrir(move || {
            da_abertura.com_a_tela(|leitura, tela| {
                leitura.largar_busca(tela);
                leitura.remontar_busca(tela);
                tela.global::<Acoes>().set_camada("busca".into());
            });
        });
        let da_digitacao = self.clone();
        busca.on_editar(move |texto| {
            da_digitacao.com_a_tela(|leitura, tela| leitura.digitar_busca(tela, &texto));
        });
        let da_escolha = self.clone();
        busca.on_escolher(move |indice| {
            da_escolha.com_a_tela(|leitura, tela| leitura.escolher_achado(tela, indice));
        });
        let da_desistencia = self.clone();
        busca.on_desistir(move || {
            da_desistencia.com_a_tela(|leitura, tela| {
                leitura.procura.borrow_mut().abandonar();
                tela.global::<Busca>().set_situacao(Default::default());
            });
        });
        let da_saida = self.clone();
        busca.on_fechar(move || {
            da_saida.com_a_tela(|leitura, tela| leitura.largar_busca(tela));
        });
    }

    pub(super) fn largar_busca(&self, tela: &Principal) {
        {
            let mut procura = self.procura.borrow_mut();
            procura.abandonar();
            procura.remotos = Achados::default();
            procura.itens.clear();
            procura.linhas.set_vec(Vec::new());
        }
        let busca = tela.global::<Busca>();
        busca.set_texto(Default::default());
        busca.set_situacao(Default::default());
        busca.set_motivo(Default::default());
        busca.set_autor(Default::default());
        busca.set_onde(Default::default());
        busca.set_conteudo(Default::default());
        busca.set_aviso(Default::default());
        busca.set_altura(0.0);
        busca.set_escolhida(0);
    }

    fn canais_da_busca(&self, filtro: Filtro, termo: &str) -> Vec<CanalAchado> {
        let pede_canais = filtro == Filtro::Canais || (filtro == Filtro::Tudo && !termo.is_empty());
        if !pede_canais {
            return Vec::new();
        }
        self.constelacoes
            .borrow()
            .iter()
            .flat_map(|constelacao| {
                constelacao
                    .grupos
                    .iter()
                    .flat_map(|grupo| &grupo.canais)
                    .filter(|canal| busca::casa(&canal.nome, termo))
                    .map(|canal| CanalAchado {
                        constelacao: constelacao.id.clone(),
                        nome_da_constelacao: constelacao.nome.clone(),
                        id: canal.id.clone(),
                        nome: canal.nome.clone(),
                        voz: canal.voz,
                    })
            })
            .collect()
    }

    fn remontar_busca(&self, tela: &Principal) {
        let tela_da_busca = tela.global::<Busca>();
        let texto = tela_da_busca.get_texto();
        let (filtro, termo) = busca::separar(&texto);
        let canais = self.canais_da_busca(filtro, termo);
        let hoje = Local::now().date_naive();
        let mut procura = self.procura.borrow_mut();
        let (linhas, itens) = busca::montar(canais, &procura.remotos, termo, |criada_em| {
            quando(criada_em, hoje)
        });
        let altura = linhas.last().map_or(0.0, |linha| linha.topo + linha.altura);
        let aviso = busca::aviso(filtro, termo, procura.buscando, linhas.is_empty());
        procura.itens = itens;
        procura.linhas.set_vec(linhas);
        tela_da_busca.set_altura(altura);
        tela_da_busca.set_aviso(aviso.into());
    }

    fn digitar_busca(self: &Rc<Self>, tela: &Principal, texto: &str) {
        let (filtro, termo) = busca::separar(texto);
        let alcance = busca::alcance_no_servidor(filtro, termo);
        let pedido = {
            let mut procura = self.procura.borrow_mut();
            let pedido = procura.abandonar();
            procura.remotos = Achados::default();
            procura.buscando = alcance.is_some();
            pedido
        };
        tela.global::<Busca>().set_escolhida(0);
        self.remontar_busca(tela);
        let Some(alcance) = alcance else {
            return;
        };
        let leitura = self.clone();
        let termo = termo.to_string();
        self.procura
            .borrow()
            .espera
            .start(TimerMode::SingleShot, ESPERA_DA_DIGITACAO, move || {
                leitura
                    .com_a_tela(|leitura, _| leitura.pedir_busca(pedido, termo.clone(), alcance));
            });
    }

    fn pedir_busca(self: &Rc<Self>, pedido: u32, termo: String, alcance: Alcance) {
        self.buscar(buscar(termo, alcance), move |leitura, tela, resposta| {
            if leitura.procura.borrow().pedido != pedido {
                return;
            }
            let falha = {
                let mut procura = leitura.procura.borrow_mut();
                procura.buscando = false;
                match resposta {
                    Ok(mut achados) => {
                        let eu = sessao::usuario_atual().map(|usuario| usuario.id);
                        achados
                            .pessoas
                            .retain(|pessoa| Some(&pessoa.id) != eu.as_ref());
                        procura.remotos = achados;
                        None
                    }
                    Err(erro) => Some(explicar(&erro)),
                }
            };
            leitura.remontar_busca(tela);
            if let Some(falha) = falha {
                tela.global::<Busca>().set_aviso(falha.into());
            }
        });
    }

    fn indice_da_constelacao(&self, id: &str) -> Option<usize> {
        self.constelacoes
            .borrow()
            .iter()
            .position(|constelacao| constelacao.id == id)
    }

    fn esta_na_constelacao(&self, tela: &Principal, indice: usize) -> bool {
        !tela.global::<Dados>().get_nas_diretas()
            && usize::try_from(tela.get_constelacao()) == Ok(indice)
    }

    fn fechar_a_busca(&self, tela: &Principal) {
        tela.global::<Acoes>().invoke_fechar();
        self.largar_busca(tela);
    }

    fn ir_ao_canal(self: &Rc<Self>, tela: &Principal, indice: usize, canal: &str) {
        if self.esta_na_constelacao(tela, indice) {
            tela.global::<Voz>().set_palco(Default::default());
        } else {
            self.preparar_constelacao(tela, indice);
        }
        crate::abrir_canal(tela, canal, &mut self.lista.borrow_mut());
    }

    fn escolher_achado(self: &Rc<Self>, tela: &Principal, indice: i32) {
        let item = usize::try_from(indice)
            .ok()
            .and_then(|indice| self.procura.borrow().itens.get(indice).cloned());
        match item {
            Some(Item::Canal(canal)) => {
                let Some(indice) = self.indice_da_constelacao(&canal.constelacao) else {
                    return;
                };
                self.fechar_a_busca(tela);
                if canal.voz {
                    if !self.esta_na_constelacao(tela, indice) {
                        self.mostrar_constelacao(tela, indice);
                    }
                    crate::abrir_palco(tela, &canal.id, &self.lista);
                } else {
                    self.ir_ao_canal(tela, indice, &canal.id);
                    self.carregar_canal(tela, &canal.id);
                }
            }
            Some(Item::Pessoa(pessoa)) => {
                self.fechar_a_busca(tela);
                self.conversar(tela, pessoa.id);
            }
            Some(Item::Mensagem(achado)) => self.pular_para(tela, achado),
            None => {}
        }
    }

    fn pular_para(self: &Rc<Self>, tela: &Principal, achado: ResultadoDeBusca) {
        let na_tela = *self.canal_na_tela.borrow() == achado.canal
            && tela.global::<Voz>().get_palco().is_empty()
            && !tela.global::<Dados>().get_nas_diretas();
        if na_tela && self.conversa.borrow().posicao(&achado.mensagem).is_some() {
            self.fechar_a_busca(tela);
            tela.global::<Acoes>()
                .invoke_agir("ir".into(), achado.mensagem.into());
            return;
        }
        let pedido = self.procura.borrow_mut().abandonar();
        let busca = tela.global::<Busca>();
        let momento = quando(&achado.criada_em, Local::now().date_naive());
        busca.set_autor(achado.autor.as_str().into());
        busca.set_onde(
            format!(
                "#{} · {} · {momento}",
                achado.nome_do_canal, achado.nome_da_constelacao
            )
            .into(),
        );
        busca.set_conteudo(achado.conteudo.as_str().into());
        busca.set_situacao("procurando".into());
        let procurar = procurar_no_historico(
            achado.canal.clone(),
            achado.mensagem.clone(),
            achado.criada_em.clone(),
        );
        let salto = self.buscar(procurar, move |leitura, tela, resposta| {
            if leitura.procura.borrow().pedido == pedido {
                leitura.concluir_salto(tela, &achado, resposta);
            }
        });
        self.procura.borrow_mut().salto = Some(salto);
    }

    fn concluir_salto(
        self: &Rc<Self>,
        tela: &Principal,
        achado: &ResultadoDeBusca,
        resposta: Result<NoHistorico, ErroDeAcesso>,
    ) {
        let motivo = match resposta {
            Ok(NoHistorico::Achada(pagina)) => {
                let Some(indice) = self.indice_da_constelacao(&achado.constelacao) else {
                    return self.fechar_a_busca(tela);
                };
                self.fechar_a_busca(tela);
                self.ir_ao_canal(tela, indice, &achado.canal);
                self.mostrar_historico(tela, &achado.canal, pagina);
                let posicao = self.conversa.borrow().posicao(&achado.mensagem);
                if let Some(posicao) = posicao.and_then(|posicao| i32::try_from(posicao).ok()) {
                    tela.global::<Acoes>()
                        .set_realcada(achado.mensagem.as_str().into());
                    tela.invoke_pousar_em(posicao);
                }
                self.recarregar_canal(tela, &achado.canal, true);
                return;
            }
            Ok(NoHistorico::Sumiu) => "Essa mensagem não está mais no canal.",
            Ok(NoHistorico::Longe) => {
                "Mais antiga que o alcance da busca. Não dá para abrir na conversa."
            }
            Err(erro) => explicar(&erro),
        };
        let busca = tela.global::<Busca>();
        busca.set_motivo(motivo.into());
        busca.set_situacao("fora".into());
    }
}
