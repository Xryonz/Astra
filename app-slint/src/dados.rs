mod aba_de_voz;
mod alteracoes;
mod antigas;
mod ao_vivo;
mod configuracoes;
mod convites;
mod digitando;
mod diretas;
mod emojis;
mod envio;
mod figurinhas;
mod foto;
mod gifs;
mod grade;
mod leituras;
mod notificacao;
mod perfil;
mod procura;
mod salas;

use crate::anexos::{self, Anexos, Pendentes};
use crate::canais::{Categoria, Lista};
use crate::conversa::{inicial, Conversa, Mensagem};
use crate::estrelas::Estrelas;
use crate::fonte;
use crate::{Acoes, Canal, Constelacao, Dados, Gifs, Perfil, Principal, Voz};
use astra_nucleo::api::ao_vivo::{parar_ao_vivo, MensagemAoVivo};
use astra_nucleo::api::edicao_do_perfil::PerfilEditavel;
use astra_nucleo::api::mensagens::PaginaDeMensagens;
use astra_nucleo::api::sessao::{self, ErroDeAcesso};
use astra_nucleo::api::{constelacoes, membros, mensagens};
use chrono::{DateTime, Datelike, Local, NaiveDate, TimeZone, Timelike};
use slint::{ComponentHandle, ModelRc, Timer, VecModel, Weak};
use std::cell::{Cell, RefCell};
use std::collections::HashMap;
use std::future::Future;
use std::rc::Rc;
use std::time::Duration;
use tokio::runtime::Handle;
use tokio::task::AbortHandle;

const MESES: [&str; 12] = [
    "janeiro",
    "fevereiro",
    "março",
    "abril",
    "maio",
    "junho",
    "julho",
    "agosto",
    "setembro",
    "outubro",
    "novembro",
    "dezembro",
];

struct Leitura {
    tela: Weak<Principal>,
    motor: Handle,
    conversa: Rc<RefCell<Conversa>>,
    lista: Rc<RefCell<Lista>>,
    constelacoes: RefCell<Vec<constelacoes::Constelacao>>,
    canal_na_tela: RefCell<String>,
    sessao: Cell<u32>,
    pedido_da_constelacao: Cell<u32>,
    pedido_do_canal: Cell<u32>,
    pedido_das_fixadas: Cell<u32>,
    pedido_do_perfil: Cell<u32>,
    pedido_das_configuracoes: Cell<u32>,
    perfil_editavel: RefCell<Option<PerfilEditavel>>,
    foto_escolhida: RefCell<Option<foto::Escolhida>>,
    foto_pendente: RefCell<Option<foto::Pendente>>,
    caixas: RefCell<envio::Caixas>,
    estrelas: Rc<RefCell<Estrelas>>,
    na_fila: RefCell<Vec<MensagemAoVivo>>,
    buscando_canal: Cell<bool>,
    dia_da_carga: Cell<Option<NaiveDate>>,
    salas: RefCell<salas::Salas>,
    diretas: RefCell<diretas::Diretas>,
    nao_lidas: RefCell<HashMap<String, u32>>,
    antigas: RefCell<antigas::Antigas>,
    gifs: RefCell<gifs::Busca>,
    figurinhas: RefCell<figurinhas::Album>,
    proprios: RefCell<emojis::Proprios>,
    procura: RefCell<procura::Procura>,
    aba_de_voz: RefCell<aba_de_voz::AbaDeVoz>,
    convites: RefCell<convites::Estado>,
    digitando: RefCell<digitando::Digitando>,
    pendentes: Pendentes,
}

pub fn ligar(
    tela: &Principal,
    motor: Handle,
    conversa: Rc<RefCell<Conversa>>,
    lista: Rc<RefCell<Lista>>,
    pendentes: Pendentes,
    estrelas: Rc<RefCell<Estrelas>>,
) {
    conversa.borrow_mut().ao_servidor = true;
    let leitura = Rc::new(Leitura {
        tela: tela.as_weak(),
        motor,
        conversa,
        lista,
        constelacoes: RefCell::default(),
        canal_na_tela: RefCell::default(),
        sessao: Cell::default(),
        pedido_da_constelacao: Cell::default(),
        pedido_do_canal: Cell::default(),
        pedido_das_fixadas: Cell::default(),
        pedido_do_perfil: Cell::default(),
        pedido_das_configuracoes: Cell::default(),
        perfil_editavel: RefCell::default(),
        foto_escolhida: RefCell::default(),
        foto_pendente: RefCell::default(),
        caixas: RefCell::default(),
        estrelas,
        na_fila: RefCell::default(),
        buscando_canal: Cell::default(),
        dia_da_carga: Cell::default(),
        salas: RefCell::default(),
        diretas: RefCell::default(),
        nao_lidas: RefCell::default(),
        antigas: RefCell::default(),
        gifs: RefCell::default(),
        figurinhas: RefCell::default(),
        proprios: RefCell::default(),
        procura: RefCell::default(),
        aba_de_voz: RefCell::default(),
        convites: RefCell::default(),
        digitando: RefCell::default(),
        pendentes,
    });
    leitura.ligar_as_salas(tela);
    leitura.ligar_as_diretas(tela);
    leitura.ligar_os_gifs(tela);
    leitura.ligar_as_figurinhas(tela);
    leitura.ligar_os_proprios(tela);
    leitura.ligar_o_perfil(tela);
    leitura.ligar_as_configuracoes(tela);
    leitura.ligar_os_convites(tela);
    leitura.ligar_a_digitacao(tela);
    leitura.ligar_a_foto(tela);
    leitura.ligar_a_busca(tela);
    leitura.ligar_a_aba_de_voz(tela);
    let dados = tela.global::<Dados>();
    dados.set_ao_servidor(true);
    dados.set_constelacoes("carregando".into());

    let da_entrada = leitura.clone();
    dados.on_abriu(move || {
        da_entrada.com_a_tela(|leitura, tela| {
            leitura.encerrar(tela);
            leitura.escutar();
            leitura.carregar_constelacoes(tela);
            leitura.carregar_diretas();
            leitura.carregar_nao_lidas();
            leitura.verificar_gifs();
        });
    });

    let da_saida = leitura.clone();
    dados.on_fechou(move || da_saida.com_a_tela(|leitura, tela| leitura.encerrar(tela)));

    let da_tentativa = leitura.clone();
    dados.on_tentar(move || {
        da_tentativa.com_a_tela(|leitura, tela| {
            let dados = tela.global::<Dados>();
            if dados.get_nas_diretas() && tela.get_canal().is_empty() {
                dados.set_conversa("carregando-diretas".into());
                leitura.carregar_diretas();
            } else if dados.get_constelacoes() == "erro" {
                leitura.carregar_constelacoes(tela);
            } else {
                leitura.carregar_canal(tela, &tela.get_canal());
            }
        });
    });

    let da_constelacao = leitura.clone();
    dados.on_carregar_constelacao(move |indice| {
        da_constelacao.com_a_tela(|leitura, tela| {
            leitura.mostrar_constelacao(tela, indice.try_into().unwrap_or_default());
        });
    });

    let do_canal = leitura.clone();
    dados.on_carregar_canal(move |id| {
        do_canal.com_a_tela(|leitura, tela| leitura.carregar_canal(tela, &id));
    });

    let da_volta = leitura.clone();
    dados.on_janela_voltou(move || {
        da_volta.com_a_tela(|leitura, tela| {
            let aberto = leitura.canal_na_tela.borrow().clone();
            leitura.ler(tela, &aberto);
        });
    });

    let da_lista = leitura.conversa.clone();
    dados.on_viu_tudo(move || da_lista.borrow_mut().ver_tudo());

    let da_edicao = leitura.clone();
    dados.on_gravar_edicao(move |id, texto| {
        da_edicao.com_a_tela(|leitura, tela| leitura.gravar_edicao(tela, &id, &texto));
    });

    let da_exclusao = leitura.clone();
    dados.on_excluir(move |id| {
        da_exclusao.com_a_tela(|leitura, tela| leitura.excluir(tela, &id));
    });

    let da_fixacao = leitura.clone();
    dados.on_alternar_fixacao(move |id| {
        da_fixacao.com_a_tela(|leitura, tela| leitura.alternar_fixacao(tela, &id));
    });

    let das_fixadas = leitura.clone();
    dados.on_abriu_fixadas(move || {
        das_fixadas.com_a_tela(|leitura, tela| leitura.abrir_fixadas(tela));
    });

    tela.on_enviar(move |texto| {
        leitura.com_a_tela(|leitura, tela| leitura.enviar(tela, &texto));
    });
}

impl Leitura {
    fn ligar_as_diretas(self: &Rc<Self>, tela: &Principal) {
        tela.set_diretas(self.diretas.borrow().modelo());
        let dados = tela.global::<Dados>();
        let do_topo = self.clone();
        dados.on_pedir_antigas(move || {
            do_topo.com_a_tela(|leitura, _| leitura.pedir_antigas());
        });
        let da_entrada = self.clone();
        dados.on_abrir_diretas(move || {
            da_entrada.com_a_tela(|leitura, tela| leitura.abrir_diretas(tela));
        });
        let da_escolha = self.clone();
        dados.on_escolher_direta(move |id| {
            da_escolha.com_a_tela(|leitura, tela| leitura.abrir_direta(tela, &id));
        });
        let do_membro = self.clone();
        dados.on_conversar(move |pessoa| {
            do_membro.com_a_tela(|leitura, tela| leitura.conversar(tela, pessoa.into()));
        });
    }

    fn com_a_tela(self: &Rc<Self>, fazer: impl FnOnce(&Rc<Self>, &Principal)) {
        if let Some(tela) = self.tela.upgrade() {
            fazer(self, &tela);
        }
    }

    fn buscar<T: Send + 'static>(
        self: &Rc<Self>,
        pedido: impl Future<Output = Result<T, ErroDeAcesso>> + Send + 'static,
        entregar: impl FnOnce(&Rc<Self>, &Principal, Result<T, ErroDeAcesso>) + 'static,
    ) -> AbortHandle {
        let tarefa = self.motor.spawn(pedido);
        let parar = tarefa.abort_handle();
        let sessao = self.sessao.get();
        let leitura = self.clone();
        let _ = slint::spawn_local(async move {
            let resposta = tarefa.await.unwrap_or(Err(ErroDeAcesso::Servidor));
            if leitura.sessao.get() == sessao {
                leitura.com_a_tela(|leitura, tela| entregar(leitura, tela, resposta));
            }
        });
        parar
    }

    fn encerrar(&self, tela: &Principal) {
        self.sessao.set(self.sessao.get().wrapping_add(1));
        parar_ao_vivo();
        self.constelacoes.borrow_mut().clear();
        self.canal_na_tela.borrow_mut().clear();
        *self.caixas.borrow_mut() = Default::default();
        self.pendentes.borrow_mut().clear();
        anexos::mostrar(tela, &[], None);
        fonte::esquecer();
        self.na_fila.borrow_mut().clear();
        self.conversa.borrow_mut().substituir(Vec::new());
        self.conversa.borrow_mut().direta = false;
        self.diretas.borrow_mut().esquecer();
        self.parar_de_escrever();
        self.digitando.borrow_mut().esquecer_todos();
        tela.set_digitando(Default::default());
        self.nao_lidas.borrow_mut().clear();
        self.antigas.borrow_mut().recomecar(None);
        self.largar_gifs(tela);
        self.largar_figurinhas(tela);
        self.largar_proprios(tela);
        self.largar_busca(tela);
        tela.global::<Gifs>().set_disponivel(false);
        tela.global::<Dados>().set_nas_diretas(false);
        tela.global::<Dados>().set_diretas_novas(false);
        tela.global::<Dados>().set_recusado(Default::default());
        tela.global::<Acoes>().set_camada(Default::default());
        tela.global::<Perfil>().invoke_largar();
        self.perfil_editavel.borrow_mut().take();
        tela.set_constelacoes(ModelRc::default());
        tela.set_constelacao(0);
        self.trocar_canais(tela, Vec::new());
        self.esquecer_as_estrelas(tela);
        let acoes = tela.global::<Acoes>();
        acoes.set_respondendo(Default::default());
        acoes.set_editando(Default::default());
        self.definir_moderacao(tela, false);
        let dados = tela.global::<Dados>();
        dados.set_salvando(Default::default());
        dados.set_erro_da_edicao(Default::default());
        dados.set_excluindo(Default::default());
        dados.set_erro_da_exclusao(Default::default());
        dados.set_aviso_da_acao(Default::default());
        dados.set_acao_falhou(false);
        dados.set_fixadas_estado(Default::default());
        dados.set_texto_da_caixa(Default::default());
        dados.set_erro_do_envio(Default::default());
        dados.set_enviando(false);
        dados.set_novas(0);
        dados.set_constelacoes("carregando".into());
        dados.set_conversa("pronto".into());
        tela.global::<Voz>().set_palco(Default::default());
        self.esquecer_as_salas(tela);
    }

    fn trocar_canais(&self, tela: &Principal, categorias: Vec<Categoria>) {
        *self.lista.borrow_mut() = Lista::nova(categorias);
        self.lista.borrow().atualizar("");
        tela.set_grupos(self.lista.borrow().modelo());
        tela.set_titulo(Default::default());
        tela.set_canal(Default::default());
    }

    fn carregar_constelacoes(self: &Rc<Self>, tela: &Principal) {
        tela.global::<Dados>().set_constelacoes("carregando".into());
        self.trazer_constelacoes(None);
    }

    fn trazer_constelacoes(self: &Rc<Self>, abrir: Option<String>) {
        self.buscar(
            constelacoes::listar_constelacoes(),
            move |leitura, tela, resposta| {
                let dados = tela.global::<Dados>();
                match resposta {
                    Ok(lista) if lista.is_empty() => dados.set_constelacoes("vazio".into()),
                    Ok(lista) => {
                        tela.set_constelacoes(ModelRc::new(VecModel::from(
                            lista.iter().map(no_trilho).collect::<Vec<_>>(),
                        )));
                        let pedida = abrir
                            .and_then(|id| {
                                lista.iter().position(|constelacao| constelacao.id == id)
                            })
                            .unwrap_or_default();
                        *leitura.constelacoes.borrow_mut() = lista;
                        dados.set_constelacoes("pronto".into());
                        leitura.mostrar_constelacao(tela, pedida);
                    }
                    Err(erro) => {
                        dados.set_erro(explicar(&erro).into());
                        dados.set_constelacoes("erro".into());
                    }
                }
            },
        );
    }

    fn preparar_constelacao(
        self: &Rc<Self>,
        tela: &Principal,
        indice: usize,
    ) -> Option<constelacoes::Constelacao> {
        let constelacao = self.constelacoes.borrow().get(indice).cloned()?;
        let pedido = self.pedido_da_constelacao.get().wrapping_add(1);
        self.pedido_da_constelacao.set(pedido);
        tela.set_constelacao(indice as i32);
        let dados = tela.global::<Dados>();
        dados.set_nas_diretas(false);
        dados.set_recusado(Default::default());
        tela.global::<Voz>().set_palco(Default::default());
        self.trocar_canais(tela, categorias(&constelacao));
        self.pintar_nao_lidas(tela);
        self.carregar_presenca_de_voz(tela);
        self.pintar_salas(tela);
        self.esquecer_as_estrelas(tela);
        self.carregar_membros(tela);
        self.definir_moderacao(tela, false);
        self.carregar_poderes(tela);
        self.carregar_proprios(tela, constelacao.id.clone());
        Some(constelacao)
    }

    fn mostrar_constelacao(self: &Rc<Self>, tela: &Principal, indice: usize) {
        let Some(constelacao) = self.preparar_constelacao(tela, indice) else {
            return;
        };
        let primeiro = constelacao
            .grupos
            .iter()
            .flat_map(|grupo| &grupo.canais)
            .find(|canal| !canal.voz);
        match primeiro {
            Some(canal) => {
                crate::abrir_canal(tela, &canal.id, &mut self.lista.borrow_mut());
                self.carregar_canal(tela, &canal.id);
            }
            None => self.largar_conversa(tela, "sem-canal"),
        }
    }

    fn largar_conversa(&self, tela: &Principal, situacao: &str) {
        self.pedido_do_canal
            .set(self.pedido_do_canal.get().wrapping_add(1));
        self.buscando_canal.set(false);
        self.mudar_de_canal(tela, "");
        self.conversa.borrow_mut().substituir(Vec::new());
        tela.set_titulo(Default::default());
        tela.set_canal(Default::default());
        tela.global::<Dados>().set_conversa(situacao.into());
    }

    fn esquecer_as_estrelas(&self, tela: &Principal) {
        self.estrelas.borrow_mut().esquecer();
        self.estrelas.borrow().mostrar_contagem(tela);
    }

    fn definir_moderacao(&self, tela: &Principal, modera: bool) {
        self.conversa.borrow_mut().modera = modera;
        tela.global::<Dados>().set_modero(modera);
    }

    fn carregar_poderes(self: &Rc<Self>, tela: &Principal) {
        let indice: usize = tela.get_constelacao().try_into().unwrap_or_default();
        let Some(id) = self
            .constelacoes
            .borrow()
            .get(indice)
            .map(|constelacao| constelacao.id.clone())
        else {
            return;
        };
        let pedido = self.pedido_da_constelacao.get();
        self.buscar(
            constelacoes::pode_moderar(id),
            move |leitura, tela, resposta| {
                let Ok(modera) = resposta else {
                    return;
                };
                if leitura.pedido_da_constelacao.get() == pedido {
                    leitura.definir_moderacao(tela, modera);
                }
            },
        );
    }

    fn carregar_membros(self: &Rc<Self>, tela: &Principal) {
        let indice: usize = tela.get_constelacao().try_into().unwrap_or_default();
        let Some(id) = self
            .constelacoes
            .borrow()
            .get(indice)
            .map(|constelacao| constelacao.id.clone())
        else {
            return;
        };
        let pedido = self.pedido_da_constelacao.get();
        self.buscar(
            membros::listar_membros(id),
            move |leitura, tela, resposta| {
                if leitura.pedido_da_constelacao.get() != pedido {
                    return;
                }
                let Ok(grupos) = resposta else {
                    return;
                };
                let eu = sessao::usuario_atual().map(|usuario| usuario.id);
                leitura.estrelas.borrow_mut().receber(grupos, eu);
                leitura.lembrar_fichas(leitura.estrelas.borrow().fichas());
                leitura.estrelas.borrow().mostrar_contagem(tela);
                leitura.pintar_salas(tela);
            },
        );
    }

    fn mostrar_historico(&self, tela: &Principal, canal: &str, pagina: PaginaDeMensagens) {
        self.mudar_de_canal(tela, canal);
        self.pedido_do_canal
            .set(self.pedido_do_canal.get().wrapping_add(1));
        self.buscando_canal.set(false);
        self.dia_da_carga.set(Some(Local::now().date_naive()));
        self.conversa
            .borrow_mut()
            .substituir(na_tela(pagina.mensagens));
        self.antigas.borrow_mut().recomecar(pagina.proxima);
        let dados = tela.global::<Dados>();
        dados.set_novas(0);
        dados.set_conversa("pronto".into());
    }

    fn carregar_canal(self: &Rc<Self>, tela: &Principal, canal: &str) {
        self.recarregar_canal(tela, canal, false);
    }

    fn recarregar_canal(self: &Rc<Self>, tela: &Principal, canal: &str, parado: bool) {
        if canal.is_empty() {
            return;
        }
        let pedido = self.pedido_do_canal.get().wrapping_add(1);
        self.pedido_do_canal.set(pedido);
        let dados = tela.global::<Dados>();
        let situacao = dados.get_conversa();
        if *self.canal_na_tela.borrow() != canal || (situacao != "pronto" && situacao != "vazio") {
            self.mudar_de_canal(tela, canal);
            self.conversa.borrow_mut().substituir(Vec::new());
            dados.set_conversa("carregando".into());
        }
        self.buscando_canal.set(true);
        let direta = self.e_direta(canal);
        let pagina = antigas::buscar_pagina(canal.to_string(), direta, None);
        self.buscar(pagina, move |leitura, tela, resposta| {
            if leitura.pedido_do_canal.get() != pedido {
                return;
            }
            leitura.buscando_canal.set(false);
            let dados = tela.global::<Dados>();
            match resposta {
                Ok(pagina) => {
                    let seguir = !parado
                        && (leitura.conversa.borrow().ultima().is_none() || tela.get_no_fim());
                    let historico = na_tela(pagina.mensagens);
                    let hoje = Some(Local::now().date_naive());
                    let mut conversa = leitura.conversa.borrow_mut();
                    let primeira = conversa.primeira().map(|mensagem| mensagem.id.clone());
                    if leitura.dia_da_carga.replace(hoje) == hoje {
                        conversa.reconciliar(historico);
                    } else {
                        conversa.substituir(historico);
                    }
                    if conversa.primeira().map(|mensagem| &mensagem.id) != primeira.as_ref() {
                        leitura.antigas.borrow_mut().recomecar(pagina.proxima);
                    }
                    if seguir {
                        conversa.ver_tudo();
                    }
                    dados.set_novas(conversa.nao_vistas() as i32);
                    let situacao = if conversa.ultima().is_none() {
                        "vazio"
                    } else {
                        "pronto"
                    };
                    drop(conversa);
                    dados.set_conversa(situacao.into());
                    for aviso in leitura.na_fila.take() {
                        leitura.aplicar(tela, aviso);
                    }
                    if seguir {
                        ir_para_o_fim(tela);
                    }
                }
                Err(erro) if dados.get_conversa() == "carregando" => {
                    leitura.na_fila.borrow_mut().clear();
                    leitura.conversa.borrow_mut().substituir(Vec::new());
                    dados.set_erro(explicar(&erro).into());
                    dados.set_conversa("erro".into());
                }
                Err(_) => {
                    for aviso in leitura.na_fila.take() {
                        leitura.aplicar(tela, aviso);
                    }
                }
            }
        });
    }
}

fn ir_para_o_fim(tela: &Principal) {
    let fraca = tela.as_weak();
    Timer::single_shot(Duration::from_millis(50), move || {
        if let Some(tela) = fraca.upgrade() {
            tela.invoke_ir_para_o_fim();
        }
    });
}

fn explicar(erro: &ErroDeAcesso) -> &'static str {
    match erro {
        ErroDeAcesso::SemConexao => "Sem conexão. Confira a internet e tente de novo.",
        ErroDeAcesso::MuitasTentativas => {
            "Muitos pedidos seguidos. Espere um pouco e tente de novo."
        }
        _ => "O servidor não entregou os dados. Tente de novo em instantes.",
    }
}

fn no_trilho(constelacao: &constelacoes::Constelacao) -> Constelacao {
    Constelacao {
        nome: constelacao.nome.as_str().into(),
        inicial: inicial(&constelacao.nome).into(),
        foto: constelacao.icone.as_deref().unwrap_or_default().into(),
        novidade: false,
    }
}

fn categorias(constelacao: &constelacoes::Constelacao) -> Vec<Categoria> {
    constelacao
        .grupos
        .iter()
        .map(|grupo| Categoria {
            nome: grupo.categoria.clone().unwrap_or_default(),
            recolhida: false,
            canais: grupo
                .canais
                .iter()
                .map(|canal| Canal {
                    id: canal.id.as_str().into(),
                    nome: canal.nome.as_str().into(),
                    voz: canal.voz,
                    presentes: ModelRc::new(VecModel::default()),
                    ..Default::default()
                })
                .collect(),
        })
        .collect()
}

fn na_tela(origem: Vec<mensagens::Mensagem>) -> Vec<Mensagem> {
    let eu = sessao::usuario_atual().map(|usuario| usuario.id);
    converter(
        origem,
        &eu.unwrap_or_default(),
        &Local,
        Local::now().date_naive(),
    )
}

fn rotulo_do_dia(dia: NaiveDate, hoje: NaiveDate) -> String {
    if dia == hoje {
        return "Hoje".into();
    }
    if hoje.pred_opt() == Some(dia) {
        return "Ontem".into();
    }
    let mes = MESES[dia.month0() as usize];
    if dia.year() == hoje.year() {
        format!("{} de {mes}", dia.day())
    } else {
        format!("{} de {mes} de {}", dia.day(), dia.year())
    }
}

fn converter<Z: TimeZone>(
    origem: Vec<mensagens::Mensagem>,
    eu: &str,
    zona: &Z,
    hoje: NaiveDate,
) -> Vec<Mensagem> {
    origem
        .into_iter()
        .map(|mensagem| {
            let (dia, minuto) = DateTime::parse_from_rfc3339(&mensagem.criada_em)
                .map(|momento| {
                    let local = momento.with_timezone(zona);
                    (
                        rotulo_do_dia(local.date_naive(), hoje),
                        local.hour() * 60 + local.minute(),
                    )
                })
                .unwrap_or_default();
            let anexos = mensagem
                .anexos
                .into_iter()
                .enumerate()
                .map(|(posicao, anexo)| {
                    let nome = match anexo.nome.as_str() {
                        "" if anexo.figurinha => "Figurinha".into(),
                        "" => "Anexo".into(),
                        _ => anexo.nome.clone(),
                    };
                    anexos::remoto(format!("{}-{posicao}", mensagem.id), nome, anexo)
                })
                .collect();
            let citacao = mensagem.responde_a.as_ref().map(|original| {
                match (original.resumo.as_str(), original.anexo_do_original) {
                    ("", None) => (String::new(), "Mensagem apagada".into()),
                    ("", Some(_)) => (original.autor.clone(), "anexo".into()),
                    (resumo, _) => (original.autor.clone(), resumo.into()),
                }
            });
            Mensagem {
                minha: mensagem.autor_id == eu,
                mencao: mensagem.mencoes.iter().any(|mencionado| mencionado == eu),
                id: mensagem.id,
                autor: mensagem.autor,
                autor_id: mensagem.autor_id,
                foto: mensagem.avatar.unwrap_or_default(),
                dia,
                minuto,
                texto: mensagem.conteudo,
                editada: mensagem.editada,
                nova: false,
                fixada: mensagem.fixada,
                resposta: mensagem.responde_a.map(|original| original.id),
                citacao,
                anexos: Anexos::new(anexos),
            }
        })
        .collect()
}

#[cfg(test)]
mod testes {
    use super::*;
    use astra_nucleo::api::mensagens::Referencia;
    use chrono::FixedOffset;

    fn dia(ano: i32, mes: u32, dia: u32) -> NaiveDate {
        NaiveDate::from_ymd_opt(ano, mes, dia).unwrap()
    }

    #[test]
    fn o_dia_vira_hoje_ontem_ou_a_data_por_extenso() {
        let hoje = dia(2027, 1, 1);
        for (quando, esperado) in [
            (dia(2027, 1, 1), "Hoje"),
            (dia(2026, 12, 31), "Ontem"),
            (dia(2026, 3, 5), "5 de março de 2026"),
        ] {
            assert_eq!(rotulo_do_dia(quando, hoje), esperado);
        }
        assert_eq!(
            rotulo_do_dia(dia(2027, 1, 1), dia(2027, 2, 1)),
            "1 de janeiro"
        );
    }

    #[test]
    fn a_mensagem_do_servidor_vira_a_da_tela_no_fuso_local() {
        let origem = mensagens::Mensagem {
            id: "m".into(),
            autor: "Outra".into(),
            autor_id: "o".into(),
            conteudo: "oi".into(),
            criada_em: "2026-12-31T02:30:00.000Z".into(),
            responde_a: Some(Referencia {
                id: "antiga".into(),
                autor: "Eu".into(),
                resumo: "primeira".into(),
                anexo_do_original: None,
            }),
            mencoes: vec!["eu".into()],
            ..Default::default()
        };
        let brasilia = FixedOffset::west_opt(3 * 3600).unwrap();
        let convertida = converter(vec![origem], "eu", &brasilia, dia(2026, 12, 31)).remove(0);
        assert_eq!(convertida.dia, "Ontem");
        assert_eq!(convertida.minuto, 23 * 60 + 30);
        assert!(convertida.mencao);
        assert!(!convertida.minha);
        assert_eq!(convertida.resposta.as_deref(), Some("antiga"));
        assert_eq!(
            convertida.citacao,
            Some(("Eu".into(), "primeira".to_string()))
        );
    }
}
