use super::Leitura;
use crate::{Dados, Principal};
use astra_nucleo::api::digitando::{sinalizar_escrita, Digitacao};
use astra_nucleo::api::sessao;
use slint::{ComponentHandle, TimerMode};
use std::rc::Rc;
use std::time::{Duration, Instant};

const REENVIO: Duration = Duration::from_secs(3);
const OCIOSIDADE: Duration = Duration::from_secs(3);
const VALIDADE: Duration = Duration::from_secs(8);

struct Escrevendo {
    conversa: String,
    pessoa: String,
    nome: String,
    vez: u64,
}

#[derive(Default)]
pub(super) struct Digitando {
    outros: Vec<Escrevendo>,
    vez: u64,
    anunciada: Option<(String, Instant)>,
    ocioso: Rc<slint::Timer>,
}

impl Digitando {
    pub(super) fn escrevendo(&self, conversa: &str) -> bool {
        self.outros.iter().any(|outro| outro.conversa == conversa)
    }

    pub(super) fn esquecer(&mut self, conversa: &str) {
        self.outros.retain(|outro| outro.conversa != conversa);
    }

    pub(super) fn esquecer_todos(&mut self) {
        self.outros.clear();
    }

    pub(super) fn frase(&self, conversa: &str) -> String {
        let nomes: Vec<&str> = self
            .outros
            .iter()
            .filter(|outro| outro.conversa == conversa)
            .map(|outro| outro.nome.as_str())
            .collect();
        match nomes[..] {
            [] => String::new(),
            [um] => format!("{um} está digitando…"),
            [um, outro] => format!("{um} e {outro} estão digitando…"),
            _ => "várias pessoas estão digitando…".into(),
        }
    }

    pub(super) fn parou(&mut self, conversa: &str, pessoa: &str) -> bool {
        let antes = self.outros.len();
        self.outros
            .retain(|outro| outro.conversa != conversa || outro.pessoa != pessoa);
        self.outros.len() != antes
    }

    fn comecou(&mut self, conversa: &str, pessoa: &str, nome: String) -> u64 {
        self.vez = self.vez.wrapping_add(1);
        let vez = self.vez;
        let conhecido = self
            .outros
            .iter_mut()
            .find(|outro| outro.conversa == conversa && outro.pessoa == pessoa);
        match conhecido {
            Some(outro) => {
                outro.nome = nome;
                outro.vez = vez;
            }
            None => self.outros.push(Escrevendo {
                conversa: conversa.into(),
                pessoa: pessoa.into(),
                nome,
                vez,
            }),
        }
        vez
    }

    fn venceu(&mut self, vez: u64) -> bool {
        let antes = self.outros.len();
        self.outros.retain(|outro| outro.vez != vez);
        self.outros.len() != antes
    }

    fn deve_anunciar(&mut self, conversa: &str, agora: Instant) -> bool {
        let recente = self.anunciada.as_ref().is_some_and(|(onde, quando)| {
            onde == conversa && agora.duration_since(*quando) < REENVIO
        });
        if !recente {
            self.anunciada = Some((conversa.into(), agora));
        }
        !recente
    }
}

impl Leitura {
    pub(super) fn ligar_a_digitacao(self: &Rc<Self>, tela: &Principal) {
        let leitura = self.clone();
        tela.global::<Dados>().on_escreveu(move || {
            leitura.com_a_tela(|leitura, tela| leitura.escrevi(tela));
        });
    }

    fn escrevi(self: &Rc<Self>, tela: &Principal) {
        let conversa = self.canal_na_tela.borrow().clone();
        let texto = tela.global::<Dados>().get_texto_da_caixa();
        if conversa.is_empty() || texto.trim().is_empty() {
            return;
        }
        let direta = self.e_direta(&conversa);
        let ocioso = {
            let mut digitando = self.digitando.borrow_mut();
            if digitando.deve_anunciar(&conversa, Instant::now()) {
                sinalizar_escrita(Some((conversa, direta)));
            }
            digitando.ocioso.clone()
        };
        let leitura = self.clone();
        ocioso.start(TimerMode::SingleShot, OCIOSIDADE, move || {
            leitura.parar_de_escrever();
        });
    }

    pub(super) fn parar_de_escrever(&self) {
        let mut digitando = self.digitando.borrow_mut();
        digitando.ocioso.stop();
        if digitando.anunciada.take().is_some() {
            sinalizar_escrita(None);
        }
    }

    pub(super) fn receber_digitacao(self: &Rc<Self>, tela: &Principal, aviso: Digitacao) {
        if sessao::usuario_atual().is_some_and(|eu| eu.id == aviso.pessoa) {
            return;
        }
        if aviso.escrevendo {
            let nome = self.nome_de_quem_escreve(&aviso);
            let vez =
                self.digitando
                    .borrow_mut()
                    .comecou(&aviso.conversa, &aviso.pessoa, nome);
            let leitura = self.clone();
            slint::Timer::single_shot(VALIDADE, move || {
                if leitura.digitando.borrow_mut().venceu(vez) {
                    leitura.com_a_tela(|leitura, tela| leitura.pintar_digitacao(tela));
                }
            });
        } else if !self
            .digitando
            .borrow_mut()
            .parou(&aviso.conversa, &aviso.pessoa)
        {
            return;
        }
        self.pintar_digitacao(tela);
    }

    pub(super) fn pintar_digitacao(&self, tela: &Principal) {
        self.pintar_linha_de_digitacao(tela);
        self.pintar_diretas(tela);
    }

    pub(super) fn pintar_linha_de_digitacao(&self, tela: &Principal) {
        let conversa = self.canal_na_tela.borrow().clone();
        tela.set_digitando(self.digitando.borrow().frase(&conversa).into());
    }

    fn nome_de_quem_escreve(&self, aviso: &Digitacao) -> String {
        self.diretas
            .borrow()
            .nome_de(&aviso.conversa, &aviso.pessoa)
            .or_else(|| self.nome_conhecido(&aviso.pessoa))
            .filter(|nome| !nome.is_empty())
            .or_else(|| Some(aviso.nome.clone()).filter(|nome| !nome.is_empty()))
            .unwrap_or_else(|| "alguém".into())
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn a_frase_conta_quem_escreve_so_na_conversa_pedida() {
        let mut digitando = Digitando::default();
        assert_eq!(digitando.frase("c0"), "");
        digitando.comecou("c0", "u1", "Ana".into());
        digitando.comecou("c1", "u9", "Fora".into());
        assert_eq!(digitando.frase("c0"), "Ana está digitando…");
        digitando.comecou("c0", "u2", "Bia".into());
        digitando.comecou("c0", "u1", "Ana".into());
        assert_eq!(digitando.frase("c0"), "Ana e Bia estão digitando…");
        digitando.comecou("c0", "u3", "Caio".into());
        assert_eq!(digitando.frase("c0"), "várias pessoas estão digitando…");
        assert!(digitando.parou("c0", "u3"));
        assert!(!digitando.parou("c0", "u3"));
        digitando.esquecer("c0");
        assert!(!digitando.escrevendo("c0"));
        assert!(digitando.escrevendo("c1"));
    }

    #[test]
    fn so_o_ultimo_sinal_de_uma_pessoa_vence() {
        let mut digitando = Digitando::default();
        let primeiro = digitando.comecou("c0", "u1", "Ana".into());
        let segundo = digitando.comecou("c0", "u1", "Ana".into());
        assert!(!digitando.venceu(primeiro));
        assert!(digitando.venceu(segundo));
        assert!(!digitando.escrevendo("c0"));
    }

    #[test]
    fn o_aviso_de_quem_escreve_se_repete_so_depois_do_intervalo_ou_em_outra_conversa() {
        let mut digitando = Digitando::default();
        let inicio = Instant::now();
        assert!(digitando.deve_anunciar("c0", inicio));
        assert!(!digitando.deve_anunciar("c0", inicio + Duration::from_secs(2)));
        assert!(digitando.deve_anunciar("c0", inicio + REENVIO));
        assert!(digitando.deve_anunciar("c1", inicio + REENVIO));
    }
}
