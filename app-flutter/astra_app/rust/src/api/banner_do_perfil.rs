use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use reqwest::Method;
use serde::Deserialize;
use serde_json::{json, Value};

use crate::acesso::{autenticada, ler_dados, pedido};
use crate::api::anexos::endereco_da_imagem;
use crate::api::foto_de_perfil::{erro_da_resposta, ler_imagem, ErroDaFoto};

const ESCALA: (u32, u32, u32) = (50, 300, 100);
const POSICAO_Y: (u32, u32, u32) = (0, 100, 50);

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BannerDoPerfil {
    pub url: String,
    pub posicao_y: u32,
    pub escala: u32,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct UsuarioComBanner {
    banner_url: Option<String>,
    banner_position_y: Option<i64>,
    banner_scale: Option<i64>,
}

#[derive(Deserialize)]
struct RespostaDoBanner {
    user: UsuarioComBanner,
}

fn preso_aos_limites(valor: Option<i64>, (minimo, maximo, padrao): (u32, u32, u32)) -> u32 {
    valor
        .and_then(|numero| u32::try_from(numero.clamp(i64::from(minimo), i64::from(maximo))).ok())
        .unwrap_or(padrao)
}

fn dentro_dos_limites(valor: u32, (minimo, maximo, _): (u32, u32, u32)) -> bool {
    (minimo..=maximo).contains(&valor)
}

pub(crate) fn banner_da_api(
    url: Option<String>,
    posicao_y: Option<i64>,
    escala: Option<i64>,
) -> Option<BannerDoPerfil> {
    endereco_da_imagem(url).map(|url| BannerDoPerfil {
        url,
        posicao_y: preso_aos_limites(posicao_y, POSICAO_Y),
        escala: preso_aos_limites(escala, ESCALA),
    })
}

async fn guardar(corpo: Value) -> Result<UsuarioComBanner, ErroDaFoto> {
    let resposta = autenticada(|acesso| {
        pedido(Method::PATCH, "/api/profile")
            .bearer_auth(acesso)
            .json(&corpo)
    })
    .await?;
    if let Some(erro) = erro_da_resposta(resposta.status()) {
        return Err(erro);
    }
    let salvo: RespostaDoBanner = ler_dados(resposta).await?;
    Ok(salvo.user)
}

async fn guardar_com_enquadramento(corpo: Value) -> Result<BannerDoPerfil, ErroDaFoto> {
    let usuario = guardar(corpo).await?;
    banner_da_api(
        usuario.banner_url,
        usuario.banner_position_y,
        usuario.banner_scale,
    )
    .ok_or(ErroDaFoto::Servidor)
}

fn enquadramento_valido(escala: u32, posicao_y: u32) -> Result<(), ErroDaFoto> {
    if dentro_dos_limites(escala, ESCALA) && dentro_dos_limites(posicao_y, POSICAO_Y) {
        Ok(())
    } else {
        Err(ErroDaFoto::DadosInvalidos)
    }
}

pub async fn enviar_banner_do_perfil(
    caminho: String,
    escala: u32,
    posicao_y: u32,
) -> Result<BannerDoPerfil, ErroDaFoto> {
    enquadramento_valido(escala, posicao_y)?;
    let (bytes, tipo) = ler_imagem(&caminho).await?;
    guardar_com_enquadramento(json!({
        "bannerUrl": format!("data:{tipo};base64,{}", STANDARD.encode(&bytes)),
        "bannerScale": escala,
        "bannerPositionY": posicao_y,
    }))
    .await
}

pub async fn ajustar_banner_do_perfil(
    escala: u32,
    posicao_y: u32,
) -> Result<BannerDoPerfil, ErroDaFoto> {
    enquadramento_valido(escala, posicao_y)?;
    guardar_com_enquadramento(json!({ "bannerScale": escala, "bannerPositionY": posicao_y })).await
}

pub async fn remover_banner_do_perfil() -> Result<(), ErroDaFoto> {
    guardar(json!({
        "bannerUrl": null,
        "bannerScale": ESCALA.2,
        "bannerPositionY": POSICAO_Y.2,
    }))
    .await
    .map(|_| ())
}

#[cfg(test)]
mod testes {
    use std::path::PathBuf;

    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    const BANNER_SALVO: &str = r#"{"data":{"user":{"id":"u","username":"pessoa",
        "bannerUrl":"/uploads/banner.webp","bannerPositionY":20,"bannerScale":150}}}"#;

    const SEM_BANNER: &str = r#"{"data":{"user":{"id":"u","username":"pessoa",
        "bannerUrl":null,"bannerPositionY":50,"bannerScale":100}}}"#;

    struct Temporario(PathBuf);

    impl Temporario {
        fn com(nome: &str, bytes: &[u8]) -> Self {
            let pasta = std::env::temp_dir().join(format!("astra-banner-{}", uuid::Uuid::new_v4()));
            std::fs::create_dir_all(&pasta).unwrap();
            let caminho = pasta.join(nome);
            std::fs::write(&caminho, bytes).unwrap();
            Self(caminho)
        }

        fn texto(&self) -> String {
            self.0.to_string_lossy().into_owned()
        }
    }

    impl Drop for Temporario {
        fn drop(&mut self) {
            if let Some(pasta) = self.0.parent() {
                std::fs::remove_dir_all(pasta).ok();
            }
        }
    }

    fn png() -> Vec<u8> {
        let mut bytes = vec![0x89, b'P', b'N', b'G', 0x0d, 0x0a, 0x1a, 0x0a];
        bytes.extend([7, 7, 7, 7]);
        bytes
    }

    fn api_de_banner(corpo: &'static str) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("PATCH", "/api/profile", Some("velho")) => Resposta::com(200, corpo),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn corpo_de(recebido: &Recebido) -> Value {
        serde_json::from_str(&recebido.corpo).unwrap()
    }

    #[test]
    fn numeros_do_banner_ficam_presos_aos_limites_e_nulos_voltam_ao_padrao() {
        let casos = [
            (Some(-30), Some(10), (0, 50)),
            (Some(180), Some(900), (100, 300)),
            (None, None, (50, 100)),
            (Some(0), Some(50), (0, 50)),
            (Some(100), Some(300), (100, 300)),
            (Some(i64::MIN), Some(i64::MAX), (0, 300)),
        ];
        for (posicao, escala, esperado) in casos {
            let banner = banner_da_api(
                Some("https://cdn.exemplo.test/b.webp".into()),
                posicao,
                escala,
            );
            assert_eq!(
                banner.map(|banner| (banner.posicao_y, banner.escala)),
                Some(esperado),
                "{posicao:?} {escala:?}"
            );
        }
    }

    #[test]
    fn endereco_do_banner_segue_a_regra_das_outras_imagens_do_perfil() {
        let casos = [
            (Some("//outro.test/b.webp"), None),
            (Some("uploads/b.webp"), None),
            (Some(""), None),
            (None, None),
            (
                Some("https://cdn.exemplo.test/b.webp"),
                Some("https://cdn.exemplo.test/b.webp"),
            ),
        ];
        for (bruto, esperado) in casos {
            let banner = banner_da_api(bruto.map(str::to_owned), Some(50), Some(100));
            assert_eq!(
                banner.map(|banner| banner.url),
                esperado.map(str::to_owned),
                "{bruto:?}"
            );
        }
    }

    #[tokio::test]
    async fn enviar_manda_o_arquivo_inteiro_em_data_uri_com_o_zoom_e_a_posicao_num_so_pedido() {
        let (_serie, servidor) = preparar(api_de_banner(BANNER_SALVO)).await;
        let bytes = png();
        let arquivo = Temporario::com("a.png", &bytes);
        assert_eq!(
            enviar_banner_do_perfil(arquivo.texto(), 150, 20).await,
            Ok(BannerDoPerfil {
                url: format!("{}/uploads/banner.webp", servidor.endereco),
                posicao_y: 20,
                escala: 150,
            })
        );
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            corpo_de(&recebidos[0]),
            json!({
                "bannerUrl": format!("data:image/png;base64,{}", STANDARD.encode(&bytes)),
                "bannerScale": 150,
                "bannerPositionY": 20,
            })
        );
    }

    #[tokio::test]
    async fn enquadramento_fora_dos_limites_e_arquivo_ruim_nem_chegam_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_banner(BANNER_SALVO)).await;
        let bom = Temporario::com("a.png", &png());
        let texto = Temporario::com("a.txt", b"nao e imagem");
        let grande = Temporario::com("g.png", &vec![0x89; 9 * 1024 * 1024 + 1]);
        let casos = [
            (bom.texto(), 49, 50, ErroDaFoto::DadosInvalidos),
            (bom.texto(), 301, 50, ErroDaFoto::DadosInvalidos),
            (bom.texto(), 100, 101, ErroDaFoto::DadosInvalidos),
            (texto.texto(), 100, 50, ErroDaFoto::FormatoNaoSuportado),
            (grande.texto(), 100, 50, ErroDaFoto::ArquivoGrande),
            (
                "/nao/existe.png".into(),
                100,
                50,
                ErroDaFoto::ArquivoIndisponivel,
            ),
        ];
        for (caminho, escala, posicao_y, esperado) in casos {
            assert_eq!(
                enviar_banner_do_perfil(caminho.clone(), escala, posicao_y).await,
                Err(esperado),
                "{caminho} {escala} {posicao_y}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn recusas_do_servidor_viram_o_motivo_certo() {
        let casos = [
            (413, ErroDaFoto::ArquivoGrande),
            (422, ErroDaFoto::ImagemRecusada),
            (429, ErroDaFoto::MuitasTentativas),
            (400, ErroDaFoto::DadosInvalidos),
            (500, ErroDaFoto::Servidor),
        ];
        for (status, esperado) in casos {
            let (_serie, _servidor) = preparar(move |recebido| match recebido.metodo.as_str() {
                "PATCH" => Resposta::com(status, r#"{"error":"x"}"#),
                _ => Resposta::com(401, RECUSADO),
            })
            .await;
            let arquivo = Temporario::com("a.png", &png());
            assert_eq!(
                enviar_banner_do_perfil(arquivo.texto(), 100, 50).await,
                Err(esperado),
                "status {status}"
            );
        }
    }

    #[tokio::test]
    async fn ajustar_manda_so_os_dois_numeros_sem_subir_o_arquivo_de_novo() {
        let (_serie, servidor) = preparar(api_de_banner(BANNER_SALVO)).await;
        assert_eq!(
            ajustar_banner_do_perfil(150, 20).await,
            Ok(BannerDoPerfil {
                url: format!("{}/uploads/banner.webp", servidor.endereco),
                posicao_y: 20,
                escala: 150,
            })
        );
        assert_eq!(
            corpo_de(&servidor.recebidos()[0]),
            json!({"bannerScale": 150, "bannerPositionY": 20})
        );
    }

    #[tokio::test]
    async fn ajustar_fora_dos_limites_nao_chama_o_servidor_e_sem_banner_no_retorno_e_erro_do_servidor(
    ) {
        let (_serie, servidor) = preparar(api_de_banner(SEM_BANNER)).await;
        assert_eq!(
            ajustar_banner_do_perfil(301, 50).await,
            Err(ErroDaFoto::DadosInvalidos)
        );
        assert_eq!(
            ajustar_banner_do_perfil(120, 50).await,
            Err(ErroDaFoto::Servidor)
        );
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn os_limites_exatos_do_zoom_e_da_posicao_sao_aceitos() {
        let (_serie, servidor) = preparar(api_de_banner(BANNER_SALVO)).await;
        for (escala, posicao_y) in [(50, 0), (300, 100)] {
            assert!(
                ajustar_banner_do_perfil(escala, posicao_y).await.is_ok(),
                "{escala} {posicao_y}"
            );
        }
        assert_eq!(servidor.recebidos().len(), 2);
    }

    #[tokio::test]
    async fn remover_manda_nulo_e_volta_o_zoom_e_a_posicao_ao_padrao() {
        let (_serie, servidor) = preparar(api_de_banner(SEM_BANNER)).await;
        assert_eq!(remover_banner_do_perfil().await, Ok(()));
        assert_eq!(
            corpo_de(&servidor.recebidos()[0]),
            json!({"bannerUrl": null, "bannerScale": 100, "bannerPositionY": 50})
        );
    }

    #[tokio::test]
    async fn sem_sessao_aberta_nada_sai() {
        let (_serie, servidor) = preparar(api_de_banner(BANNER_SALVO)).await;
        crate::acesso::sessao().take();
        assert_eq!(
            remover_banner_do_perfil().await,
            Err(ErroDaFoto::Credenciais)
        );
        assert!(servidor.recebidos().is_empty());
    }
}
