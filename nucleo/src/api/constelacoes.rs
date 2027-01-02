use reqwest::Method;
use serde::Deserialize;

use crate::acesso::{autenticada, identificador_valido, ler_dados, pedido};
use crate::api::anexos::endereco_da_imagem;
use crate::api::sessao::ErroDeAcesso;

#[derive(Clone, Debug, PartialEq)]
pub struct Canal {
    pub id: String,
    pub nome: String,
    pub voz: bool,
}

#[derive(Clone, Debug, PartialEq)]
pub struct GrupoDeCanais {
    pub categoria: Option<String>,
    pub canais: Vec<Canal>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Constelacao {
    pub id: String,
    pub nome: String,
    pub membros: u32,
    pub online: u32,
    pub icone: Option<String>,
    pub convite: Option<String>,
    pub grupos: Vec<GrupoDeCanais>,
}

#[derive(Deserialize)]
struct ContagemRemota {
    members: u32,
    online: u32,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CanalRemoto {
    id: String,
    name: String,
    #[serde(rename = "type")]
    tipo: String,
    category_id: Option<String>,
    position: i32,
}

#[derive(Deserialize)]
struct CategoriaRemota {
    id: String,
    name: String,
    position: i32,
}

#[derive(Deserialize)]
struct ConstelacaoRemota {
    id: String,
    name: String,
    #[serde(rename = "iconUrl")]
    icone: Option<String>,
    #[serde(rename = "inviteCode")]
    convite: Option<String>,
    #[serde(rename = "_count")]
    contagem: ContagemRemota,
    channels: Vec<CanalRemoto>,
    categories: Vec<CategoriaRemota>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PoderesRemotos {
    is_owner: bool,
    permissions: Vec<String>,
}

impl From<ConstelacaoRemota> for Constelacao {
    fn from(remota: ConstelacaoRemota) -> Self {
        Self {
            id: remota.id,
            nome: remota.name,
            membros: remota.contagem.members,
            online: remota.contagem.online,
            icone: endereco_da_imagem(remota.icone),
            convite: remota.convite,
            grupos: agrupar(remota.channels, remota.categories),
        }
    }
}

fn agrupar(
    mut canais: Vec<CanalRemoto>,
    mut categorias: Vec<CategoriaRemota>,
) -> Vec<GrupoDeCanais> {
    categorias.sort_by_key(|categoria| categoria.position);
    canais.sort_by_key(|canal| canal.position);
    let mut grupos = vec![GrupoDeCanais {
        categoria: None,
        canais: vec![],
    }];
    grupos.extend(categorias.iter().map(|categoria| GrupoDeCanais {
        categoria: Some(categoria.name.clone()),
        canais: vec![],
    }));
    for canal in canais {
        let grupo = categorias
            .iter()
            .position(|categoria| Some(&categoria.id) == canal.category_id.as_ref())
            .map_or(0, |posicao| posicao + 1);
        grupos[grupo].canais.push(Canal {
            id: canal.id,
            nome: canal.name,
            voz: canal.tipo == "VOICE",
        });
    }
    if grupos[0].canais.is_empty() {
        grupos.remove(0);
    }
    grupos
}

pub async fn listar_constelacoes() -> Result<Vec<Constelacao>, ErroDeAcesso> {
    let resposta =
        autenticada(|acesso| pedido(Method::GET, "/api/servers").bearer_auth(acesso)).await?;
    let remotas: Vec<ConstelacaoRemota> = ler_dados(resposta).await?;
    Ok(remotas.into_iter().map(Constelacao::from).collect())
}

pub async fn pode_moderar(constelacao: String) -> Result<bool, ErroDeAcesso> {
    tem_permissao(constelacao, "MANAGE_MESSAGES").await
}

pub async fn pode_gerir(constelacao: String) -> Result<bool, ErroDeAcesso> {
    tem_permissao(constelacao, "MANAGE_SERVER").await
}

async fn tem_permissao(constelacao: String, pedida: &str) -> Result<bool, ErroDeAcesso> {
    if !identificador_valido(&constelacao) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("/api/servers/{constelacao}/me");
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let poderes: PoderesRemotos = ler_dados(resposta).await?;
    Ok(poderes.is_owner
        || poderes
            .permissions
            .iter()
            .any(|permissao| permissao == pedida))
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::acesso::sessao;
    use crate::aparelho;
    use crate::api::sessao::usuario_atual;
    use crate::servidor_falso::{Recebido, Resposta};

    fn api_de_poderes(recebido: &Recebido) -> Resposta {
        let corpo = match recebido.caminho.as_str() {
            "/api/servers/dona/me" => {
                r#"{"data":{"isOwner":true,"isAdmin":false,"permissions":[],"nameColor":null}}"#
            }
            "/api/servers/modera/me" => {
                r#"{"data":{"isOwner":false,"isAdmin":false,"permissions":["MANAGE_MESSAGES"]}}"#
            }
            "/api/servers/membro/me" => {
                r#"{"data":{"isOwner":false,"isAdmin":false,"permissions":["SEND_MESSAGES"]}}"#
            }
            _ => return Resposta::com(403, r#"{"error":"Você não é membro"}"#),
        };
        Resposta::com(200, corpo)
    }

    #[tokio::test]
    async fn modera_quem_e_dono_ou_tem_a_permissao_de_gerir_mensagens() {
        let (_serie, servidor) = preparar(api_de_poderes).await;
        for (constelacao, esperado) in [("dona", true), ("modera", true), ("membro", false)] {
            assert_eq!(
                pode_moderar(constelacao.into()).await,
                Ok(esperado),
                "{constelacao}"
            );
        }
        assert!(pode_moderar("fora".into()).await.is_err());
        let antes = servidor.recebidos().len();
        assert_eq!(
            pode_moderar("dona/../x".into()).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert_eq!(servidor.recebidos().len(), antes);
    }

    const CONSTELACOES: &str = r#"{"data":[
        {"id":"c1","name":"Órbita","iconUrl":"https://arquivos.exemplo/c1.webp","ownerId":"u","isGroup":false,"inviteCode":"codigo-bom-1",
         "channels":[
           {"id":"ch2","name":"avisos","type":"TEXT","categoryId":"k1","position":1,"lastMessageAt":null},
           {"id":"ch1","name":"geral","type":"TEXT","categoryId":null,"position":1,"lastMessageAt":null},
           {"id":"ch3","name":"Sala de estar","type":"VOICE","categoryId":"k0","position":0,"lastMessageAt":null},
           {"id":"ch4","name":"perdido","type":"TEXT","categoryId":"k-que-nao-existe","position":0,"lastMessageAt":null},
           {"id":"ch5","name":"papo","type":"TEXT","categoryId":"k1","position":0,"lastMessageAt":null}],
         "categories":[
           {"id":"k1","name":"Conversas","position":1,"botEnabled":null},
           {"id":"k0","name":"Encontros","position":0,"botEnabled":null}],
         "_count":{"members":12,"online":3}},
        {"id":"c2","name":"Sala","iconUrl":"data:image/png;base64,AAA","ownerId":"o","isGroup":true,
         "channels":[],"categories":[],"_count":{"members":1,"online":0}}]}"#;

    fn api_de_constelacoes(recebido: &Recebido) -> Resposta {
        match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/servers", Some("velho")) => Resposta::com(200, CONSTELACOES),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    #[tokio::test]
    async fn lista_da_api_vira_constelacoes_com_nome_e_contagens() {
        let (_serie, servidor) = preparar(api_de_constelacoes).await;
        let canal = |id: &str, nome: &str, voz: bool| Canal {
            id: id.into(),
            nome: nome.into(),
            voz,
        };
        let esperadas = vec![
            Constelacao {
                id: "c1".into(),
                nome: "Órbita".into(),
                membros: 12,
                online: 3,
                icone: Some("https://arquivos.exemplo/c1.webp".into()),
                convite: Some("codigo-bom-1".into()),
                grupos: vec![
                    GrupoDeCanais {
                        categoria: None,
                        canais: vec![canal("ch4", "perdido", false), canal("ch1", "geral", false)],
                    },
                    GrupoDeCanais {
                        categoria: Some("Encontros".into()),
                        canais: vec![canal("ch3", "Sala de estar", true)],
                    },
                    GrupoDeCanais {
                        categoria: Some("Conversas".into()),
                        canais: vec![canal("ch5", "papo", false), canal("ch2", "avisos", false)],
                    },
                ],
            },
            Constelacao {
                id: "c2".into(),
                nome: "Sala".into(),
                membros: 1,
                online: 0,
                icone: None,
                convite: None,
                grupos: vec![],
            },
        ];
        assert_eq!(listar_constelacoes().await, Ok(esperadas));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 1);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("GET", "/api/servers")
        );
        assert_eq!(
            recebidos[0]
                .cabecalhos
                .get("x-device-id")
                .map(String::as_str),
            Some(aparelho::identificador())
        );
    }

    #[tokio::test]
    async fn lista_vazia_da_api_devolve_lista_vazia() {
        let (_serie, _servidor) = preparar(|_| Resposta::com(200, r#"{"data":[]}"#)).await;
        assert_eq!(listar_constelacoes().await, Ok(vec![]));
    }

    #[tokio::test]
    async fn lista_com_acesso_vencido_renova_e_repete_o_pedido() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/servers", Some("novo")) => Resposta::com(200, CONSTELACOES),
                    ("/api/auth/refresh", Some("renovacao-velha")) => Resposta::com(200, RENOVADOS),
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        assert_eq!(listar_constelacoes().await.map(|lista| lista.len()), Ok(2));
        assert_eq!(servidor.quantos("GET", "/api/servers"), 2);
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn lista_com_erro_do_servidor_devolve_erro_e_mantem_a_sessao() {
        let (_serie, servidor) = preparar(|_| Resposta::com(500, RECUSADO)).await;
        assert_eq!(listar_constelacoes().await, Err(ErroDeAcesso::Servidor));
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn lista_sem_sessao_nem_chega_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_constelacoes).await;
        sessao().take();
        assert_eq!(listar_constelacoes().await, Err(ErroDeAcesso::Credenciais));
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn resposta_sem_contagem_vira_erro_do_servidor() {
        let (_serie, _servidor) =
            preparar(|_| Resposta::com(200, r#"{"data":[{"id":"c1","name":"Órbita"}]}"#)).await;
        assert_eq!(listar_constelacoes().await, Err(ErroDeAcesso::Servidor));
    }
}
