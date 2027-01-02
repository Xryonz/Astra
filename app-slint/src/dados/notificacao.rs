use super::Leitura;
use crate::Principal;
use astra_nucleo::api::ao_vivo::{MensagemAoVivo, TipoDeAviso};
use astra_nucleo::api::constelacoes::Constelacao;
use astra_nucleo::api::notificacao::{self, Notificacao};
use astra_nucleo::api::sessao;
use slint::winit_030::WinitWindowAccessor;
use slint::ComponentHandle;

impl Leitura {
    pub(super) fn notificar(&self, tela: &Principal, aviso: &MensagemAoVivo) {
        let Some(eu) = sessao::usuario_atual() else {
            return;
        };
        let na_frente = tela.window().is_visible()
            && tela.window().with_winit_window(|janela| janela.has_focus()) == Some(true);
        if eu.id == aviso.mensagem.autor_id || na_frente {
            return;
        }
        let titulo = if aviso.tipo == TipoDeAviso::Atividade {
            titulo_do_canal(
                &self.constelacoes.borrow(),
                &aviso.canal,
                &aviso.mensagem.autor,
            )
        } else {
            (!self.diretas.borrow().silenciada(&aviso.canal)).then(|| aviso.mensagem.autor.clone())
        };
        let Some(titulo) = titulo else {
            return;
        };
        self.motor.spawn(notificacao::notificar(
            eu.id,
            Notificacao {
                conversa: aviso.canal.clone(),
                titulo,
                corpo: aviso.mensagem.conteudo.clone(),
            },
        ));
    }
}

fn titulo_do_canal(constelacoes: &[Constelacao], canal: &str, autor: &str) -> Option<String> {
    constelacoes.iter().find_map(|constelacao| {
        constelacao
            .grupos
            .iter()
            .flat_map(|grupo| &grupo.canais)
            .find(|candidato| candidato.id == canal)
            .map(|achado| format!("{autor} · #{} · {}", achado.nome, constelacao.nome))
    })
}

#[cfg(test)]
mod testes {
    use super::*;
    use astra_nucleo::api::constelacoes::{Canal, GrupoDeCanais};

    #[test]
    fn o_titulo_diz_quem_onde_e_so_existe_para_canal_conhecido() {
        let lista = [Constelacao {
            id: "s1".into(),
            nome: "Órion".into(),
            membros: 2,
            online: 1,
            icone: None,
            convite: None,
            grupos: vec![GrupoDeCanais {
                categoria: None,
                canais: vec![Canal {
                    id: "c1".into(),
                    nome: "geral".into(),
                    voz: false,
                }],
            }],
        }];
        assert_eq!(
            titulo_do_canal(&lista, "c1", "Lia").as_deref(),
            Some("Lia · #geral · Órion")
        );
        assert_eq!(titulo_do_canal(&lista, "c9", "Lia"), None);
    }
}
