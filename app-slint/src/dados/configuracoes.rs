use super::foto::explicar_foto;
use super::{explicar, Leitura};
use crate::{Configuracoes, FotoDoPerfil, Principal};
use astra_nucleo::api::edicao_do_perfil::{
    gravar_perfil, obter_perfil_editavel, Gravacao, PerfilEditavel, LIMITE_DOS_PRONOMES,
    LIMITE_DO_NOME, LIMITE_DO_SOBRE_MIM,
};
use astra_nucleo::api::sessao::{self, ErroDeAcesso};
use slint::{ComponentHandle, SharedString};
use std::rc::Rc;

impl Leitura {
    pub(super) fn ligar_as_configuracoes(self: &Rc<Self>, tela: &Principal) {
        let configuracoes = tela.global::<Configuracoes>();
        configuracoes.set_limite_do_nome(LIMITE_DO_NOME as i32);
        configuracoes.set_limite_dos_pronomes(LIMITE_DOS_PRONOMES as i32);
        configuracoes.set_limite_do_sobre(LIMITE_DO_SOBRE_MIM as i32);
        configuracoes.on_restam(|texto, limite| restam(&texto, limite));
        configuracoes.on_valido(|nome, pronomes, sobre| valido(&nome, &pronomes, &sobre));
        let leitura = self.clone();
        configuracoes.on_abrir(move || {
            leitura.com_a_tela(|leitura, tela| leitura.abrir_o_perfil_editavel(tela));
        });
        let leitura = self.clone();
        configuracoes.on_salvar(move || {
            leitura.com_a_tela(|leitura, tela| leitura.salvar_o_perfil(tela));
        });
        let leitura = self.clone();
        configuracoes.on_descartar(move || {
            leitura.com_a_tela(|leitura, tela| {
                leitura.avisar_nas_configuracoes(tela, "", false);
                leitura.descartar_a_foto(tela);
                leitura.mostrar_o_perfil_salvo(tela);
            });
        });
    }

    fn abrir_o_perfil_editavel(self: &Rc<Self>, tela: &Principal) {
        let pedido = self.pedido_das_configuracoes.get().wrapping_add(1);
        self.pedido_das_configuracoes.set(pedido);
        let configuracoes = tela.global::<Configuracoes>();
        configuracoes.set_situacao("carregando".into());
        configuracoes.set_salvando(false);
        self.avisar_nas_configuracoes(tela, "", false);
        self.esquecer_a_foto(tela);
        self.buscar(obter_perfil_editavel(), move |leitura, tela, resposta| {
            if leitura.pedido_das_configuracoes.get() != pedido {
                return;
            }
            let configuracoes = tela.global::<Configuracoes>();
            match resposta {
                Ok(perfil) => {
                    leitura.perfil_editavel.replace(Some(perfil));
                    leitura.mostrar_o_perfil_salvo(tela);
                    configuracoes.set_situacao("pronto".into());
                }
                Err(erro) => {
                    leitura.avisar_nas_configuracoes(tela, explicar(&erro), true);
                    configuracoes.set_situacao("erro".into());
                }
            }
        });
    }

    fn salvar_o_perfil(self: &Rc<Self>, tela: &Principal) {
        let configuracoes = tela.global::<Configuracoes>();
        let Some(original) = self.perfil_editavel.borrow().clone() else {
            return;
        };
        let novo = PerfilEditavel {
            nome: configuracoes.get_nome().into(),
            pronomes: configuracoes.get_pronomes().into(),
            sobre_mim: configuracoes.get_sobre().into(),
            ..original.clone()
        };
        if configuracoes.get_salvando() || !valido(&novo.nome, &novo.pronomes, &novo.sobre_mim) {
            return;
        }
        let troca = self
            .foto_pendente
            .borrow()
            .as_ref()
            .map(|pendente| pendente.troca.clone());
        configuracoes.set_salvando(true);
        let foto = tela.global::<FotoDoPerfil>();
        foto.set_gravando(troca.is_some());
        foto.set_erro("".into());
        self.avisar_nas_configuracoes(tela, "", false);
        let pedido = self.pedido_das_configuracoes.get();
        self.buscar(
            async move { Ok(gravar_perfil(original, novo, troca).await) },
            move |leitura, tela, resposta| {
                if resposta.is_ok() {
                    if let Some(usuario) = sessao::usuario_atual() {
                        tela.set_eu(crate::conta::na_tela(&usuario));
                    }
                }
                if leitura.pedido_das_configuracoes.get() != pedido {
                    return;
                }
                tela.global::<Configuracoes>().set_salvando(false);
                tela.global::<FotoDoPerfil>().set_gravando(false);
                match resposta {
                    Ok(gravacao) => leitura.mostrar_a_gravacao(tela, gravacao),
                    Err(erro) => {
                        leitura.avisar_nas_configuracoes(tela, explicar_gravacao(&erro), true);
                    }
                }
            },
        );
    }

    fn mostrar_a_gravacao(&self, tela: &Principal, gravacao: Gravacao) {
        if gravacao.falha_na_foto.is_none() {
            self.foto_pendente.borrow_mut().take();
        }
        self.perfil_editavel.replace(Some(gravacao.no_servidor));
        match gravacao.falha_no_texto {
            Some(erro) => {
                self.mostrar_a_foto(tela);
                self.avisar_nas_configuracoes(tela, explicar_gravacao(&erro), true);
            }
            None => {
                self.mostrar_o_perfil_salvo(tela);
                if gravacao.falha_na_foto.is_none() {
                    self.avisar_nas_configuracoes(tela, "Perfil salvo.", false);
                }
            }
        }
        if let Some(erro) = gravacao.falha_na_foto {
            tela.global::<FotoDoPerfil>()
                .set_erro(explicar_foto(erro).into());
        }
    }

    fn mostrar_o_perfil_salvo(&self, tela: &Principal) {
        let Some(perfil) = self.perfil_editavel.borrow().clone() else {
            return;
        };
        let configuracoes = tela.global::<Configuracoes>();
        let nome = SharedString::from(perfil.nome);
        let pronomes = SharedString::from(perfil.pronomes);
        let sobre = SharedString::from(perfil.sobre_mim);
        configuracoes.set_nome_salvo(nome.clone());
        configuracoes.set_pronomes_salvos(pronomes.clone());
        configuracoes.set_sobre_salvo(sobre.clone());
        configuracoes.set_nome(nome);
        configuracoes.set_pronomes(pronomes);
        configuracoes.set_sobre(sobre);
        self.mostrar_a_foto(tela);
    }

    fn avisar_nas_configuracoes(&self, tela: &Principal, aviso: &str, falhou: bool) {
        let configuracoes = tela.global::<Configuracoes>();
        configuracoes.set_aviso(aviso.into());
        configuracoes.set_falhou(falhou);
    }
}

pub(super) fn explicar_gravacao(erro: &ErroDeAcesso) -> &'static str {
    match erro {
        ErroDeAcesso::SemConexao | ErroDeAcesso::MuitasTentativas => explicar(erro),
        ErroDeAcesso::DadosInvalidos => {
            "O servidor recusou um dos campos. Confira o texto e tente de novo."
        }
        _ => "Não foi possível salvar. Tente de novo em instantes.",
    }
}

fn restam(texto: &str, limite: i32) -> i32 {
    limite.saturating_sub_unsigned(texto.trim().encode_utf16().count() as u32)
}

fn valido(nome: &str, pronomes: &str, sobre: &str) -> bool {
    !nome.trim().is_empty()
        && restam(nome, LIMITE_DO_NOME as i32) >= 0
        && restam(pronomes, LIMITE_DOS_PRONOMES as i32) >= 0
        && restam(sobre, LIMITE_DO_SOBRE_MIM as i32) >= 0
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn conta_como_o_servidor_em_unidades_utf16_e_sem_as_bordas() {
        assert_eq!(restam("", 32), 32);
        assert_eq!(restam("  ela  ", 32), 29);
        assert_eq!(restam("a🌙", 32), 29);
        assert_eq!(restam("abc", 2), -1);
    }

    #[test]
    fn so_salva_com_nome_e_com_todos_os_campos_no_limite() {
        assert!(valido("Ana", "", ""));
        assert!(!valido("   ", "", ""));
        assert!(!valido(&"a".repeat(LIMITE_DO_NOME + 1), "", ""));
        assert!(!valido("Ana", &"a".repeat(LIMITE_DOS_PRONOMES + 1), ""));
        assert!(!valido("Ana", "", &"a".repeat(LIMITE_DO_SOBRE_MIM + 1)));
    }
}
