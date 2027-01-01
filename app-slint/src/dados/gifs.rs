use super::envio::explicar_envio;
use super::Leitura;
use crate::fonte::Fonte;
use crate::miniaturas::Miniaturas;
use crate::tocador::Tocador;
use crate::{Acoes, Dados, GifNaGrade, Gifs, Miniatura, Principal, Tema};
use astra_nucleo::api::ao_vivo::{MensagemAoVivo, TipoDeAviso};
use astra_nucleo::api::gifs::{
    enviar_gif_no_canal, enviar_gif_no_sussurro, gifs_disponiveis, listar_gifs, Gif,
};
use slint::{ComponentHandle, Model, ModelRc, Timer, TimerMode, VecModel};
use std::rc::Rc;
use std::time::Duration;

const ESPERA_DA_DIGITACAO: Duration = Duration::from_millis(400);
const CAIXA_DA_PREVIA: (u32, u32) = (480, 480);

#[derive(Default)]
pub struct Busca {
    pedido: u32,
    lista: Vec<Gif>,
    modelo: Rc<VecModel<GifNaGrade>>,
    canal: String,
    espera: Timer,
    miniaturas: Option<Miniaturas>,
    tocador: Option<Tocador>,
}

impl Busca {
    fn nova_pagina(&mut self, lista: Vec<Gif>) {
        self.pedido = self.pedido.wrapping_add(1);
        self.tocador = None;
        self.modelo.set_vec(
            lista
                .iter()
                .map(|gif| GifNaGrade {
                    titulo: gif.titulo.as_str().into(),
                    figura: Default::default(),
                })
                .collect::<Vec<_>>(),
        );
        self.lista = lista;
    }

    fn chave(&self, indice: usize) -> String {
        format!("{}:{indice}", self.pedido)
    }

    fn indice_da_chave(&self, chave: &str) -> Option<usize> {
        let (pedido, indice) = chave.split_once(':')?;
        let indice = indice.parse().ok()?;
        (pedido.parse() == Ok(self.pedido) && indice < self.lista.len()).then_some(indice)
    }
}

impl Leitura {
    pub(super) fn ligar_os_gifs(self: &Rc<Self>, tela: &Principal) {
        let gifs = tela.global::<Gifs>();
        gifs.set_itens(ModelRc::from(self.gifs.borrow().modelo.clone()));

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
            da_previa.com_a_tela(|leitura, tela| leitura.animar_gif(tela, indice));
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
            da_chegada.mostrar_previa(&chave, miniatura);
        });
        let do_quadro = self.clone();
        gifs.on_quadro_chegou(move |chave, quadro| {
            do_quadro.com_a_tela(|leitura, tela| leitura.mostrar_quadro(tela, &chave, quadro));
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
            busca.nova_pagina(Vec::new());
            busca.pedido
        };
        let gifs = tela.global::<Gifs>();
        gifs.set_escolhido(-1);
        gifs.set_vivo(-1);
        gifs.set_situacao("carregando".into());
        self.buscar(
            listar_gifs(Some(termo), None),
            move |leitura, tela, resposta| {
                if leitura.gifs.borrow().pedido != pedido {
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
        let mut busca = self.gifs.borrow_mut();
        busca.nova_pagina(lista);
        let pedidos: Vec<(String, String)> = busca
            .lista
            .iter()
            .enumerate()
            .map(|(indice, gif)| (busca.chave(indice), gif.miniatura.clone()))
            .collect();
        let fraca = tela.as_weak();
        let miniaturas = busca.miniaturas.get_or_insert_with(|| {
            Miniaturas::new(fraca, |tela, chave, miniatura| {
                tela.global::<Gifs>().invoke_previa_chegou(chave, miniatura);
            })
        });
        for (chave, endereco) in pedidos {
            miniaturas.pedir(&chave, Fonte::Rede(endereco), CAIXA_DA_PREVIA);
        }
    }

    fn mostrar_previa(&self, chave: &str, miniatura: Miniatura) {
        let busca = self.gifs.borrow();
        let Some(indice) = busca.indice_da_chave(chave) else {
            return;
        };
        if let Some(mut linha) = busca.modelo.row_data(indice) {
            linha.figura = miniatura.figura;
            busca.modelo.set_row_data(indice, linha);
        }
    }

    fn animar_gif(&self, tela: &Principal, indice: i32) {
        let mut busca = self.gifs.borrow_mut();
        let parado = tela.global::<Tema>().get_movimento_reduzido();
        let escolhido = usize::try_from(indice)
            .ok()
            .filter(|indice| !parado && *indice < busca.lista.len());
        let chave = escolhido.map(|indice| busca.chave(indice));
        if busca.tocador.as_ref().map(|tocador| &tocador.chave) == chave.as_ref() {
            return;
        }
        tela.global::<Gifs>().set_vivo(-1);
        busca.tocador = escolhido.zip(chave).map(|(indice, chave)| {
            Tocador::ligar(
                tela.as_weak(),
                &chave,
                Fonte::Rede(busca.lista[indice].miniatura.clone()),
                Some(CAIXA_DA_PREVIA),
                |tela, chave, quadro| {
                    tela.global::<Gifs>().invoke_quadro_chegou(chave, quadro);
                },
            )
        });
    }

    fn mostrar_quadro(&self, tela: &Principal, chave: &str, quadro: slint::Image) {
        let busca = self.gifs.borrow();
        if busca
            .tocador
            .as_ref()
            .is_none_or(|tocador| tocador.chave != chave)
        {
            return;
        }
        if let Some(indice) = busca.indice_da_chave(chave) {
            let gifs = tela.global::<Gifs>();
            gifs.set_quadro(quadro);
            gifs.set_vivo(indice as i32);
        }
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
        let citada = tela.global::<Acoes>().get_respondendo().to_string();
        let responde_a = (!citada.is_empty()).then(|| citada.clone());
        let direta = self.e_direta(&canal);
        let alvo = canal.clone();
        tela.global::<Dados>().set_erro_do_envio(Default::default());
        let pedido = async move {
            if direta {
                enviar_gif_no_sussurro(alvo, gif, responde_a).await
            } else {
                enviar_gif_no_canal(alvo, gif, responde_a).await
            }
        };
        self.buscar(pedido, move |leitura, tela, resposta| {
            let na_tela = *leitura.canal_na_tela.borrow() == canal;
            match resposta {
                Ok(mensagem) => {
                    let acoes = tela.global::<Acoes>();
                    if na_tela && acoes.get_respondendo() == citada.as_str() {
                        acoes.set_respondendo(Default::default());
                    }
                    let aviso = MensagemAoVivo {
                        canal,
                        tipo: TipoDeAviso::Nova,
                        mensagem,
                    };
                    leitura.receber(tela, aviso);
                }
                Err(erro) => {
                    let recado = explicar_envio(&erro);
                    if na_tela {
                        tela.global::<Dados>().set_erro_do_envio(recado.into());
                    } else {
                        leitura.caixas.borrow_mut().anotar_erro(&canal, recado);
                    }
                }
            }
        });
    }

    pub(super) fn largar_gifs(&self, tela: &Principal) {
        let mut busca = self.gifs.borrow_mut();
        busca.espera.stop();
        busca.nova_pagina(Vec::new());
        busca.miniaturas = None;
        let gifs = tela.global::<Gifs>();
        gifs.set_termo(Default::default());
        gifs.set_situacao(Default::default());
        gifs.set_escolhido(-1);
        gifs.set_vivo(-1);
        gifs.set_quadro(Default::default());
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    fn gif(id: &str) -> Gif {
        Gif {
            id: id.into(),
            titulo: id.into(),
            miniatura: format!("https://exemplo.invalido/{id}.gif"),
            url: format!("https://exemplo.invalido/{id}.gif"),
            largura: None,
            altura: None,
            tamanho: 0,
        }
    }

    #[test]
    fn previa_de_uma_busca_antiga_e_ignorada() {
        let mut busca = Busca::default();
        busca.nova_pagina(vec![gif("a"), gif("b")]);
        let antiga = busca.chave(1);
        assert_eq!(busca.indice_da_chave(&antiga), Some(1));

        busca.nova_pagina(vec![gif("c"), gif("d")]);

        assert_eq!(busca.indice_da_chave(&antiga), None);
        assert_eq!(busca.indice_da_chave(&busca.chave(2)), None);
        assert_eq!(busca.indice_da_chave(&busca.chave(0)), Some(0));
        assert_eq!(busca.modelo.row_count(), 2);
    }
}
