use super::grade::{Grade, Item, Saida};
use super::Leitura;
use crate::{Gifs, Principal};
use astra_nucleo::api::gifs::{
    enviar_gif_no_canal, enviar_gif_no_sussurro, gifs_disponiveis, listar_gifs, Gif,
};
use slint::{ComponentHandle, Timer, TimerMode};
use std::rc::Rc;
use std::time::Duration;

const ESPERA_DA_DIGITACAO: Duration = Duration::from_millis(400);
const SAIDA: Saida = Saida {
    caixa: (480, 480),
    previa: |tela, chave, miniatura| {
        tela.global::<Gifs>().invoke_previa_chegou(chave, miniatura);
    },
    quadro: |tela, chave, quadro| {
        tela.global::<Gifs>().invoke_quadro_chegou(chave, quadro);
    },
};

#[derive(Default)]
pub struct Busca {
    lista: Vec<Gif>,
    canal: String,
    espera: Timer,
    grade: Grade,
}

impl Leitura {
    pub(super) fn ligar_os_gifs(self: &Rc<Self>, tela: &Principal) {
        let gifs = tela.global::<Gifs>();
        gifs.set_itens(self.gifs.borrow().grade.modelo());

        let da_abertura = self.clone();
        gifs.on_abrir(move || {
            da_abertura.com_a_tela(|leitura, tela| leitura.abrir_gifs(tela));
        });
        let da_busca = self.clone();
        gifs.on_buscar(move |termo| {
            da_busca.com_a_tela(|leitura, _| leitura.esperar_a_digitacao(termo.into()));
        });
        let da_previa = self.clone();
        gifs.on_animar(move |indice| {
            da_previa.com_a_tela(|leitura, tela| {
                let mudou = leitura.gifs.borrow_mut().grade.animar(tela, indice, &SAIDA);
                if mudou {
                    tela.global::<Gifs>().set_vivo(-1);
                }
            });
        });
        let da_escolha = self.clone();
        gifs.on_enviar(move |indice| {
            da_escolha.com_a_tela(|leitura, tela| leitura.enviar_gif(tela, indice));
        });
        let da_saida = self.clone();
        gifs.on_fechar(move || {
            da_saida.com_a_tela(|leitura, tela| leitura.largar_gifs(tela));
        });
        let da_chegada = self.clone();
        gifs.on_previa_chegou(move |chave, miniatura| {
            da_chegada
                .gifs
                .borrow()
                .grade
                .mostrar_previa(&chave, miniatura);
        });
        let do_quadro = self.clone();
        gifs.on_quadro_chegou(move |chave, quadro| {
            do_quadro.com_a_tela(|leitura, tela| {
                if let Some(indice) = leitura.gifs.borrow().grade.do_quadro(&chave) {
                    let gifs = tela.global::<Gifs>();
                    gifs.set_quadro(quadro);
                    gifs.set_vivo(indice);
                }
            });
        });
    }

    pub(super) fn verificar_gifs(self: &Rc<Self>) {
        self.buscar(gifs_disponiveis(), |_, tela, resposta| {
            tela.global::<Gifs>()
                .set_disponivel(resposta.unwrap_or(false));
        });
    }

    fn abrir_gifs(self: &Rc<Self>, tela: &Principal) {
        let canal = self.canal_na_tela.borrow().clone();
        let ja_carregado = {
            let mut busca = self.gifs.borrow_mut();
            let mesmo = busca.canal == canal && !busca.lista.is_empty();
            busca.canal = canal;
            mesmo
        };
        if !ja_carregado {
            let termo = tela.global::<Gifs>().get_termo().into();
            self.carregar_gifs(tela, termo);
        }
    }

    fn esperar_a_digitacao(self: &Rc<Self>, termo: String) {
        let leitura = self.clone();
        let espera = if termo.trim().is_empty() {
            Duration::ZERO
        } else {
            ESPERA_DA_DIGITACAO
        };
        self.gifs
            .borrow()
            .espera
            .start(TimerMode::SingleShot, espera, move || {
                let termo = termo.clone();
                leitura.com_a_tela(|leitura, tela| leitura.carregar_gifs(tela, termo));
            });
    }

    fn carregar_gifs(self: &Rc<Self>, tela: &Principal, termo: String) {
        let pedido = {
            let mut busca = self.gifs.borrow_mut();
            busca.lista.clear();
            busca.grade.esvaziar();
            busca.grade.pedido()
        };
        let gifs = tela.global::<Gifs>();
        gifs.set_escolhido(-1);
        gifs.set_vivo(-1);
        gifs.set_situacao("carregando".into());
        self.buscar(
            listar_gifs(Some(termo), None),
            move |leitura, tela, resposta| {
                if leitura.gifs.borrow().grade.pedido() != pedido {
                    return;
                }
                match resposta {
                    Ok(pagina) => leitura.mostrar_gifs(tela, pagina.gifs),
                    Err(_) => tela.global::<Gifs>().set_situacao("erro".into()),
                }
            },
        );
    }

    fn mostrar_gifs(self: &Rc<Self>, tela: &Principal, lista: Vec<Gif>) {
        let situacao = if lista.is_empty() { "vazio" } else { "" };
        tela.global::<Gifs>().set_situacao(situacao.into());
        let itens = lista
            .iter()
            .map(|gif| Item {
                titulo: gif.titulo.clone(),
                endereco: gif.miniatura.clone(),
            })
            .collect();
        let mut busca = self.gifs.borrow_mut();
        busca.grade.preencher(tela, itens, &SAIDA);
        busca.lista = lista;
    }

    fn enviar_gif(self: &Rc<Self>, tela: &Principal, indice: i32) {
        let canal = self.canal_na_tela.borrow().clone();
        let gif = {
            let busca = self.gifs.borrow();
            usize::try_from(indice)
                .ok()
                .filter(|_| !canal.is_empty() && busca.canal == canal)
                .and_then(|indice| busca.lista.get(indice).cloned())
        };
        let Some(gif) = gif else {
            return;
        };
        let direta = self.e_direta(&canal);
        let alvo = canal.clone();
        self.enviar_so_anexo(tela, canal, move |responde_a| async move {
            if direta {
                enviar_gif_no_sussurro(alvo, gif, responde_a).await
            } else {
                enviar_gif_no_canal(alvo, gif, responde_a).await
            }
        });
    }

    pub(super) fn largar_gifs(&self, tela: &Principal) {
        let mut busca = self.gifs.borrow_mut();
        busca.espera.stop();
        busca.lista.clear();
        busca.grade.largar();
        let gifs = tela.global::<Gifs>();
        gifs.set_termo(Default::default());
        gifs.set_situacao(Default::default());
        gifs.set_escolhido(-1);
        gifs.set_vivo(-1);
        gifs.set_quadro(Default::default());
    }
}
