use super::{Leitura, MESES};
use crate::conversa::inicial;
use crate::miniaturas;
use crate::{Acoes, Dados, FichaDePerfil, Perfil, Principal};
use astra_nucleo::api::perfil::{obter_perfil, EstadoDePresenca, PerfilDaPessoa};
use astra_nucleo::api::sessao::ErroDeAcesso;
use chrono::{DateTime, Datelike, Local, TimeZone};
use slint::{Color, ComponentHandle, Image, ModelRc, SharedString, VecModel};
use std::rc::Rc;

impl Leitura {
    pub(super) fn ligar_o_perfil(self: &Rc<Self>, tela: &Principal) {
        let leitura = self.clone();
        tela.global::<Perfil>().on_pedir(move |pessoa| {
            leitura.com_a_tela(|leitura, _| leitura.ver_perfil(pessoa.into()));
        });
    }

    fn ver_perfil(self: &Rc<Self>, pessoa: String) {
        let pedido = self.pedido_do_perfil.get().wrapping_add(1);
        self.pedido_do_perfil.set(pedido);
        self.buscar(
            obter_perfil(pessoa.clone()),
            move |leitura, tela, resposta| {
                if !leitura.ainda_no_perfil(tela, pedido) {
                    return;
                }
                let perfil = tela.global::<Perfil>();
                let Ok(da_api) = resposta else {
                    perfil.set_situacao("erro".into());
                    return;
                };
                let cargos = if tela.global::<Dados>().get_nas_diretas() {
                    Vec::new()
                } else {
                    leitura.estrelas.borrow().cargos_de(&pessoa)
                };
                perfil.set_ficha(completar(perfil.get_ficha(), &da_api, cargos, &Local));
                perfil.set_situacao("pronto".into());
                if let Some(banner) = da_api.banner {
                    leitura.trazer_capa(pedido, banner.url);
                }
            },
        );
    }

    fn trazer_capa(self: &Rc<Self>, pedido: u32, endereco: String) {
        let motor = self.motor.clone();
        self.buscar(
            async move {
                motor
                    .spawn_blocking(move || miniaturas::capa(endereco))
                    .await
                    .ok()
                    .flatten()
                    .ok_or(ErroDeAcesso::Servidor)
            },
            move |leitura, tela, resposta| {
                if let Ok(pixels) = resposta {
                    if leitura.ainda_no_perfil(tela, pedido) {
                        tela.global::<Perfil>().set_capa(Image::from_rgba8(pixels));
                    }
                }
            },
        );
    }

    fn ainda_no_perfil(&self, tela: &Principal, pedido: u32) -> bool {
        self.pedido_do_perfil.get() == pedido && tela.global::<Acoes>().get_camada() == "perfil"
    }
}

fn completar<Z: TimeZone>(
    ficha: FichaDePerfil,
    perfil: &PerfilDaPessoa,
    cargos: Vec<String>,
    zona: &Z,
) -> FichaDePerfil {
    let arroba: Vec<String> = std::iter::once(format!("@{}", perfil.usuario))
        .chain(perfil.pronomes.clone())
        .collect();
    let recado: Vec<&str> = [&perfil.emoji_do_recado, &perfil.recado]
        .into_iter()
        .filter_map(Option::as_deref)
        .collect();
    let cargos: Vec<SharedString> = cargos.into_iter().map(SharedString::from).collect();
    let cor = perfil.cor.as_deref().and_then(cor_da_ficha);
    let banner = perfil.banner.as_ref();
    FichaDePerfil {
        nome: perfil.nome.as_str().into(),
        inicial: inicial(&perfil.nome).into(),
        foto: perfil.avatar.as_deref().unwrap_or_default().into(),
        presenca: presenca(perfil.estado).into(),
        arroba: arroba.join(" · ").into(),
        recado: recado.join(" ").into(),
        bio: perfil.bio.as_deref().unwrap_or_default().into(),
        cargos: ModelRc::new(VecModel::from(cargos)),
        desde: desde(&perfil.criado_em, zona).into(),
        tem_cor: cor.is_some(),
        cor: cor.unwrap_or_default(),
        banner_y: banner.map_or(50, |banner| banner.posicao_y as i32),
        banner_escala: banner.map_or(100, |banner| banner.escala as i32),
        ..ficha
    }
}

fn presenca(estado: EstadoDePresenca) -> &'static str {
    match estado {
        EstadoDePresenca::Online => "online",
        EstadoDePresenca::Ausente => "ausente",
        EstadoDePresenca::NaoPerturbe => "nao-perturbe",
        EstadoDePresenca::Offline => "offline",
    }
}

fn cor_da_ficha(hex: &str) -> Option<Color> {
    let digitos = hex.strip_prefix('#')?;
    let valor = u32::from_str_radix(digitos, 16).ok()?;
    Some(Color::from_argb_encoded(0xff00_0000 | valor))
}

fn desde<Z: TimeZone>(criado_em: &str, zona: &Z) -> String {
    DateTime::parse_from_rfc3339(criado_em)
        .map(|momento| {
            let local = momento.with_timezone(zona);
            let mes = MESES[local.month0() as usize];
            format!("nas estrelas desde {mes} de {}", local.year())
        })
        .unwrap_or_default()
}

#[cfg(test)]
mod testes {
    use super::*;
    use astra_nucleo::api::banner_do_perfil::BannerDoPerfil;
    use chrono::FixedOffset;
    use slint::Model;

    #[test]
    fn o_perfil_do_servidor_completa_o_que_a_linha_clicada_ja_sabia() {
        let zona = FixedOffset::west_opt(3 * 3600).unwrap();
        let clicada = FichaDePerfil {
            pessoa: "u2".into(),
            nome: "Ana".into(),
            presenca: "offline".into(),
            ..Default::default()
        };
        let mut da_api = PerfilDaPessoa {
            avatar: None,
            nome: "Ana Souza".into(),
            usuario: "ana".into(),
            pronomes: Some("ela/dela".into()),
            emoji_do_recado: Some("☕".into()),
            recado: Some("em foco".into()),
            bio: Some("Gosto de café.".into()),
            cor: Some("#3a7bd5".into()),
            banner: Some(BannerDoPerfil {
                url: "https://exemplo.com/capa.webp".into(),
                posicao_y: 20,
                escala: 150,
            }),
            estado: EstadoDePresenca::Ausente,
            criado_em: "2026-03-15T12:00:00.000Z".into(),
            amigos_em_comum: 0,
            constelacoes_em_comum: 1,
        };

        let cheia = completar(clicada.clone(), &da_api, vec!["Moderação".into()], &zona);
        assert_eq!(cheia.pessoa, "u2");
        assert_eq!(cheia.nome, "Ana Souza");
        assert_eq!(cheia.presenca, "ausente");
        assert_eq!(cheia.arroba, "@ana · ela/dela");
        assert_eq!(cheia.recado, "☕ em foco");
        assert_eq!(cheia.desde, "nas estrelas desde março de 2026");
        assert!(cheia.tem_cor && cheia.cor == Color::from_rgb_u8(0x3a, 0x7b, 0xd5));
        assert_eq!((cheia.banner_y, cheia.banner_escala), (20, 150));
        assert_eq!(cheia.cargos.iter().collect::<Vec<_>>(), ["Moderação"]);

        da_api.pronomes = None;
        da_api.emoji_do_recado = None;
        da_api.recado = None;
        da_api.cor = None;
        da_api.banner = None;
        da_api.criado_em = String::new();

        let vazia = completar(clicada, &da_api, Vec::new(), &zona);
        assert_eq!(vazia.arroba, "@ana");
        assert!(vazia.recado.is_empty() && vazia.desde.is_empty() && !vazia.tem_cor);
        assert_eq!((vazia.banner_y, vazia.banner_escala), (50, 100));
    }
}
