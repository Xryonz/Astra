use super::{ir_para_o_fim, na_tela, Leitura};
use crate::{Acoes, Dados, Principal};
use astra_nucleo::api::ao_vivo::{
    iniciar_ao_vivo, iniciar_presenca, MensagemAoVivo, PresencaAoVivo, TipoDeAviso, TipoDePresenca,
};
use chrono::Local;
use slint::{ComponentHandle, Model};
use std::rc::Rc;

enum Chegada {
    Mensagem(Box<MensagemAoVivo>),
    Presenca(PresencaAoVivo),
}

impl Leitura {
    pub(super) fn escutar(self: &Rc<Self>) {
        let (avisos, mut chegadas) = tokio::sync::mpsc::unbounded_channel();
        let das_mensagens = avisos.clone();
        self.motor.block_on(iniciar_ao_vivo(move |aviso| {
            let _ = das_mensagens.send(Chegada::Mensagem(Box::new(aviso)));
        }));
        iniciar_presenca(move |aviso| {
            let _ = avisos.send(Chegada::Presenca(aviso));
        });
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
                });
            }
        });
    }

    pub(super) fn receber(self: &Rc<Self>, tela: &Principal, aviso: MensagemAoVivo) {
        if let Some(recibo) = &aviso.mensagem.recibo {
            self.confirmar_envio(tela, &aviso.canal, recibo);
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
        }
    }

    fn mudar_presenca(self: &Rc<Self>, tela: &Principal, aviso: PresencaAoVivo) {
        match aviso.tipo {
            TipoDePresenca::Reconectou => {
                self.carregar_membros(tela);
                self.carregar_poderes(tela);
                let canal = self.canal_na_tela.borrow().clone();
                self.carregar_canal(tela, &canal);
            }
            TipoDePresenca::Mudou => {
                let posicao = self
                    .membros_ids
                    .borrow()
                    .iter()
                    .position(|id| *id == aviso.pessoa);
                let membros = tela.get_membros();
                let Some((indice, mut membro)) =
                    posicao.and_then(|indice| Some((indice, membros.row_data(indice)?)))
                else {
                    return;
                };
                membro.online = aviso.online;
                membros.set_row_data(indice, membro);
                tela.set_online(membros.iter().filter(|membro| membro.online).count() as i32);
            }
        }
    }
}
