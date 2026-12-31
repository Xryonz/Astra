use super::Leitura;
use crate::{Acoes, Dados, Principal};
use astra_nucleo::api::ao_vivo::{
    acompanhar_canal, acompanhar_sussurro, MensagemAoVivo, TipoDeAviso,
};
use astra_nucleo::api::sessao::ErroDeAcesso;
use astra_nucleo::api::{mensagens, sussurros};
use slint::ComponentHandle;
use std::collections::HashMap;
use std::rc::Rc;

#[derive(Debug, Default, PartialEq)]
pub struct Rascunho {
    pub texto: String,
    pub responde_a: String,
    pub autor_citado: String,
    pub erro: String,
}

struct Envio {
    recibo: String,
    responde_a: String,
}

#[derive(Default)]
pub struct Caixas {
    rascunhos: HashMap<String, Rascunho>,
    em_envio: HashMap<String, Envio>,
}

impl Caixas {
    pub fn trocar(&mut self, de: &str, atual: Rascunho, para: &str) -> Rascunho {
        if !de.is_empty() {
            self.rascunhos.insert(de.into(), atual);
        }
        self.rascunhos.remove(para).unwrap_or_default()
    }

    pub fn enviando(&self, canal: &str) -> bool {
        self.em_envio.contains_key(canal)
    }

    pub fn comecar(&mut self, canal: &str, recibo: &str, responde_a: &str) -> bool {
        if self.enviando(canal) {
            return false;
        }
        let envio = Envio {
            recibo: recibo.into(),
            responde_a: responde_a.into(),
        };
        self.em_envio.insert(canal.into(), envio);
        true
    }

    pub fn confirmar(&mut self, canal: &str, recibo: &str) -> Option<String> {
        let envio = self.terminar(canal, recibo)?;
        self.rascunhos.remove(canal);
        Some(envio.responde_a)
    }

    pub fn falhar(&mut self, canal: &str, recibo: &str, erro: &str) -> bool {
        if self.terminar(canal, recibo).is_none() {
            return false;
        }
        if let Some(rascunho) = self.rascunhos.get_mut(canal) {
            rascunho.erro = erro.into();
        }
        true
    }

    fn terminar(&mut self, canal: &str, recibo: &str) -> Option<Envio> {
        self.em_envio
            .get(canal)
            .filter(|envio| envio.recibo == recibo)?;
        self.em_envio.remove(canal)
    }
}

impl Leitura {
    pub(super) fn mudar_de_canal(&self, tela: &Principal, canal: &str) {
        let anterior = self.canal_na_tela.borrow().clone();
        if anterior == canal {
            return;
        }
        let dados = tela.global::<Dados>();
        let acoes = tela.global::<Acoes>();
        let atual = Rascunho {
            texto: dados.get_texto_da_caixa().into(),
            responde_a: acoes.get_respondendo().into(),
            autor_citado: acoes.get_respondendo_a().into(),
            erro: dados.get_erro_do_envio().into(),
        };
        let proximo = self.caixas.borrow_mut().trocar(&anterior, atual, canal);
        dados.set_texto_da_caixa(proximo.texto.into());
        acoes.set_respondendo(proximo.responde_a.into());
        acoes.set_respondendo_a(proximo.autor_citado.into());
        dados.set_erro_do_envio(proximo.erro.into());
        dados.set_enviando(self.caixas.borrow().enviando(canal));
        dados.set_novas(0);
        dados.set_erro_da_edicao(Default::default());
        dados.set_aviso_da_acao(Default::default());
        dados.set_acao_falhou(false);
        self.na_fila.borrow_mut().clear();
        self.antigas.borrow_mut().recomecar(None);
        *self.canal_na_tela.borrow_mut() = canal.into();
        let direta = self.e_direta(canal);
        self.conversa.borrow_mut().direta = direta;
        acompanhar_canal((!canal.is_empty() && !direta).then(|| canal.into()));
        acompanhar_sussurro(direta.then(|| canal.into()));
        tela.invoke_conversa_trocou();
        self.ler(tela, canal);
    }

    pub(super) fn enviar(self: &Rc<Self>, tela: &Principal, texto: &str) {
        let canal = self.canal_na_tela.borrow().clone();
        let texto = texto.trim().to_string();
        if canal.is_empty() || texto.is_empty() {
            return;
        }
        let responde_a = tela.global::<Acoes>().get_respondendo().to_string();
        let recibo = mensagens::novo_recibo();
        if !self
            .caixas
            .borrow_mut()
            .comecar(&canal, &recibo, &responde_a)
        {
            return;
        }
        let dados = tela.global::<Dados>();
        dados.set_enviando(true);
        dados.set_erro_do_envio(Default::default());
        let direta = self.e_direta(&canal);
        let (alvo, marca) = (canal.clone(), Some(recibo.clone()));
        let responde_a = (!responde_a.is_empty()).then_some(responde_a);
        let pedido = async move {
            if direta {
                sussurros::enviar_no_sussurro(alvo, texto, responde_a, marca).await
            } else {
                mensagens::enviar_mensagem(alvo, texto, responde_a, marca).await
            }
        };
        self.buscar(pedido, move |leitura, tela, resposta| match resposta {
            Ok(mensagem) => {
                leitura.confirmar_envio(tela, &canal, &recibo);
                let aviso = MensagemAoVivo {
                    canal,
                    tipo: TipoDeAviso::Nova,
                    mensagem,
                };
                leitura.receber(tela, aviso);
            }
            Err(erro) => leitura.falhar_envio(tela, &canal, &recibo, &erro),
        });
    }

    pub(super) fn confirmar_envio(&self, tela: &Principal, canal: &str, recibo: &str) {
        let Some(responde_a) = self.caixas.borrow_mut().confirmar(canal, recibo) else {
            return;
        };
        if *self.canal_na_tela.borrow() != canal {
            return;
        }
        let acoes = tela.global::<Acoes>();
        if acoes.get_respondendo() == responde_a.as_str() {
            acoes.set_respondendo(Default::default());
        }
        let dados = tela.global::<Dados>();
        dados.set_texto_da_caixa(Default::default());
        dados.set_erro_do_envio(Default::default());
        dados.set_enviando(false);
    }

    fn falhar_envio(&self, tela: &Principal, canal: &str, recibo: &str, erro: &ErroDeAcesso) {
        let recado = explicar_envio(erro);
        if !self.caixas.borrow_mut().falhar(canal, recibo, recado) {
            return;
        }
        if *self.canal_na_tela.borrow() != canal {
            return;
        }
        let dados = tela.global::<Dados>();
        dados.set_erro_do_envio(recado.into());
        dados.set_enviando(false);
    }
}

fn explicar_envio(erro: &ErroDeAcesso) -> &'static str {
    match erro {
        ErroDeAcesso::SemConexao => "Sem conexão: não foi possível confirmar o envio.",
        ErroDeAcesso::MuitasTentativas => {
            "Muitos pedidos seguidos. Espere um pouco e envie de novo."
        }
        _ => "Não foi possível confirmar o envio.",
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    fn escrito(texto: &str) -> Rascunho {
        Rascunho {
            texto: texto.into(),
            ..Rascunho::default()
        }
    }

    #[test]
    fn cada_canal_guarda_o_proprio_rascunho() {
        let mut caixas = Caixas::default();

        assert_eq!(caixas.trocar("a", escrito("para a"), "b"), escrito(""));
        assert_eq!(
            caixas.trocar("b", escrito("para b"), "a"),
            escrito("para a")
        );
        assert_eq!(
            caixas.trocar("a", escrito("para a"), "b"),
            escrito("para b")
        );
    }

    #[test]
    fn um_envio_por_canal_e_so_o_recibo_pendente_confirma() {
        let mut caixas = Caixas::default();
        assert!(caixas.comecar("a", "r1", "original"));
        assert!(!caixas.comecar("a", "r2", ""));
        assert!(caixas.comecar("b", "r3", ""));

        assert_eq!(caixas.confirmar("a", "outro"), None);
        assert!(caixas.enviando("a"));
        assert_eq!(caixas.confirmar("a", "r1"), Some("original".into()));
        assert_eq!(caixas.confirmar("a", "r1"), None);
        assert!(!caixas.falhar("a", "r1", "tarde demais"));
        assert!(!caixas.enviando("a"));
        assert!(caixas.enviando("b"));
    }

    #[test]
    fn confirmar_fora_da_tela_esvazia_o_rascunho_e_falhar_o_mantem_com_o_erro() {
        let mut caixas = Caixas::default();
        caixas.comecar("a", "r1", "");
        caixas.comecar("b", "r2", "");
        caixas.trocar("a", escrito("vai"), "b");
        caixas.trocar("b", escrito("volta"), "c");

        assert!(caixas.confirmar("a", "r1").is_some());
        assert!(caixas.falhar("b", "r2", "sem rede"));

        assert_eq!(caixas.trocar("c", escrito(""), "a"), escrito(""));
        let devolvido = caixas.trocar("a", escrito(""), "b");
        assert_eq!(devolvido.texto, "volta");
        assert_eq!(devolvido.erro, "sem rede");
    }
}
