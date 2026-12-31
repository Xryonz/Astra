use super::{na_tela, Leitura};
use crate::conversa::Conversa;
use crate::{Acoes, Dados, Principal};
use astra_nucleo::api::sessao::ErroDeAcesso;
use astra_nucleo::api::{fixadas, mensagens, sussurros};
use slint::{ComponentHandle, ModelRc, VecModel};
use std::rc::Rc;

impl Leitura {
    pub(super) fn gravar_edicao(self: &Rc<Self>, tela: &Principal, id: &str, texto: &str) {
        let dados = tela.global::<Dados>();
        if !dados.get_salvando().is_empty() {
            return;
        }
        let texto = texto.trim().to_string();
        let mudou = self
            .conversa
            .borrow()
            .mensagem(id)
            .is_some_and(|atual| atual.texto != texto);
        if texto.is_empty() || !mudou {
            tela.global::<Acoes>().invoke_concluir_edicao();
            return;
        }
        dados.set_salvando(id.into());
        dados.set_erro_da_edicao(Default::default());
        let canal = self.canal_na_tela.borrow().clone();
        let id = id.to_string();
        self.buscar(
            mensagens::editar_mensagem(canal, id.clone(), texto),
            move |leitura, tela, resposta| {
                let dados = tela.global::<Dados>();
                let acoes = tela.global::<Acoes>();
                dados.set_salvando(Default::default());
                let aberta = acoes.get_editando() == id.as_str();
                match resposta {
                    Ok(salvo) => {
                        leitura.conversa.borrow_mut().editar(&id, &salvo);
                        if aberta {
                            acoes.invoke_concluir_edicao();
                        }
                    }
                    Err(erro) => {
                        let recado = explicar_alteracao(&erro, "salvar a edição");
                        if aberta {
                            dados.set_erro_da_edicao(recado.into());
                        } else {
                            avisar(tela, &recado, true);
                        }
                    }
                }
            },
        );
    }

    pub(super) fn excluir(self: &Rc<Self>, tela: &Principal, id: &str) {
        let dados = tela.global::<Dados>();
        if !dados.get_excluindo().is_empty() {
            return;
        }
        dados.set_excluindo(id.into());
        dados.set_erro_da_exclusao(Default::default());
        let canal = self.canal_na_tela.borrow().clone();
        let id = id.to_string();
        let direta = self.e_direta(&canal);
        let mensagem = id.clone();
        let pedido = async move {
            if direta {
                sussurros::apagar_no_sussurro(canal, mensagem).await
            } else {
                mensagens::apagar_mensagem(canal, mensagem).await
            }
        };
        self.buscar(pedido, move |leitura, tela, resposta| {
            let Err(erro) = resposta else {
                leitura.concluir_exclusao(tela, &id);
                return;
            };
            let dados = tela.global::<Dados>();
            if dados.get_excluindo() != id.as_str() {
                return;
            }
            dados.set_excluindo(Default::default());
            let recado = explicar_alteracao(&erro, "apagar a mensagem");
            let acoes = tela.global::<Acoes>();
            if acoes.get_camada() == "apagar" && acoes.get_alvo() == id.as_str() {
                dados.set_erro_da_exclusao(recado.into());
            } else {
                avisar(tela, &recado, true);
            }
        });
    }

    pub(super) fn concluir_exclusao(&self, tela: &Principal, id: &str) -> bool {
        let dados = tela.global::<Dados>();
        if dados.get_excluindo() != id {
            return false;
        }
        dados.set_excluindo(Default::default());
        let acoes = tela.global::<Acoes>();
        if acoes.get_camada() == "apagar" && acoes.get_alvo() == id {
            acoes.invoke_fechar();
        }
        crate::apagar_com_saida(tela, self.conversa.clone(), id.to_string());
        true
    }

    pub(super) fn alternar_fixacao(self: &Rc<Self>, tela: &Principal, id: &str) {
        let Some(fixar) = self
            .conversa
            .borrow()
            .mensagem(id)
            .map(|mensagem| !mensagem.fixada)
        else {
            return;
        };
        let (espera, acao) = if fixar {
            ("Fixando…", "fixar a mensagem")
        } else {
            ("Desafixando…", "desafixar a mensagem")
        };
        avisar(tela, espera, false);
        let canal = self.canal_na_tela.borrow().clone();
        let id = id.to_string();
        let mensagem = id.clone();
        let pedido = async move {
            if fixar {
                fixadas::fixar_mensagem(canal, mensagem).await
            } else {
                fixadas::desafixar_mensagem(canal, mensagem).await
            }
        };
        self.buscar(pedido, move |leitura, tela, resposta| match resposta {
            Ok(()) => {
                leitura.conversa.borrow_mut().definir_fixada(&id, fixar);
                avisar(tela, "", false);
            }
            Err(erro) => avisar(tela, &explicar_alteracao(&erro, acao), true),
        });
    }

    pub(super) fn abrir_fixadas(self: &Rc<Self>, tela: &Principal) {
        let canal = self.canal_na_tela.borrow().clone();
        let pedido = self.pedido_das_fixadas.get().wrapping_add(1);
        self.pedido_das_fixadas.set(pedido);
        tela.global::<Dados>()
            .set_fixadas_estado("carregando".into());
        self.buscar(
            fixadas::listar_fixadas(canal.clone()),
            move |leitura, tela, resposta| {
                if leitura.pedido_das_fixadas.get() != pedido
                    || *leitura.canal_na_tela.borrow() != canal
                {
                    return;
                }
                let dados = tela.global::<Dados>();
                match resposta {
                    Ok(lista) => {
                        let linhas = Conversa::nova(na_tela(lista)).fixadas();
                        tela.global::<Acoes>()
                            .set_fixadas(ModelRc::new(VecModel::from(linhas)));
                        dados.set_fixadas_estado(Default::default());
                    }
                    Err(_) => dados.set_fixadas_estado("erro".into()),
                }
            },
        );
    }
}

fn avisar(tela: &Principal, recado: &str, falhou: bool) {
    let dados = tela.global::<Dados>();
    dados.set_aviso_da_acao(recado.into());
    dados.set_acao_falhou(falhou);
}

fn explicar_alteracao(erro: &ErroDeAcesso, acao: &str) -> String {
    match erro {
        ErroDeAcesso::Recusado => format!("Você não tem permissão para {acao}."),
        ErroDeAcesso::SemConexao => format!("Sem conexão: não foi possível {acao}."),
        ErroDeAcesso::MuitasTentativas => {
            "Muitos pedidos seguidos. Espere um pouco e tente de novo.".into()
        }
        _ => format!("Não foi possível {acao}."),
    }
}
