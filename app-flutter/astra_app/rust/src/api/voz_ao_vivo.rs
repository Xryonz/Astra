use std::collections::{BTreeMap, HashMap};
use std::sync::{LazyLock, Mutex, PoisonError};

use reqwest::Method;
use serde::Deserialize;
use serde_json::Value;
use tokio::sync::watch;

use crate::acesso::{autenticada, identificador_valido, ler_dados, pedido};
use crate::api::sessao::ErroDeAcesso;
use crate::frb_generated::StreamSink;

pub(super) const EVENTO: &str = "voice_presence";
const CANAIS_POR_PEDIDO: usize = 64;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PessoasNaSalaDeVoz {
    pub canal: String,
    pub pessoas: Vec<String>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PresencaDeVoz {
    pub canal: String,
    pub pessoa: String,
    pub entrou: bool,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PresencaDeVozRemota {
    channel_id: String,
    user_id: String,
    joined: bool,
}

type DestinoDaPresencaDeVoz = Box<dyn Fn(PresencaDeVoz) + Send>;

pub(crate) static SALA_DE_VOZ: LazyLock<watch::Sender<Option<String>>> =
    LazyLock::new(|| watch::channel(None).0);
static AVISO_DE_VOZ: Mutex<Option<DestinoDaPresencaDeVoz>> = Mutex::new(None);

pub(super) fn aviso(dados: Value) -> Option<PresencaDeVoz> {
    let remota = serde_json::from_value::<PresencaDeVozRemota>(dados).ok()?;
    Some(PresencaDeVoz {
        canal: remota.channel_id,
        pessoa: remota.user_id,
        entrou: remota.joined,
    })
}

pub(super) fn emitir(aviso: PresencaDeVoz) {
    let destino = AVISO_DE_VOZ.lock().unwrap_or_else(PoisonError::into_inner);
    if let Some(destino) = destino.as_ref() {
        destino(aviso);
    }
}

pub async fn ler_presenca_de_voz(
    canais: Vec<String>,
) -> Result<Vec<PessoasNaSalaDeVoz>, ErroDeAcesso> {
    let validos: Vec<&str> = canais
        .iter()
        .map(String::as_str)
        .filter(|canal| identificador_valido(canal))
        .collect();
    let mut salas = BTreeMap::new();
    for bloco in validos.chunks(CANAIS_POR_PEDIDO) {
        let caminho = format!("/api/voice/presence?channelIds={}", bloco.join(","));
        let resposta =
            autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
        let parte: HashMap<String, Vec<String>> = ler_dados(resposta).await?;
        salas.extend(parte.into_iter().filter(|(_, pessoas)| !pessoas.is_empty()));
    }
    Ok(salas
        .into_iter()
        .map(|(canal, mut pessoas)| {
            pessoas.sort();
            PessoasNaSalaDeVoz { canal, pessoas }
        })
        .collect())
}

pub fn iniciar_presenca_de_voz(presencas: StreamSink<PresencaDeVoz>) {
    *AVISO_DE_VOZ.lock().unwrap_or_else(PoisonError::into_inner) = Some(Box::new(move |aviso| {
        let _ = presencas.add(aviso);
    }));
}

#[cfg(test)]
mod testes {
    use serde_json::json;

    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    fn sala(canal: &str, pessoas: &[&str]) -> PessoasNaSalaDeVoz {
        PessoasNaSalaDeVoz {
            canal: canal.into(),
            pessoas: pessoas.iter().map(|pessoa| (*pessoa).into()).collect(),
        }
    }

    fn canais_pedidos(recebido: &Recebido) -> Vec<String> {
        let (_, lista) = recebido.caminho.split_once("channelIds=").unwrap();
        lista.split(',').map(str::to_owned).collect()
    }

    fn api_de_voz(recebido: &Recebido) -> Resposta {
        match (recebido.caminho.as_str(), recebido.portador()) {
            (caminho, Some("velho")) if caminho.starts_with("/api/voice/presence?channelIds=") => {
                let salas: Vec<String> = canais_pedidos(recebido)
                    .iter()
                    .map(|canal| format!(r#""{canal}":["u1"]"#))
                    .collect();
                Resposta::com(200, &format!(r#"{{"data":{{{}}}}}"#, salas.join(",")))
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn presenca_traz_as_pessoas_de_cada_sala_em_ordem_e_sem_sala_vazia() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/voice/presence?channelIds=v1,v2,v3", Some("velho")) => {
                        Resposta::com(200, r#"{"data":{"v2":["u3","u1"],"v1":["u2"],"v3":[]}}"#)
                    }
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        let salas = ler_presenca_de_voz(vec!["v1".into(), "v2".into(), "v3".into()]).await;
        assert_eq!(
            salas,
            Ok(vec![sala("v1", &["u2"]), sala("v2", &["u1", "u3"])])
        );
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn canal_com_identificador_estranho_nao_entra_no_pedido() {
        let (_serie, servidor) = preparar(api_de_voz).await;
        let salas =
            ler_presenca_de_voz(vec!["v1".into(), "a&b".into(), "x,y".into(), String::new()]).await;
        assert_eq!(salas, Ok(vec![sala("v1", &["u1"])]));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(canais_pedidos(&recebidos[0]), ["v1"]);
    }

    #[tokio::test]
    async fn sem_canal_valido_nenhum_pedido_sai() {
        let (_serie, servidor) = preparar(api_de_voz).await;
        assert_eq!(ler_presenca_de_voz(vec![]).await, Ok(vec![]));
        assert_eq!(ler_presenca_de_voz(vec!["a&b".into()]).await, Ok(vec![]));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn presenca_vai_em_blocos_de_64_canais_e_junta_as_respostas() {
        let (_serie, servidor) = preparar(api_de_voz).await;
        let canais: Vec<String> = (0..130).map(|i| format!("c{i}")).collect();
        let salas = ler_presenca_de_voz(canais).await.unwrap();
        let tamanhos: Vec<usize> = servidor
            .recebidos()
            .iter()
            .map(|recebido| canais_pedidos(recebido).len())
            .collect();
        assert_eq!(tamanhos, [64, 64, 2]);
        assert_eq!(salas.len(), 130);
    }

    #[tokio::test]
    async fn erro_do_servidor_na_presenca_vira_erro() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(500, "{}")).await;
        assert_eq!(
            ler_presenca_de_voz(vec!["v1".into()]).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    fn entrada_de_u2() -> PresencaDeVoz {
        PresencaDeVoz {
            canal: "v1".into(),
            pessoa: "u2".into(),
            entrou: true,
        }
    }

    #[test]
    fn evento_de_quem_entrou_vira_aviso_com_o_canal_e_a_pessoa() {
        let dados = json!({ "channelId": "v1", "userId": "u2", "joined": true });
        assert_eq!(aviso(dados), Some(entrada_de_u2()));
    }

    #[test]
    fn evento_de_quem_saiu_vira_aviso_de_saida() {
        let dados = json!({ "channelId": "v1", "userId": "u2", "joined": false });
        assert_eq!(
            aviso(dados),
            Some(PresencaDeVoz {
                entrou: false,
                ..entrada_de_u2()
            })
        );
    }

    #[test]
    fn evento_sem_canal_pessoa_ou_sentido_e_ignorado() {
        for dados in [
            json!({ "userId": "u2", "joined": true }),
            json!({ "channelId": "v1", "joined": true }),
            json!({ "channelId": "v1", "userId": "u2" }),
            json!({ "channelId": "v1", "userId": "u2", "joined": "sim" }),
            Value::Null,
        ] {
            assert_eq!(aviso(dados.clone()), None, "{dados}");
        }
    }

    #[test]
    fn aviso_vai_ao_ultimo_destino_registrado_e_some_sem_destino() {
        let recebidos = std::sync::Arc::new(Mutex::new(Vec::new()));
        emitir(entrada_de_u2());
        let coletor = std::sync::Arc::clone(&recebidos);
        *AVISO_DE_VOZ.lock().unwrap() = Some(Box::new(move |a| coletor.lock().unwrap().push(a)));
        emitir(entrada_de_u2());
        *AVISO_DE_VOZ.lock().unwrap() = None;
        emitir(entrada_de_u2());
        assert_eq!(*recebidos.lock().unwrap(), vec![entrada_de_u2()]);
    }
}
