use std::net::{IpAddr, Ipv4Addr, SocketAddr};
use std::sync::OnceLock;
use std::time::Duration;

use reqwest::dns::{Addrs, Name, Resolve, Resolving};
use reqwest::redirect::Policy;
use reqwest::{Client, Url};

const SALTOS_MAXIMOS: usize = 5;

pub(crate) fn externo(url: &Url) -> bool {
    url.scheme() == "https"
        && url.host_str().is_some_and(|host| {
            !host
                .trim_matches(['[', ']'])
                .parse::<IpAddr>()
                .is_ok_and(|ip| !publico(ip))
        })
}

fn publico(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(quatro) => publico_em_quatro(quatro),
        IpAddr::V6(seis) => seis
            .to_ipv4_mapped()
            .map_or_else(|| seis.segments()[0] & 0xe000 == 0x2000, publico_em_quatro),
    }
}

fn publico_em_quatro(ip: Ipv4Addr) -> bool {
    let [a, b, c, _] = ip.octets();
    !(a == 0
        || a >= 224
        || ip.is_private()
        || ip.is_loopback()
        || ip.is_link_local()
        || ip.is_documentation()
        || (a == 100 && (64..128).contains(&b))
        || (a == 192 && b == 0 && c == 0)
        || (a == 192 && b == 88 && c == 99)
        || (a == 198 && (18..20).contains(&b)))
}

struct SoEnderecosPublicos;

impl Resolve for SoEnderecosPublicos {
    fn resolve(&self, nome: Name) -> Resolving {
        Box::pin(async move {
            let achados: Vec<SocketAddr> =
                tokio::net::lookup_host((nome.as_str(), 0)).await?.collect();
            if achados.is_empty() || !achados.iter().all(|achado| publico(achado.ip())) {
                return Err("destino fora da internet pública".into());
            }
            Ok(Box::new(achados.into_iter()) as Addrs)
        })
    }
}

pub(crate) fn cliente_externo(limite: Duration) -> Option<&'static Client> {
    static CLIENTE: OnceLock<Option<Client>> = OnceLock::new();
    CLIENTE
        .get_or_init(|| {
            Client::builder()
                .timeout(limite)
                .dns_resolver(SoEnderecosPublicos)
                .redirect(Policy::custom(|passo| {
                    if passo.previous().len() < SALTOS_MAXIMOS && externo(passo.url()) {
                        passo.follow()
                    } else {
                        passo.stop()
                    }
                }))
                .build()
                .ok()
        })
        .as_ref()
}

#[cfg(test)]
mod testes {
    use super::*;

    fn aceita(endereco: &str) -> bool {
        Url::parse(endereco).is_ok_and(|url| externo(&url))
    }

    #[test]
    fn fora_do_servidor_so_https_e_nunca_um_endereco_de_rede_local() {
        for endereco in [
            "https://media.giphy.com/media/a/giphy.gif",
            "https://lh3.googleusercontent.com/a/foto",
            "https://8.8.8.8/a.png",
            "https://[2606:4700::1111]/a.png",
        ] {
            assert!(aceita(endereco), "{endereco}");
        }
        for endereco in [
            "http://media.giphy.com/a.gif",
            "file:///etc/hostname",
            "https://127.0.0.1/a.png",
            "https://2130706433/a.png",
            "https://0x7f.1/a.png",
            "https://10.0.0.1/a.png",
            "https://172.16.0.1/a.png",
            "https://192.168.0.1/a.png",
            "https://169.254.169.254/a.png",
            "https://100.64.0.1/a.png",
            "https://0.0.0.0/a.png",
            "https://[::1]/a.png",
            "https://[fe80::1]/a.png",
            "https://[fd00::1]/a.png",
            "https://[::ffff:192.168.0.1]/a.png",
        ] {
            assert!(!aceita(endereco), "{endereco}");
        }
    }

    #[tokio::test]
    async fn o_resolvedor_recusa_um_nome_que_aponta_para_dentro() {
        let nome: Name = "localhost".parse().expect("nome");
        assert!(SoEnderecosPublicos.resolve(nome).await.is_err());
    }
}
