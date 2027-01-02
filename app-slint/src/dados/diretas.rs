use super::{explicar, Leitura};
use crate::canais::espelhar;
use crate::conversa::inicial;
use crate::{Acoes, Dados, Direta, Principal, Voz};
use astra_nucleo::api::ao_vivo::{MensagemAoVivo, TipoDeAviso};
use astra_nucleo::api::digitando::acompanhar_sussurros;
use astra_nucleo::api::perfil_ao_vivo::PerfilAoVivo;
use astra_nucleo::api::sessao::{self, ErroDeAcesso};
use astra_nucleo::api::sussurros::{
    self, aplicar_perfil_nos_sussurros, receber_nos_sussurros, Sussurro,
};
use slint::{ComponentHandle, ModelRc, VecModel};
use std::rc::Rc;

#[derive(Default)]
pub struct Diretas {
    lista: Vec<Sussurro>,
    carregadas: bool,
    ultima: String,
    pedido: u32,
    modelo: Rc<VecModel<Direta>>,
}

impl Diretas {
    pub fn modelo(&self) -> ModelRc<Direta> {
        ModelRc::from(self.modelo.clone())
    }

    pub fn carregadas(&self) -> bool {
        self.carregadas
    }

    pub fn silenciada(&self, id: &str) -> bool {
        self.lista
            .iter()
            .any(|sussurro| sussurro.id == id && sussurro.silenciado)
    }

    pub fn esquecer(&mut self) {
        self.lista.clear();
        self.carregadas = false;
        self.ultima.clear();
        self.pedido = self.pedido.wrapping_add(1);
        self.modelo.set_vec(Vec::new());
    }

    pub fn marcar_lida(&mut self, id: &str) {
        if let Some(sussurro) = self.lista.iter_mut().find(|sussurro| sussurro.id == id) {
            sussurro.nao_lido = false;
        }
    }

    pub fn mudar_presenca(&mut self, pessoa: &str, online: bool) {
        for sussurro in &mut self.lista {
            if sussurro.pessoa.as_deref() == Some(pessoa) {
                sussurro.online = online;
            }
        }
    }

    pub fn mudar_perfil(&mut self, perfil: PerfilAoVivo) {
        self.lista = aplicar_perfil_nos_sussurros(std::mem::take(&mut self.lista), perfil);
    }

    pub fn e_com(&self, id: &str, pessoa: &str) -> bool {
        self.achar(id)
            .is_some_and(|sussurro| sussurro.pessoa.as_deref() == Some(pessoa))
    }

    pub fn nome_de(&self, id: &str, pessoa: &str) -> Option<String> {
        self.achar(id)
            .filter(|sussurro| sussurro.pessoa.as_deref() == Some(pessoa))
            .map(|sussurro| sussurro.com.clone())
    }

    fn substituir(&mut self, mut lista: Vec<Sussurro>, aberta: &str) {
        if !lista.iter().any(|sussurro| sussurro.id == aberta) {
            if let Some(atual) = self.achar(aberta) {
                lista.insert(0, atual.clone());
            }
        }
        self.lista = lista;
        self.carregadas = true;
        self.marcar_lida(aberta);
    }

    fn incluir(&mut self, novo: Sussurro) {
        if self.achar(&novo.id).is_none() {
            self.lista.insert(0, novo);
        }
    }

    fn achar(&self, id: &str) -> Option<&Sussurro> {
        self.lista.iter().find(|sussurro| sussurro.id == id)
    }

    fn primeira_a_abrir(&self) -> Option<String> {
        self.achar(&self.ultima)
            .or_else(|| self.lista.first())
            .map(|sussurro| sussurro.id.clone())
    }

    fn ha_novas(&self, aberta: &str) -> bool {
        self.lista
            .iter()
            .any(|sussurro| sussurro.nao_lido && sussurro.id != aberta)
    }

    fn linhas(&self, escrevendo: impl Fn(&str) -> bool) -> Vec<Direta> {
        self.lista
            .iter()
            .map(|sussurro| Direta {
                digitando: escrevendo(&sussurro.id),
                id: sussurro.id.as_str().into(),
                nome: sussurro.com.as_str().into(),
                inicial: inicial(&sussurro.com).into(),
                foto: sussurro.avatar.as_deref().unwrap_or_default().into(),
                previa: sussurro.previa.as_str().into(),
                nao_lida: sussurro.nao_lido,
                online: sussurro.online,
            })
            .collect()
    }
}

impl Leitura {
    pub(super) fn carregar_diretas(self: &Rc<Self>) {
        let pedido = {
            let mut diretas = self.diretas.borrow_mut();
            diretas.pedido = diretas.pedido.wrapping_add(1);
            diretas.pedido
        };
        self.buscar(
            sussurros::listar_sussurros(),
            move |leitura, tela, resposta| {
                if leitura.diretas.borrow().pedido != pedido {
                    return;
                }
                let dados = tela.global::<Dados>();
                let aberta = leitura.canal_na_tela.borrow().clone();
                let esperando = dados.get_nas_diretas() && aberta.is_empty();
                match resposta {
                    Ok(lista) => {
                        leitura.diretas.borrow_mut().substituir(lista, &aberta);
                        leitura.pintar_diretas(tela);
                        if esperando {
                            leitura.abrir_direta_inicial(tela);
                        }
                    }
                    Err(erro) if esperando => {
                        dados.set_erro(explicar(&erro).into());
                        dados.set_conversa("erro".into());
                    }
                    Err(_) => {}
                }
            },
        );
    }

    pub(super) fn pintar_diretas(&self, tela: &Principal) {
        let aberta = self.canal_na_tela.borrow().clone();
        let diretas = self.diretas.borrow();
        let digitando = self.digitando.borrow();
        espelhar(
            &diretas.modelo,
            diretas.linhas(|id| digitando.escrevendo(id)),
        );
        acompanhar_sussurros(
            diretas
                .lista
                .iter()
                .map(|sussurro| sussurro.id.clone())
                .collect(),
        );
        tela.global::<Dados>()
            .set_diretas_novas(diretas.ha_novas(&aberta));
    }

    pub(super) fn abrir_diretas(self: &Rc<Self>, tela: &Principal) {
        if tela.global::<Dados>().get_nas_diretas() {
            return;
        }
        self.entrar_nas_diretas(tela);
        if self.diretas.borrow().carregadas() {
            self.abrir_direta_inicial(tela);
        } else {
            self.carregar_diretas();
        }
    }

    fn entrar_nas_diretas(&self, tela: &Principal) {
        let dados = tela.global::<Dados>();
        dados.set_nas_diretas(true);
        dados.set_recusado(Default::default());
        self.pedido_da_constelacao
            .set(self.pedido_da_constelacao.get().wrapping_add(1));
        self.definir_moderacao(tela, false);
        tela.global::<Voz>().set_palco(Default::default());
        tela.global::<Acoes>().set_camada(Default::default());
        self.largar_conversa(tela, "carregando-diretas");
    }

    fn abrir_direta_inicial(self: &Rc<Self>, tela: &Principal) {
        let primeira = self.diretas.borrow().primeira_a_abrir();
        match primeira {
            Some(id) => self.abrir_direta(tela, &id),
            None => self.largar_conversa(tela, "sem-diretas"),
        }
    }

    pub(super) fn abrir_direta(self: &Rc<Self>, tela: &Principal, id: &str) {
        let Some(nome) = self
            .diretas
            .borrow()
            .achar(id)
            .map(|sussurro| sussurro.com.clone())
        else {
            return;
        };
        self.diretas.borrow_mut().ultima = id.into();
        let acoes = tela.global::<Acoes>();
        acoes.set_camada(Default::default());
        acoes.set_editando(Default::default());
        tela.set_titulo(nome.into());
        tela.set_canal(id.into());
        acoes.set_pedir_caixa(acoes.get_pedir_caixa().wrapping_add(1));
        self.carregar_canal(tela, id);
        self.pintar_diretas(tela);
    }

    pub(super) fn conversar(self: &Rc<Self>, tela: &Principal, pessoa: String) {
        let online = self.estrelas.borrow().esta_online(&pessoa);
        tela.global::<Dados>().set_recusado(Default::default());
        let pedido = self.pedido_da_constelacao.get();
        self.buscar(
            sussurros::abrir_sussurro(pessoa.clone()),
            move |leitura, tela, resposta| {
                if leitura.pedido_da_constelacao.get() != pedido {
                    return;
                }
                match resposta {
                    Ok(aberta) => {
                        let id = aberta.id.clone();
                        leitura
                            .diretas
                            .borrow_mut()
                            .incluir(Sussurro { online, ..aberta });
                        tela.global::<Acoes>().invoke_perfil_virou_conversa();
                        leitura.entrar_nas_diretas(tela);
                        leitura.abrir_direta(tela, &id);
                        if !leitura.diretas.borrow().carregadas() {
                            leitura.carregar_diretas();
                        }
                    }
                    Err(erro) => {
                        let dados = tela.global::<Dados>();
                        dados.set_recusa(
                            match erro {
                                ErroDeAcesso::Recusado => {
                                    "Não é possível conversar com essa pessoa."
                                }
                                outro => explicar(&outro),
                            }
                            .into(),
                        );
                        dados.set_recusado(pessoa.into());
                    }
                }
            },
        );
    }

    pub(super) fn receber_direta(self: &Rc<Self>, tela: &Principal, aviso: &MensagemAoVivo) {
        match aviso.tipo {
            TipoDeAviso::Nova => {
                let aberta = *self.canal_na_tela.borrow() == aviso.canal;
                let id = &aviso.mensagem.id;
                if aberta && self.conversa.borrow().mensagem(id).is_some() {
                    return;
                }
                let minha = sessao::usuario_atual()
                    .is_some_and(|usuario| usuario.id == aviso.mensagem.autor_id);
                let vista = aberta && tela.window().is_visible();
                let conhecida = receber_nos_sussurros(
                    &mut self.diretas.borrow_mut().lista,
                    &aviso.canal,
                    &aviso.mensagem,
                    !vista && !minha,
                );
                if conhecida {
                    self.pintar_diretas(tela);
                } else {
                    self.carregar_diretas();
                }
                if vista && !minha {
                    self.marcar_lida(&aviso.canal);
                }
            }
            TipoDeAviso::Apagada => self.carregar_diretas(),
            _ => {}
        }
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    fn sussurro(id: &str, nao_lido: bool) -> Sussurro {
        Sussurro {
            id: id.into(),
            com: id.into(),
            nao_lido,
            ..Sussurro::default()
        }
    }

    fn ids(diretas: &Diretas) -> Vec<&str> {
        diretas.lista.iter().map(|s| s.id.as_str()).collect()
    }

    #[test]
    fn abre_a_ultima_vista_e_na_falta_dela_a_mais_recente() {
        let mut diretas = Diretas::default();
        assert_eq!(diretas.primeira_a_abrir(), None);
        diretas.substituir(vec![sussurro("d1", false), sussurro("d2", false)], "");
        assert_eq!(diretas.primeira_a_abrir(), Some("d1".into()));
        diretas.ultima = "d2".into();
        assert_eq!(diretas.primeira_a_abrir(), Some("d2".into()));
        diretas.ultima = "fechada".into();
        assert_eq!(diretas.primeira_a_abrir(), Some("d1".into()));
    }

    #[test]
    fn a_recarga_nao_tira_da_lista_a_conversa_aberta() {
        let mut diretas = Diretas::default();
        diretas.incluir(sussurro("nova", false));
        diretas.substituir(vec![sussurro("d1", false)], "nova");
        assert_eq!(ids(&diretas), ["nova", "d1"]);
        diretas.substituir(vec![sussurro("d1", false)], "");
        assert_eq!(ids(&diretas), ["d1"]);
        diretas.incluir(sussurro("d1", true));
        assert_eq!(ids(&diretas), ["d1"]);
    }

    #[test]
    fn a_conversa_aberta_nao_acende_o_trilho() {
        let mut diretas = Diretas::default();
        diretas.substituir(vec![sussurro("d1", true), sussurro("d2", false)], "");
        assert!(diretas.ha_novas("d2"));
        assert!(!diretas.ha_novas("d1"));
        diretas.marcar_lida("d1");
        assert!(!diretas.ha_novas(""));
        diretas.substituir(vec![sussurro("d1", true)], "d1");
        assert!(!diretas.ha_novas(""));
    }
}
