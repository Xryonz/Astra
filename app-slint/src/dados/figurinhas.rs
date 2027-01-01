use super::grade::{Grade, Item, Saida};
use super::Leitura;
use crate::{Figurinhas, Principal};
use astra_nucleo::api::figurinhas::{enviar_figurinha, listar_figurinhas, Figurinha};
use slint::ComponentHandle;
use std::rc::Rc;

const SAIDA: Saida = Saida {
    caixa: (256, 256),
    previa: |tela, chave, miniatura| {
        tela.global::<Figurinhas>()
            .invoke_previa_chegou(chave, miniatura);
    },
    quadro: |tela, chave, quadro| {
        tela.global::<Figurinhas>()
            .invoke_quadro_chegou(chave, quadro);
    },
};

#[derive(Default)]
pub struct Album {
    lista: Vec<Figurinha>,
    canal: String,
    grade: Grade,
}

impl Leitura {
    pub(super) fn ligar_as_figurinhas(self: &Rc<Self>, tela: &Principal) {
        let figurinhas = tela.global::<Figurinhas>();
        figurinhas.set_itens(self.figurinhas.borrow().grade.modelo());

        let da_abertura = self.clone();
        figurinhas.on_abrir(move || {
            da_abertura.com_a_tela(|leitura, tela| leitura.abrir_figurinhas(tela));
        });
        let da_previa = self.clone();
        figurinhas.on_animar(move |indice| {
            da_previa.com_a_tela(|leitura, tela| {
                let mudou = leitura
                    .figurinhas
                    .borrow_mut()
                    .grade
                    .animar(tela, indice, &SAIDA);
                if mudou {
                    tela.global::<Figurinhas>().set_vivo(-1);
                }
            });
        });
        let da_escolha = self.clone();
        figurinhas.on_enviar(move |indice| {
            da_escolha.com_a_tela(|leitura, tela| leitura.mandar_figurinha(tela, indice));
        });
        let da_saida = self.clone();
        figurinhas.on_fechar(move || {
            da_saida.com_a_tela(|leitura, tela| leitura.largar_figurinhas(tela));
        });
        let da_chegada = self.clone();
        figurinhas.on_previa_chegou(move |chave, miniatura| {
            da_chegada
                .figurinhas
                .borrow()
                .grade
                .mostrar_previa(&chave, miniatura);
        });
        let do_quadro = self.clone();
        figurinhas.on_quadro_chegou(move |chave, quadro| {
            do_quadro.com_a_tela(|leitura, tela| {
                if let Some(indice) = leitura.figurinhas.borrow().grade.do_quadro(&chave) {
                    let figurinhas = tela.global::<Figurinhas>();
                    figurinhas.set_quadro(quadro);
                    figurinhas.set_vivo(indice);
                }
            });
        });
    }

    fn abrir_figurinhas(self: &Rc<Self>, tela: &Principal) {
        let canal = self.canal_na_tela.borrow().clone();
        let indice: usize = tela.get_constelacao().try_into().unwrap_or_default();
        let constelacao = self
            .constelacoes
            .borrow()
            .get(indice)
            .map(|constelacao| constelacao.id.clone());
        let pedido = {
            let mut album = self.figurinhas.borrow_mut();
            album.canal = canal;
            if !album.grade.vazia() {
                return;
            }
            album.lista.clear();
            album.grade.esvaziar();
            album.grade.pedido()
        };
        let Some(constelacao) = constelacao else {
            return;
        };
        let figurinhas = tela.global::<Figurinhas>();
        figurinhas.set_escolhido(-1);
        figurinhas.set_vivo(-1);
        figurinhas.set_situacao("carregando".into());
        self.buscar(
            listar_figurinhas(constelacao),
            move |leitura, tela, resposta| {
                let mut album = leitura.figurinhas.borrow_mut();
                if album.grade.pedido() != pedido {
                    return;
                }
                let situacao = match resposta {
                    Ok(lista) => {
                        let itens = lista
                            .iter()
                            .map(|figurinha| Item {
                                titulo: figurinha.nome.clone(),
                                endereco: figurinha.imagem.clone(),
                            })
                            .collect();
                        album.grade.preencher(tela, itens, &SAIDA);
                        album.lista = lista;
                        if album.lista.is_empty() {
                            "vazio"
                        } else {
                            ""
                        }
                    }
                    Err(_) => "erro",
                };
                tela.global::<Figurinhas>().set_situacao(situacao.into());
            },
        );
    }

    fn mandar_figurinha(self: &Rc<Self>, tela: &Principal, indice: i32) {
        let canal = self.canal_na_tela.borrow().clone();
        let figurinha = {
            let album = self.figurinhas.borrow();
            usize::try_from(indice)
                .ok()
                .filter(|_| !canal.is_empty() && album.canal == canal)
                .and_then(|indice| album.lista.get(indice).cloned())
        };
        let Some(figurinha) = figurinha else {
            return;
        };
        let alvo = canal.clone();
        self.enviar_so_anexo(tela, canal, move |responde_a| {
            enviar_figurinha(alvo, figurinha, responde_a)
        });
    }

    pub(super) fn largar_figurinhas(&self, tela: &Principal) {
        let mut album = self.figurinhas.borrow_mut();
        album.lista.clear();
        album.grade.largar();
        let figurinhas = tela.global::<Figurinhas>();
        figurinhas.set_situacao(Default::default());
        figurinhas.set_escolhido(-1);
        figurinhas.set_vivo(-1);
        figurinhas.set_quadro(Default::default());
    }
}
