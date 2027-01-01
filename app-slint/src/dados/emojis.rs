use super::Leitura;
use crate::fonte::Fonte;
use crate::miniaturas::Miniaturas;
use crate::{Acoes, Escolhas, Miniatura, Principal};
use astra_nucleo::api::emojis::{listar_emojis, Emoji};
use slint::{
    ComponentHandle, Image, ModelRc, Rgba8Pixel, SharedPixelBuffer, SharedString, VecModel,
};
use std::collections::HashMap;
use std::rc::Rc;

const CAIXA: (u32, u32) = (96, 96);

#[derive(Default)]
pub struct Proprios {
    pedido: u32,
    figuras: HashMap<String, Image>,
    miniaturas: Option<Miniaturas>,
}

impl Proprios {
    fn figura(&self, marca: &str) -> Image {
        self.figuras.get(marca).cloned().unwrap_or_default()
    }

    fn nova_lista(&mut self, marcas: &[String]) {
        let vazia = Image::from_rgba8(SharedPixelBuffer::<Rgba8Pixel>::new(1, 1));
        self.figuras = marcas
            .iter()
            .map(|marca| (marca.clone(), vazia.clone()))
            .collect();
    }

    fn receber(&mut self, chave: &str, miniatura: Miniatura) -> bool {
        let Some((pedido, marca)) = chave.split_once(' ') else {
            return false;
        };
        if pedido.parse() != Ok(self.pedido) || !self.figuras.contains_key(marca) {
            return false;
        }
        if miniatura.falhou {
            self.figuras.remove(marca);
        } else {
            self.figuras.insert(marca.into(), miniatura.figura);
        }
        true
    }

    fn largar(&mut self) -> u32 {
        self.pedido = self.pedido.wrapping_add(1);
        self.figuras.clear();
        self.miniaturas = None;
        self.pedido
    }
}

fn repintar(tela: &Principal) {
    let acoes = tela.global::<Acoes>();
    acoes.set_versao_dos_emojis(acoes.get_versao_dos_emojis().wrapping_add(1));
}

impl Leitura {
    pub(super) fn ligar_os_proprios(self: &Rc<Self>, tela: &Principal) {
        let acoes = tela.global::<Acoes>();
        let da_consulta = self.clone();
        acoes.on_emoji(move |marca, _versao| da_consulta.proprios.borrow().figura(&marca));
        let da_chegada = self.clone();
        acoes.on_emoji_chegou(move |chave, miniatura| {
            let mudou = da_chegada.proprios.borrow_mut().receber(&chave, miniatura);
            if mudou {
                da_chegada.com_a_tela(|_, tela| repintar(tela));
            }
        });
    }

    pub(super) fn carregar_proprios(self: &Rc<Self>, tela: &Principal, constelacao: String) {
        let pedido = self.largar_proprios(tela);
        self.buscar(
            listar_emojis(constelacao),
            move |leitura, tela, resposta| {
                if leitura.proprios.borrow().pedido != pedido {
                    return;
                }
                if let Ok(lista) = resposta {
                    leitura.receber_proprios(tela, lista);
                }
            },
        );
    }

    fn receber_proprios(&self, tela: &Principal, lista: Vec<Emoji>) {
        let marcas: Vec<String> = lista
            .iter()
            .map(|emoji| format!(":{}:", emoji.nome.to_lowercase()))
            .collect();
        {
            let mut proprios = self.proprios.borrow_mut();
            proprios.nova_lista(&marcas);
            let pedido = proprios.pedido;
            let miniaturas = proprios.miniaturas.get_or_insert_with(|| {
                Miniaturas::new(tela.as_weak(), |tela, chave, miniatura| {
                    tela.global::<Acoes>().invoke_emoji_chegou(chave, miniatura);
                })
            });
            for (marca, emoji) in marcas.iter().zip(lista) {
                let chave = format!("{pedido} {marca}");
                miniaturas.pedir(&chave, Fonte::Rede(emoji.imagem), CAIXA);
            }
        }
        self.definir_proprios(tela, marcas);
    }

    pub(super) fn largar_proprios(&self, tela: &Principal) -> u32 {
        let pedido = self.proprios.borrow_mut().largar();
        self.definir_proprios(tela, Vec::new());
        pedido
    }

    fn definir_proprios(&self, tela: &Principal, marcas: Vec<String>) {
        self.conversa
            .borrow_mut()
            .definir_proprios(marcas.iter().cloned().collect());
        let modelo: Vec<SharedString> = marcas.into_iter().map(SharedString::from).collect();
        tela.global::<Escolhas>()
            .set_proprios(ModelRc::new(VecModel::from(modelo)));
        repintar(tela);
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn imagem_atrasada_de_outra_constelacao_nao_entra_e_a_que_falha_volta_a_ser_texto() {
        let mut proprios = Proprios::default();
        let marcas = [":party:".to_owned()];
        proprios.nova_lista(&marcas);
        let antiga = format!("{} :party:", proprios.pedido);
        proprios.largar();
        proprios.nova_lista(&marcas);
        let atual = format!("{} :party:", proprios.pedido);
        let falha = Miniatura {
            pronta: true,
            falhou: true,
            ..Default::default()
        };

        assert!(!proprios.receber(&antiga, falha.clone()));
        assert_eq!(proprios.figura(":party:").size().width, 1);
        assert!(proprios.receber(&atual, falha));
        assert_eq!(proprios.figura(":party:").size().width, 0);
        assert_eq!(proprios.figura(":outro:").size().width, 0);
    }
}
