use super::Leitura;
use crate::anexos::{self, Anexo};
use crate::{Acoes, Dados, Principal};
use astra_nucleo::api::ao_vivo::{
    acompanhar_canal, acompanhar_sussurro, MensagemAoVivo, TipoDeAviso,
};
use astra_nucleo::api::envio_de_anexos::{
    enviar_mensagem_com_anexos, enviar_no_sussurro_com_anexos, EventoDoEnvio, MotivoDaFalha,
};
use astra_nucleo::api::sessao::ErroDeAcesso;
use astra_nucleo::api::{mensagens, sussurros};
use slint::ComponentHandle;
use std::collections::HashMap;
use std::future::Future;
use std::rc::Rc;
use std::sync::{Arc, OnceLock};

#[derive(Debug, Default, PartialEq)]
pub struct Rascunho {
    pub texto: String,
    pub responde_a: String,
    pub autor_citado: String,
    pub erro: String,
    pub anexos: Vec<Anexo>,
}

struct Envio {
    recibo: String,
    responde_a: String,
    anexos: Vec<String>,
}

pub struct Confirmado {
    pub responde_a: String,
    pub anexos: Vec<String>,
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

    pub fn comecar(
        &mut self,
        canal: &str,
        recibo: &str,
        responde_a: &str,
        anexos: Vec<String>,
    ) -> bool {
        if self.enviando(canal) {
            return false;
        }
        let envio = Envio {
            recibo: recibo.into(),
            responde_a: responde_a.into(),
            anexos,
        };
        self.em_envio.insert(canal.into(), envio);
        true
    }

    pub fn confirmar(&mut self, canal: &str, recibo: &str) -> Option<Confirmado> {
        let envio = self.terminar(canal, recibo)?;
        self.rascunhos.remove(canal);
        Some(Confirmado {
            responde_a: envio.responde_a,
            anexos: envio.anexos,
        })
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

    pub fn anotar_erro(&mut self, canal: &str, erro: &str) {
        self.rascunhos.entry(canal.into()).or_default().erro = erro.into();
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
        self.parar_de_escrever();
        if !self.e_direta(&anterior) {
            self.digitando.borrow_mut().esquecer(&anterior);
        }
        let dados = tela.global::<Dados>();
        let acoes = tela.global::<Acoes>();
        let atual = Rascunho {
            texto: dados.get_texto_da_caixa().into(),
            responde_a: acoes.get_respondendo().into(),
            autor_citado: acoes.get_respondendo_a().into(),
            erro: dados.get_erro_do_envio().into(),
            anexos: self.pendentes.take(),
        };
        let proximo = self.caixas.borrow_mut().trocar(&anterior, atual, canal);
        *self.pendentes.borrow_mut() = proximo.anexos;
        anexos::mostrar(tela, &self.pendentes.borrow(), None);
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
        self.pintar_linha_de_digitacao(tela);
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
        let escolhidos = self.pendentes.borrow().clone();
        if canal.is_empty() || (texto.is_empty() && escolhidos.is_empty()) {
            return;
        }
        let responde_a = tela.global::<Acoes>().get_respondendo().to_string();
        let recibo = mensagens::novo_recibo();
        if !self
            .caixas
            .borrow_mut()
            .comecar(&canal, &recibo, &responde_a, chaves(&escolhidos))
        {
            return;
        }
        self.parar_de_escrever();
        let dados = tela.global::<Dados>();
        dados.set_enviando(true);
        dados.set_erro_do_envio(Default::default());
        let direta = self.e_direta(&canal);
        let (alvo, marca) = (canal.clone(), Some(recibo.clone()));
        let responde_a = (!responde_a.is_empty()).then_some(responde_a);
        let pedido = async move {
            let resposta = if !escolhidos.is_empty() {
                subir_e_enviar(direta, alvo, texto, responde_a, &escolhidos, marca).await
            } else if direta {
                sussurros::enviar_no_sussurro(alvo, texto, responde_a, marca)
                    .await
                    .map_err(|erro| explicar_envio(&erro).into())
            } else {
                mensagens::enviar_mensagem(alvo, texto, responde_a, marca)
                    .await
                    .map_err(|erro| explicar_envio(&erro).into())
            };
            Ok(resposta)
        };
        self.buscar(pedido, move |leitura, tela, resposta| {
            match resposta.unwrap_or_else(|erro| Err(explicar_envio(&erro).into())) {
                Ok(mensagem) => {
                    leitura.confirmar_envio(tela, &canal, &recibo);
                    let aviso = MensagemAoVivo {
                        canal,
                        tipo: TipoDeAviso::Nova,
                        mensagem,
                    };
                    leitura.receber(tela, aviso);
                }
                Err(recado) => leitura.falhar_envio(tela, &canal, &recibo, &recado),
            }
        });
    }

    pub(super) fn confirmar_envio(&self, tela: &Principal, canal: &str, recibo: &str) {
        let Some(confirmado) = self.caixas.borrow_mut().confirmar(canal, recibo) else {
            return;
        };
        if *self.canal_na_tela.borrow() != canal {
            return;
        }
        let acoes = tela.global::<Acoes>();
        if acoes.get_respondendo() == confirmado.responde_a.as_str() {
            acoes.set_respondendo(Default::default());
        }
        self.pendentes
            .borrow_mut()
            .retain(|anexo| !confirmado.anexos.contains(&anexo.chave));
        anexos::mostrar(tela, &self.pendentes.borrow(), None);
        let dados = tela.global::<Dados>();
        dados.set_texto_da_caixa(Default::default());
        dados.set_erro_do_envio(Default::default());
        dados.set_enviando(false);
    }

    fn falhar_envio(&self, tela: &Principal, canal: &str, recibo: &str, recado: &str) {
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

    pub(super) fn enviar_so_anexo<P>(
        self: &Rc<Self>,
        tela: &Principal,
        canal: String,
        pedir: impl FnOnce(Option<String>) -> P,
    ) where
        P: Future<Output = Result<mensagens::Mensagem, ErroDeAcesso>> + Send + 'static,
    {
        let citada = tela.global::<Acoes>().get_respondendo().to_string();
        let responde_a = (!citada.is_empty()).then(|| citada.clone());
        tela.global::<Dados>().set_erro_do_envio(Default::default());
        self.buscar(pedir(responde_a), move |leitura, tela, resposta| {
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
}

fn chaves(anexos: &[Anexo]) -> Vec<String> {
    anexos.iter().map(|anexo| anexo.chave.clone()).collect()
}

async fn subir_e_enviar(
    direta: bool,
    alvo: String,
    texto: String,
    responde_a: Option<String>,
    escolhidos: &[Anexo],
    recibo: Option<String>,
) -> Result<mensagens::Mensagem, String> {
    let arquivos = escolhidos.iter().map(Anexo::arquivo).collect();
    let desfecho = Arc::new(OnceLock::new());
    let guardar = desfecho.clone();
    let avisar = move |evento: EventoDoEnvio| {
        if let Some(mensagem) = evento.enviada {
            let _ = guardar.set(Ok(mensagem));
        } else if let Some(motivo) = evento.falha {
            let _ = guardar.set(Err((motivo, evento.indice as usize)));
        }
    };
    if direta {
        enviar_no_sussurro_com_anexos(alvo, texto, responde_a, arquivos, recibo, avisar).await;
    } else {
        enviar_mensagem_com_anexos(alvo, texto, responde_a, arquivos, recibo, avisar).await;
    }
    let resposta = desfecho.get().cloned();
    resposta
        .unwrap_or(Err((MotivoDaFalha::Servidor, 0)))
        .map_err(|(motivo, indice)| {
            let nome = escolhidos
                .get(indice)
                .map_or("O arquivo", |anexo| &anexo.nome);
            explicar_anexo(&motivo, nome)
        })
}

fn explicar_anexo(motivo: &MotivoDaFalha, nome: &str) -> String {
    let erro = match motivo {
        MotivoDaFalha::ArquivoIndisponivel => {
            return format!("{nome} não está mais disponível. Remova o arquivo e envie de novo.")
        }
        MotivoDaFalha::ArquivoGrande => return format!("{nome} passa de 25 MB."),
        MotivoDaFalha::TipoNaoPermitido => return format!("Tipo não suportado: {nome}"),
        MotivoDaFalha::SemConexao => ErroDeAcesso::SemConexao,
        MotivoDaFalha::MuitasTentativas => ErroDeAcesso::MuitasTentativas,
        _ => ErroDeAcesso::Servidor,
    };
    explicar_envio(&erro).into()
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
        assert!(caixas.comecar("a", "r1", "original", vec!["anexo-1".into()]));
        assert!(!caixas.comecar("a", "r2", "", Vec::new()));
        assert!(caixas.comecar("b", "r3", "", Vec::new()));

        assert!(caixas.confirmar("a", "outro").is_none());
        assert!(caixas.enviando("a"));
        let confirmado = caixas.confirmar("a", "r1").unwrap();
        assert_eq!(confirmado.responde_a, "original");
        assert_eq!(confirmado.anexos, ["anexo-1"]);
        assert!(caixas.confirmar("a", "r1").is_none());
        assert!(!caixas.falhar("a", "r1", "tarde demais"));
        assert!(!caixas.enviando("a"));
        assert!(caixas.enviando("b"));
    }

    #[test]
    fn confirmar_fora_da_tela_esvazia_o_rascunho_e_falhar_o_mantem_com_o_erro() {
        let mut caixas = Caixas::default();
        caixas.comecar("a", "r1", "", Vec::new());
        caixas.comecar("b", "r2", "", Vec::new());
        caixas.trocar("a", escrito("vai"), "b");
        let arquivo = std::env::temp_dir().join(format!("astra-envio-{}.txt", std::process::id()));
        std::fs::write(&arquivo, "nota").unwrap();
        let mut com_arquivo = escrito("volta");
        anexos::juntar(&mut com_arquivo.anexos, vec![arquivo.clone()]);
        let guardados = chaves(&com_arquivo.anexos);
        caixas.trocar("b", com_arquivo, "c");

        assert!(caixas.confirmar("a", "r1").is_some());
        assert!(caixas.falhar("b", "r2", "sem rede"));

        assert_eq!(caixas.trocar("c", escrito(""), "a"), escrito(""));
        let devolvido = caixas.trocar("a", escrito(""), "b");
        assert_eq!(devolvido.texto, "volta");
        assert_eq!(devolvido.erro, "sem rede");
        assert_eq!(chaves(&devolvido.anexos), guardados);
        assert_eq!(guardados.len(), 1);
        std::fs::remove_file(arquivo).unwrap();
    }
}
