use super::{ir_para_o_fim, na_tela, Leitura};
use crate::{conta, Acoes, Dados, Fotos, Principal};
use astra_nucleo::api::ao_vivo::{
    iniciar_ao_vivo, iniciar_presenca, MensagemAoVivo, PresencaAoVivo, TipoDeAviso, TipoDePresenca,
};
use astra_nucleo::api::digitando::{iniciar_digitacao, Digitacao};
use astra_nucleo::api::perfil_ao_vivo::{iniciar_perfis, PerfilAoVivo};
use astra_nucleo::api::sessao;
use astra_nucleo::api::voz::{iniciar_voz, EstadoDaVoz};
use astra_nucleo::api::voz_ao_vivo::{iniciar_presenca_de_voz, PresencaDeVoz};
use chrono::Local;
use slint::ComponentHandle;
use std::rc::Rc;

enum Chegada {
    Mensagem(Box<MensagemAoVivo>),
    Presenca(PresencaAoVivo),
    Voz(EstadoDaVoz),
    PresencaDeVoz(PresencaDeVoz),
    Perfil(PerfilAoVivo),
    Digitacao(Digitacao),
}

impl Leitura {
    pub(super) fn escutar(self: &Rc<Self>) {
        let (avisos, mut chegadas) = tokio::sync::mpsc::unbounded_channel();
        let das_mensagens = avisos.clone();
        self.motor.block_on(iniciar_ao_vivo(move |aviso| {
            let _ = das_mensagens.send(Chegada::Mensagem(Box::new(aviso)));
        }));
        let da_presenca = avisos.clone();
        iniciar_presenca(move |aviso| {
            let _ = da_presenca.send(Chegada::Presenca(aviso));
        });
        let das_salas = avisos.clone();
        iniciar_presenca_de_voz(move |aviso| {
            let _ = das_salas.send(Chegada::PresencaDeVoz(aviso));
        });
        let dos_perfis = avisos.clone();
        iniciar_perfis(move |aviso| {
            let _ = dos_perfis.send(Chegada::Perfil(aviso));
        });
        let de_quem_escreve = avisos.clone();
        iniciar_digitacao(move |aviso| {
            let _ = de_quem_escreve.send(Chegada::Digitacao(aviso));
        });
        self.motor.block_on(iniciar_voz(move |estado| {
            let _ = avisos.send(Chegada::Voz(estado));
        }));
        let sessao = self.sessao.get();
        let leitura = self.clone();
        let _ = slint::spawn_local(async move {
            while let Some(chegada) = chegadas.recv().await {
                if leitura.sessao.get() != sessao {
                    break;
                }
                leitura.com_a_tela(|leitura, tela| match chegada {
                    Chegada::Mensagem(aviso) => leitura.receber(tela, *aviso),
                    Chegada::Presenca(aviso) => leitura.mudar_presenca(tela, aviso),
                    Chegada::Voz(estado) => leitura.receber_voz(tela, estado),
                    Chegada::PresencaDeVoz(aviso) => leitura.receber_presenca_de_voz(tela, aviso),
                    Chegada::Perfil(aviso) => leitura.mudar_perfil(tela, aviso),
                    Chegada::Digitacao(aviso) => leitura.receber_digitacao(tela, aviso),
                });
            }
        });
    }

    pub(super) fn receber(self: &Rc<Self>, tela: &Principal, aviso: MensagemAoVivo) {
        if matches!(
            aviso.tipo,
            TipoDeAviso::Atividade | TipoDeAviso::ChegouAgora
        ) {
            self.notificar(tela, &aviso);
            if aviso.tipo == TipoDeAviso::Atividade {
                self.anotar_atividade(tela, &aviso.canal);
            }
            return;
        }
        if let Some(recibo) = &aviso.mensagem.recibo {
            self.confirmar_envio(tela, &aviso.canal, recibo);
        }
        if aviso.tipo == TipoDeAviso::Nova
            && self
                .digitando
                .borrow_mut()
                .parou(&aviso.canal, &aviso.mensagem.autor_id)
        {
            self.pintar_digitacao(tela);
        }
        if self.e_direta(&aviso.canal) {
            self.receber_direta(tela, &aviso);
        } else if tela.window().is_visible() && self.chegou_no_canal_aberto(&aviso) {
            self.marcar_lida(&aviso.canal);
        }
        if *self.canal_na_tela.borrow() != aviso.canal {
            return;
        }
        if self.buscando_canal.get() {
            self.na_fila.borrow_mut().push(aviso);
        } else if matches!(
            tela.global::<Dados>().get_conversa().as_str(),
            "pronto" | "vazio"
        ) {
            self.aplicar(tela, aviso);
        }
    }

    fn chegou_no_canal_aberto(&self, aviso: &MensagemAoVivo) -> bool {
        aviso.tipo == TipoDeAviso::Nova
            && *self.canal_na_tela.borrow() == aviso.canal
            && sessao::usuario_atual().is_some_and(|usuario| usuario.id != aviso.mensagem.autor_id)
            && self
                .conversa
                .borrow()
                .mensagem(&aviso.mensagem.id)
                .is_none()
    }

    pub(super) fn aplicar(self: &Rc<Self>, tela: &Principal, aviso: MensagemAoVivo) {
        let dados = tela.global::<Dados>();
        let id = aviso.mensagem.id.clone();
        match aviso.tipo {
            TipoDeAviso::Nova => {
                if self.dia_da_carga.get() != Some(Local::now().date_naive()) {
                    self.carregar_canal(tela, &aviso.canal);
                    return;
                }
                let Some(mensagem) = na_tela(vec![aviso.mensagem]).pop() else {
                    return;
                };
                let no_fim = tela.get_no_fim();
                let mut conversa = self.conversa.borrow_mut();
                let inedita = conversa.mensagem(&id).is_none();
                let seguir = inedita && (mensagem.minha || no_fim);
                conversa.receber(mensagem);
                if seguir {
                    conversa.ver_tudo();
                } else if inedita {
                    conversa.marcar_nao_vista(&id);
                }
                dados.set_novas(conversa.nao_vistas() as i32);
                drop(conversa);
                dados.set_conversa("pronto".into());
                if seguir {
                    ir_para_o_fim(tela);
                }
            }
            TipoDeAviso::Editada => self
                .conversa
                .borrow_mut()
                .editar(&id, &aviso.mensagem.conteudo),
            TipoDeAviso::Apagada => {
                if self.concluir_exclusao(tela, &id) {
                    return;
                }
                self.conversa.borrow_mut().apagar(&id);
                dados.set_novas(self.conversa.borrow().nao_vistas() as i32);
                if self.conversa.borrow().ultima().is_none() {
                    dados.set_conversa("vazio".into());
                }
                let acoes = tela.global::<Acoes>();
                if acoes.get_respondendo() == id.as_str() {
                    acoes.set_respondendo(Default::default());
                }
                if acoes.get_camada() == "apagar" && acoes.get_alvo() == id.as_str() {
                    acoes.invoke_fechar();
                }
            }
            TipoDeAviso::Fixacao => self
                .conversa
                .borrow_mut()
                .definir_fixada(&id, aviso.mensagem.fixada),
            TipoDeAviso::Atividade | TipoDeAviso::ChegouAgora => {}
        }
    }

    fn mudar_perfil(self: &Rc<Self>, tela: &Principal, perfil: PerfilAoVivo) {
        if let Some(eu) = sessao::usuario_atual().filter(|eu| eu.id == perfil.pessoa) {
            tela.set_eu(conta::na_tela(&eu));
        }
        let foto = perfil.avatar.clone().unwrap_or_default();
        self.conversa
            .borrow_mut()
            .mudar_perfil(&perfil.pessoa, &perfil.nome, &foto);
        let ficha = (perfil.pessoa.clone(), perfil.nome.clone(), foto);
        self.lembrar_fichas(std::iter::once(ficha));
        self.pintar_salas(tela);
        let aberta = self.canal_na_tela.borrow().clone();
        if self.diretas.borrow().e_com(&aberta, &perfil.pessoa) {
            tela.set_titulo(perfil.nome.as_str().into());
        }
        self.diretas.borrow_mut().mudar_perfil(perfil.clone());
        self.pintar_diretas(tela);
        self.estrelas.borrow_mut().mudar_perfil(perfil);
    }

    fn mudar_presenca(self: &Rc<Self>, tela: &Principal, aviso: PresencaAoVivo) {
        match aviso.tipo {
            TipoDePresenca::Reconectou => {
                self.digitando.borrow_mut().esquecer_todos();
                self.pintar_digitacao(tela);
                tela.global::<Fotos>().invoke_tentar_de_novo();
                if !tela.global::<Dados>().get_nas_diretas() {
                    self.carregar_membros(tela);
                    self.carregar_poderes(tela);
                }
                self.carregar_presenca_de_voz(tela);
                self.carregar_diretas();
                self.carregar_nao_lidas();
                let canal = self.canal_na_tela.borrow().clone();
                self.carregar_canal(tela, &canal);
                self.ler(tela, &canal);
            }
            TipoDePresenca::Mudou => {
                self.diretas
                    .borrow_mut()
                    .mudar_presenca(&aviso.pessoa, aviso.online);
                self.pintar_diretas(tela);
                self.estrelas
                    .borrow_mut()
                    .mudar_presenca(aviso.pessoa, aviso.online);
                self.estrelas.borrow().mostrar_contagem(tela);
            }
        }
    }
}
