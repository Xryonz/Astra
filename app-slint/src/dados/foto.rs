use super::configuracoes::explicar_gravacao;
use super::Leitura;
use crate::anexos;
use crate::conversa::inicial;
use crate::recorte::{self, Enquadramento, Previa, ZOOM_MAXIMO, ZOOM_MINIMO};
use crate::{miniaturas, Acoes, Foco, FotoDoPerfil, Principal};
use astra_nucleo::api::foto_de_perfil::{conferir_foto_de_perfil, ErroDaFoto, TrocaDeFoto};
use astra_nucleo::api::sessao::ErroDeAcesso;
use slint::{ComponentHandle, Image, Model, Rgba8Pixel, SharedPixelBuffer};
use std::rc::Rc;

pub(super) struct Escolhida {
    caminho: String,
    enquadramento: Enquadramento,
    pixels: SharedPixelBuffer<Rgba8Pixel>,
}

pub(super) struct Pendente {
    pub(super) troca: TrocaDeFoto,
    retrato: Image,
}

impl Leitura {
    pub(super) fn ligar_a_foto(self: &Rc<Self>, tela: &Principal) {
        tela.global::<Foco>().on_proximo(|atual, passo, aceitos| {
            proximo_foco(atual, passo, &aceitos.iter().collect::<Vec<_>>())
        });
        let foto = tela.global::<FotoDoPerfil>();
        let leitura = self.clone();
        foto.on_trocar(move || {
            leitura.com_a_tela(|leitura, tela| leitura.escolher_a_foto(tela));
        });
        let leitura = self.clone();
        foto.on_remover(move || {
            leitura.com_a_tela(|leitura, tela| leitura.remover_a_foto(tela));
        });
        let leitura = self.clone();
        foto.on_mover(move |x, y| {
            leitura.com_a_tela(|leitura, tela| {
                leitura.enquadrar(tela, |enquadramento| enquadramento.mover(x, y));
            });
        });
        let leitura = self.clone();
        foto.on_aproximar(move |quanto| {
            leitura.com_a_tela(|leitura, tela| {
                leitura.enquadrar(tela, |enquadramento| enquadramento.aproximar(quanto));
            });
        });
        let leitura = self.clone();
        foto.on_confirmar(move || {
            leitura.com_a_tela(|leitura, tela| leitura.aplicar_o_recorte(tela));
        });
        let leitura = self.clone();
        foto.on_cancelar(move || {
            leitura.com_a_tela(|leitura, tela| leitura.fechar_o_recorte(tela));
        });
    }

    pub(super) fn esquecer_a_foto(&self, tela: &Principal) {
        self.fechar_o_recorte(tela);
        self.foto_pendente.borrow_mut().take();
        let foto = tela.global::<FotoDoPerfil>();
        foto.set_pendente(false);
        foto.set_nova(Image::default());
        foto.set_ocupada(false);
        foto.set_gravando(false);
        foto.set_erro("".into());
    }

    pub(super) fn mostrar_a_foto(&self, tela: &Principal) {
        let Some(perfil) = self.perfil_editavel.borrow().clone() else {
            return;
        };
        let pendente = self.foto_pendente.borrow();
        let foto = tela.global::<FotoDoPerfil>();
        foto.set_inicial(inicial(&perfil.nome).into());
        foto.set_pendente(pendente.is_some());
        match pendente.as_ref() {
            Some(pendente) => {
                foto.set_foto("".into());
                foto.set_nova(pendente.retrato.clone());
            }
            None => {
                foto.set_foto(perfil.avatar.unwrap_or_default().into());
                foto.set_nova(Image::default());
            }
        }
    }

    fn escolher_a_foto(self: &Rc<Self>, tela: &Principal) {
        let foto = tela.global::<FotoDoPerfil>();
        if foto.get_ocupada() {
            return;
        }
        foto.set_ocupada(true);
        foto.set_erro("".into());
        let pedido = self.pedido_das_configuracoes.get();
        let janela = tela.window().window_handle();
        let leitura = self.clone();
        let _ = slint::spawn_local(async move {
            let escolhido = rfd::AsyncFileDialog::new()
                .set_title("Escolher a foto")
                .add_filter("Imagens", &["jpg", "jpeg", "png", "gif", "webp"])
                .set_parent(&janela)
                .pick_file()
                .await;
            let falhou = anexos::seletor_falhou();
            let caminho = escolhido.map(|arquivo| arquivo.path().to_string_lossy().into_owned());
            leitura.com_a_tela(|leitura, tela| {
                leitura.preparar_a_foto(tela, pedido, caminho, falhou);
            });
        });
    }

    fn preparar_a_foto(
        self: &Rc<Self>,
        tela: &Principal,
        pedido: u32,
        caminho: Option<String>,
        falhou: bool,
    ) {
        if self.pedido_das_configuracoes.get() != pedido {
            return;
        }
        let foto = tela.global::<FotoDoPerfil>();
        let Some(caminho) = caminho else {
            foto.set_ocupada(false);
            if falhou {
                foto.set_erro("Não foi possível abrir o seletor de arquivos.".into());
            }
            return;
        };
        self.buscar(
            async move { Ok(preparar(caminho).await) },
            move |leitura, tela, resposta| {
                if leitura.pedido_das_configuracoes.get() != pedido {
                    return;
                }
                tela.global::<FotoDoPerfil>().set_ocupada(false);
                if tela.global::<Acoes>().get_camada() != "configuracoes" {
                    return;
                }
                match sem_falha_de_tarefa(resposta) {
                    Ok((caminho, previa)) => leitura.abrir_o_recorte(tela, caminho, previa),
                    Err(erro) => tela
                        .global::<FotoDoPerfil>()
                        .set_erro(explicar_foto(erro).into()),
                }
            },
        );
    }

    fn abrir_o_recorte(&self, tela: &Principal, caminho: String, previa: Previa) {
        let foto = tela.global::<FotoDoPerfil>();
        let Some(enquadramento) = Enquadramento::novo(previa.largura, previa.altura) else {
            foto.set_erro(explicar_foto(ErroDaFoto::ImagemRecusada).into());
            return;
        };
        foto.set_previa(Image::from_rgba8(previa.pixels.clone()));
        self.foto_escolhida.replace(Some(Escolhida {
            caminho,
            enquadramento,
            pixels: previa.pixels,
        }));
        self.enquadrar(tela, |_| {});
        foto.set_aberto(true);
    }

    fn enquadrar(&self, tela: &Principal, mudar: impl FnOnce(&mut Enquadramento)) {
        let mut escolhida = self.foto_escolhida.borrow_mut();
        let Some(escolhida) = escolhida.as_mut() else {
            return;
        };
        mudar(&mut escolhida.enquadramento);
        let quadro = escolhida.enquadramento.quadro();
        let zoom = escolhida.enquadramento.zoom();
        let foto = tela.global::<FotoDoPerfil>();
        foto.set_quadro_x(quadro.x);
        foto.set_quadro_y(quadro.y);
        foto.set_quadro_largura(quadro.largura);
        foto.set_quadro_altura(quadro.altura);
        foto.set_porcento((zoom * 100.0).round() as i32);
        foto.set_pode_afastar(zoom > ZOOM_MINIMO);
        foto.set_pode_aproximar(zoom < ZOOM_MAXIMO);
    }

    fn fechar_o_recorte(&self, tela: &Principal) {
        self.foto_escolhida.borrow_mut().take();
        let foto = tela.global::<FotoDoPerfil>();
        foto.set_aberto(false);
        foto.set_previa(Image::default());
    }

    fn aplicar_o_recorte(&self, tela: &Principal) {
        let Some(escolhida) = self.foto_escolhida.borrow_mut().take() else {
            return;
        };
        let vista = escolhida.enquadramento.recorte();
        self.fechar_o_recorte(tela);
        let Some(retrato) = miniaturas::retrato_do_recorte(&escolhida.pixels, vista) else {
            tela.global::<FotoDoPerfil>()
                .set_erro(explicar_foto(ErroDaFoto::ImagemRecusada).into());
            return;
        };
        self.foto_pendente.replace(Some(Pendente {
            troca: TrocaDeFoto::Nova {
                caminho: escolhida.caminho,
                vista,
            },
            retrato: Image::from_rgba8(retrato),
        }));
        self.mostrar_a_foto(tela);
    }

    fn remover_a_foto(&self, tela: &Principal) {
        let foto = tela.global::<FotoDoPerfil>();
        if foto.get_ocupada() {
            return;
        }
        let ha_foto_no_servidor = self
            .perfil_editavel
            .borrow()
            .as_ref()
            .is_some_and(|perfil| perfil.avatar.is_some());
        self.foto_pendente
            .replace(ha_foto_no_servidor.then(|| Pendente {
                troca: TrocaDeFoto::Remover,
                retrato: Image::default(),
            }));
        foto.set_erro("".into());
        self.mostrar_a_foto(tela);
    }

    pub(super) fn descartar_a_foto(&self, tela: &Principal) {
        self.foto_pendente.borrow_mut().take();
        tela.global::<FotoDoPerfil>().set_erro("".into());
        self.mostrar_a_foto(tela);
    }
}

async fn preparar(caminho: String) -> Result<(String, Previa), ErroDaFoto> {
    conferir_foto_de_perfil(caminho.clone()).await?;
    tokio::task::spawn_blocking(move || {
        let bytes = std::fs::read(&caminho).map_err(|_| ErroDaFoto::ArquivoIndisponivel)?;
        let previa = recorte::previa(&bytes).ok_or(ErroDaFoto::ImagemRecusada)?;
        Ok((caminho, previa))
    })
    .await
    .unwrap_or(Err(ErroDaFoto::ImagemRecusada))
}

fn sem_falha_de_tarefa<T>(
    resposta: Result<Result<T, ErroDaFoto>, ErroDeAcesso>,
) -> Result<T, ErroDaFoto> {
    resposta.unwrap_or(Err(ErroDaFoto::Servidor))
}

pub(super) fn explicar_foto(erro: ErroDaFoto) -> &'static str {
    match erro {
        ErroDaFoto::ArquivoGrande => {
            "A imagem é grande ou longa demais. Escolha um arquivo de até 9 MB ou uma animação mais curta."
        }
        ErroDaFoto::FormatoNaoSuportado => {
            "Esse arquivo não é uma imagem compatível. Use JPEG, PNG, GIF ou WebP."
        }
        ErroDaFoto::ImagemRecusada => "Não foi possível ler essa imagem. Escolha outro arquivo.",
        ErroDaFoto::ArquivoIndisponivel => {
            "Não foi possível abrir o arquivo. Confira se ele ainda existe e tente de novo."
        }
        ErroDaFoto::DadosInvalidos => {
            "O enquadramento ficou fora da imagem. Escolha a foto de novo."
        }
        ErroDaFoto::SemConexao => explicar_gravacao(&ErroDeAcesso::SemConexao),
        ErroDaFoto::MuitasTentativas => explicar_gravacao(&ErroDeAcesso::MuitasTentativas),
        ErroDaFoto::Credenciais | ErroDaFoto::Servidor | ErroDaFoto::Recusado => {
            explicar_gravacao(&ErroDeAcesso::Servidor)
        }
    }
}

fn proximo_foco(atual: i32, passo: i32, aceitos: &[bool]) -> i32 {
    let total = aceitos.len() as i32;
    let partida = match atual {
        0.. => atual,
        _ if passo > 0 => -1,
        _ => total,
    };
    (1..=total)
        .map(|vez| (partida + passo * vez).rem_euclid(total))
        .find(|&posicao| aceitos[posicao as usize])
        .unwrap_or(-1)
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn o_tab_pula_o_que_esta_desligado_e_da_a_volta() {
        let aceitos = [true, false, true, true, false];
        assert_eq!(proximo_foco(0, 1, &aceitos), 2);
        assert_eq!(proximo_foco(3, 1, &aceitos), 0);
        assert_eq!(proximo_foco(0, -1, &aceitos), 3);
        assert_eq!(proximo_foco(2, -1, &aceitos), 0);
    }

    #[test]
    fn sem_foco_o_tab_comeca_pela_ponta_do_sentido() {
        let aceitos = [false, true, true, false];
        assert_eq!(proximo_foco(-1, 1, &aceitos), 1);
        assert_eq!(proximo_foco(-1, -1, &aceitos), 2);
        assert_eq!(proximo_foco(-1, 1, &[false, false]), -1);
    }
}
