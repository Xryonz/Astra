use std::cmp::Reverse;
use std::collections::HashMap;

use reqwest::Method;
use serde::Deserialize;

use crate::acesso::{autenticada, identificador_valido, ler_dados, pedido, sessao};
use crate::api::anexos::endereco_da_imagem;
use crate::api::perfil_ao_vivo::PerfilAoVivo;
use crate::api::sessao::{nome_para_exibir, ErroDeAcesso};

#[derive(Clone, Debug, PartialEq)]
pub struct Membro {
    pub id: String,
    pub nome: String,
    pub online: bool,
    pub cargos: Vec<String>,
    pub avatar: Option<String>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct GrupoDeMembros {
    pub titulo: String,
    pub membros: Vec<Membro>,
}

const IDS_POR_PEDIDO_DE_PRESENCA: usize = 200;
const TITULO_SEM_CARGO: &str = "Membros";
pub(crate) const PRESENCA_OFFLINE: &str = "OFFLINE";

#[derive(Deserialize)]
struct CargoRemoto {
    id: String,
    name: String,
    #[serde(default)]
    position: i32,
    #[serde(default)]
    hoist: bool,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct UsuarioDeMembroRemoto {
    username: String,
    display_name: Option<String>,
    avatar_url: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct MembroRemoto {
    user_id: String,
    user: UsuarioDeMembroRemoto,
    #[serde(default)]
    roles: Vec<CargoRemoto>,
}

fn nomes_dos_cargos(cargos: &[CargoRemoto]) -> Vec<String> {
    let mut ordenados: Vec<&CargoRemoto> = cargos.iter().collect();
    ordenados.sort_by_key(|cargo| Reverse(cargo.position));
    ordenados
        .into_iter()
        .map(|cargo| cargo.name.clone())
        .collect()
}

fn cargo_de_destaque(cargos: Vec<CargoRemoto>) -> Option<CargoRemoto> {
    cargos
        .into_iter()
        .rev()
        .filter(|cargo| cargo.hoist)
        .max_by_key(|cargo| cargo.position)
}

struct Balde {
    cargo: Option<CargoRemoto>,
    membros: Vec<Membro>,
}

fn agrupar_membros(
    membros: Vec<MembroRemoto>,
    presenca: &HashMap<String, String>,
    meu_id: Option<&str>,
) -> Vec<GrupoDeMembros> {
    let mut baldes: Vec<Balde> = vec![];
    for remoto in membros {
        let online = meu_id == Some(remoto.user_id.as_str())
            || presenca
                .get(&remoto.user_id)
                .is_some_and(|estado| estado != PRESENCA_OFFLINE);
        let membro = Membro {
            nome: nome_para_exibir(remoto.user.display_name, &remoto.user.username),
            id: remoto.user_id,
            online,
            cargos: nomes_dos_cargos(&remoto.roles),
            avatar: endereco_da_imagem(remoto.user.avatar_url),
        };
        let cargo = cargo_de_destaque(remoto.roles);
        let id_do_cargo = cargo.as_ref().map(|cargo| &cargo.id);
        match baldes
            .iter_mut()
            .find(|balde| balde.cargo.as_ref().map(|cargo| &cargo.id) == id_do_cargo)
        {
            Some(balde) => balde.membros.push(membro),
            None => baldes.push(Balde {
                cargo,
                membros: vec![membro],
            }),
        }
    }
    baldes.sort_by_key(|balde| Reverse(balde.cargo.as_ref().map(|cargo| cargo.position)));
    baldes
        .into_iter()
        .map(|mut balde| {
            ordenar_membros(&mut balde.membros);
            GrupoDeMembros {
                titulo: balde
                    .cargo
                    .map_or_else(|| TITULO_SEM_CARGO.to_string(), |cargo| cargo.name),
                membros: balde.membros,
            }
        })
        .collect()
}

fn ordenar_membros(membros: &mut [Membro]) {
    membros.sort_by_key(|membro| (!membro.online, membro.nome.to_lowercase()));
}

fn com_presenca(
    mut grupos: Vec<GrupoDeMembros>,
    pessoa: &str,
    online: bool,
    meu_id: Option<&str>,
) -> Vec<GrupoDeMembros> {
    if meu_id == Some(pessoa) {
        return grupos;
    }
    for grupo in &mut grupos {
        if let Some(membro) = grupo.membros.iter_mut().find(|membro| membro.id == pessoa) {
            membro.online = online;
            ordenar_membros(&mut grupo.membros);
        }
    }
    grupos
}

#[flutter_rust_bridge::frb(sync)]
pub fn aplicar_presenca(
    grupos: Vec<GrupoDeMembros>,
    pessoa: String,
    online: bool,
) -> Vec<GrupoDeMembros> {
    let meu_id = sessao().as_ref().map(|aberta| aberta.usuario.id.clone());
    com_presenca(grupos, &pessoa, online, meu_id.as_deref())
}

fn com_perfil(mut grupos: Vec<GrupoDeMembros>, perfil: &PerfilAoVivo) -> Vec<GrupoDeMembros> {
    for grupo in &mut grupos {
        if let Some(membro) = grupo
            .membros
            .iter_mut()
            .find(|membro| membro.id == perfil.pessoa)
        {
            membro.nome.clone_from(&perfil.nome);
            membro.avatar.clone_from(&perfil.avatar);
            ordenar_membros(&mut grupo.membros);
        }
    }
    grupos
}

#[flutter_rust_bridge::frb(sync)]
pub fn aplicar_perfil_nos_membros(
    grupos: Vec<GrupoDeMembros>,
    perfil: PerfilAoVivo,
) -> Vec<GrupoDeMembros> {
    com_perfil(grupos, &perfil)
}

async fn ler_presenca(ids: &[&str]) -> Result<HashMap<String, String>, ErroDeAcesso> {
    let mut presenca = HashMap::new();
    for bloco in ids.chunks(IDS_POR_PEDIDO_DE_PRESENCA) {
        let caminho = format!("/api/profile/presence?ids={}", bloco.join(","));
        let resposta =
            autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
        let parte: HashMap<String, String> = ler_dados(resposta).await?;
        presenca.extend(parte);
    }
    Ok(presenca)
}

pub async fn listar_membros(constelacao: String) -> Result<Vec<GrupoDeMembros>, ErroDeAcesso> {
    if !identificador_valido(&constelacao) {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let caminho = format!("/api/servers/{constelacao}/members");
    let resposta = autenticada(|acesso| pedido(Method::GET, &caminho).bearer_auth(acesso)).await?;
    let membros: Vec<MembroRemoto> = ler_dados(resposta).await?;
    let ids: Vec<&str> = membros
        .iter()
        .map(|membro| membro.user_id.as_str())
        .filter(|id| identificador_valido(id))
        .collect();
    let presenca = ler_presenca(&ids).await?;
    let meu_id = sessao().as_ref().map(|aberta| aberta.usuario.id.clone());
    Ok(agrupar_membros(membros, &presenca, meu_id.as_deref()))
}

#[cfg(test)]
mod testes {
    use super::*;
    use crate::acesso::apoio::*;
    use crate::aparelho;
    use crate::api::sessao::usuario_atual;
    use crate::servidor_falso::{Recebido, Resposta};

    const MEMBROS: &str = r##"{"data":[
        {"id":"m1","userId":"u1","serverId":"c1","role":"MEMBER","nameColor":null,"joinedAt":"2026-01-01T00:00:00.000Z",
         "user":{"id":"u1","username":"zeca","displayName":"Zeca","avatarUrl":null,"bio":null,"displayFont":null},
         "roles":[],"topColor":null},
        {"id":"m2","userId":"u2","serverId":"c1","role":"MEMBER","nameColor":null,"joinedAt":"2026-01-02T00:00:00.000Z",
         "user":{"id":"u2","username":"ana","displayName":null,"avatarUrl":"/uploads/ana.webp","bio":null,"displayFont":null},
         "roles":[{"id":"r1","name":"Trickster","color":"#ff0000","iconUrl":null,"position":5,"hoist":true}],"topColor":"#ff0000"},
        {"id":"m3","userId":"u","serverId":"c1","role":"OWNER","nameColor":null,"joinedAt":"2026-01-03T00:00:00.000Z",
         "user":{"id":"u","username":"pessoa","displayName":"Pessoa","avatarUrl":null,"bio":null,"displayFont":null},
         "roles":[],"topColor":null},
        {"id":"m4","userId":"u4","serverId":"c1","role":"MEMBER","nameColor":null,"joinedAt":"2026-01-04T00:00:00.000Z",
         "user":{"id":"u4","username":"beto","displayName":"Beto","avatarUrl":"https://cdn.exemplo/beto.webp","bio":null,"displayFont":null},
         "roles":[{"id":"r1","name":"Trickster","color":"#ff0000","iconUrl":null,"position":5,"hoist":true}],"topColor":"#ff0000"},
        {"id":"m5","userId":"u5","serverId":"c1","role":"MEMBER","nameColor":null,"joinedAt":"2026-01-05T00:00:00.000Z",
         "user":{"id":"u5","username":"bot","displayName":"Astra","avatarUrl":null,"bio":null,"displayFont":null},
         "roles":[{"id":"r0","name":"Bot","color":null,"iconUrl":null,"position":9,"hoist":true},
                  {"id":"r1","name":"Trickster","color":"#ff0000","iconUrl":null,"position":5,"hoist":true}],"topColor":null}
    ]}"##;
    const PRESENCA: &str =
        r#"{"data":{"u1":"ONLINE","u2":"OFFLINE","u":"OFFLINE","u4":"IDLE","u5":"DND"}}"#;

    fn api_de_membros(recebido: &Recebido) -> Resposta {
        match (recebido.caminho.as_str(), recebido.portador()) {
            ("/api/servers/c1/members", Some("velho")) => Resposta::com(200, MEMBROS),
            (caminho, Some("velho")) if caminho.starts_with("/api/profile/presence?ids=") => {
                Resposta::com(200, PRESENCA)
            }
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn ids_pedidos(recebido: &Recebido) -> Vec<String> {
        recebido
            .caminho
            .split_once("?ids=")
            .map(|(_, ids)| ids.to_string())
            .map(|ids| ids.split(',').map(str::to_string).collect())
            .unwrap_or_default()
    }

    fn membro(id: &str, nome: &str, online: bool) -> Membro {
        Membro {
            id: id.into(),
            nome: nome.into(),
            online,
            cargos: vec![],
            avatar: None,
        }
    }

    fn com_avatar(mut membro: Membro, avatar: &str) -> Membro {
        membro.avatar = Some(avatar.to_owned());
        membro
    }

    fn com_cargos(mut membro: Membro, cargos: &[&str]) -> Membro {
        membro.cargos = cargos.iter().map(|cargo| (*cargo).to_string()).collect();
        membro
    }

    fn remoto(id: &str, usuario: &str, cargos: &[(&str, &str, i32, bool)]) -> MembroRemoto {
        MembroRemoto {
            user_id: id.into(),
            user: UsuarioDeMembroRemoto {
                username: usuario.into(),
                display_name: None,
                avatar_url: None,
            },
            roles: cargos
                .iter()
                .map(|(cargo, nome, posicao, destaque)| CargoRemoto {
                    id: (*cargo).into(),
                    name: (*nome).into(),
                    position: *posicao,
                    hoist: *destaque,
                })
                .collect(),
        }
    }

    #[tokio::test]
    async fn membros_da_api_viram_grupos_por_cargo_com_os_online_primeiro() {
        let (_serie, servidor) = preparar(api_de_membros).await;
        let esperados = vec![
            GrupoDeMembros {
                titulo: "Bot".into(),
                membros: vec![com_cargos(
                    membro("u5", "Astra", true),
                    &["Bot", "Trickster"],
                )],
            },
            GrupoDeMembros {
                titulo: "Trickster".into(),
                membros: vec![
                    com_avatar(
                        com_cargos(membro("u4", "Beto", true), &["Trickster"]),
                        "https://cdn.exemplo/beto.webp",
                    ),
                    com_avatar(
                        com_cargos(membro("u2", "ana", false), &["Trickster"]),
                        &format!("{}/uploads/ana.webp", servidor.endereco),
                    ),
                ],
            },
            GrupoDeMembros {
                titulo: "Membros".into(),
                membros: vec![membro("u", "Pessoa", true), membro("u1", "Zeca", true)],
            },
        ];
        assert_eq!(listar_membros("c1".into()).await, Ok(esperados));
        let recebidos = servidor.recebidos();
        assert_eq!(recebidos.len(), 2);
        assert_eq!(
            (recebidos[0].metodo.as_str(), recebidos[0].caminho.as_str()),
            ("GET", "/api/servers/c1/members")
        );
        assert_eq!(recebidos[1].metodo, "GET");
        assert_eq!(
            ids_pedidos(&recebidos[1]),
            ["u1", "u2", "u", "u4", "u5"].map(str::to_string)
        );
        assert_eq!(
            recebidos[1]
                .cabecalhos
                .get("x-device-id")
                .map(String::as_str),
            Some(aparelho::identificador())
        );
    }

    #[test]
    fn a_propria_pessoa_conta_como_online_mesmo_com_a_presenca_offline() {
        let presenca = HashMap::from([("u".to_string(), "OFFLINE".to_string())]);
        let grupos = agrupar_membros(vec![remoto("u", "eu", &[])], &presenca, Some("u"));
        assert_eq!(grupos[0].membros, vec![membro("u", "eu", true)]);
        let grupos = agrupar_membros(vec![remoto("u", "eu", &[])], &presenca, Some("outro"));
        assert_eq!(grupos[0].membros, vec![membro("u", "eu", false)]);
    }

    #[test]
    fn cada_estado_de_presenca_menos_offline_conta_como_online() {
        let presenca = HashMap::from([
            ("a".to_string(), "ONLINE".to_string()),
            ("b".to_string(), "IDLE".to_string()),
            ("c".to_string(), "DND".to_string()),
            ("d".to_string(), "OFFLINE".to_string()),
        ]);
        let remotos = ["a", "b", "c", "d", "e"]
            .map(|id| remoto(id, id, &[]))
            .into();
        let estados: Vec<bool> = agrupar_membros(remotos, &presenca, None)[0]
            .membros
            .iter()
            .map(|membro| membro.online)
            .collect();
        assert_eq!(estados, [true, true, true, false, false]);
    }

    #[test]
    fn cargo_sem_destaque_nao_cria_grupo_e_a_pessoa_cai_em_membros() {
        let grupos = agrupar_membros(
            vec![remoto("a", "ana", &[("r1", "Discreto", 7, false)])],
            &HashMap::new(),
            None,
        );
        assert_eq!(grupos.len(), 1);
        assert_eq!(grupos[0].titulo, "Membros");
    }

    #[test]
    fn a_pessoa_fica_no_cargo_de_destaque_de_maior_posicao() {
        let grupos = agrupar_membros(
            vec![remoto(
                "a",
                "ana",
                &[
                    ("r1", "Baixo", 2, true),
                    ("r2", "Alto", 8, true),
                    ("r3", "Maior sem destaque", 20, false),
                ],
            )],
            &HashMap::new(),
            None,
        );
        assert_eq!(grupos.len(), 1);
        assert_eq!(grupos[0].titulo, "Alto");
    }

    #[test]
    fn em_empate_de_posicao_a_pessoa_fica_no_primeiro_cargo_da_lista() {
        let grupos = agrupar_membros(
            vec![remoto(
                "a",
                "ana",
                &[("r1", "Primeiro", 4, true), ("r2", "Segundo", 4, true)],
            )],
            &HashMap::new(),
            None,
        );
        assert_eq!(grupos[0].titulo, "Primeiro");
    }

    #[test]
    fn grupos_saem_do_cargo_mais_alto_para_o_mais_baixo_e_os_sem_cargo_por_ultimo() {
        let grupos = agrupar_membros(
            vec![
                remoto("a", "ana", &[]),
                remoto("b", "beto", &[("r1", "Baixo", 1, true)]),
                remoto("c", "caio", &[("r2", "Alto", 3, true)]),
            ],
            &HashMap::new(),
            None,
        );
        let titulos: Vec<&str> = grupos.iter().map(|grupo| grupo.titulo.as_str()).collect();
        assert_eq!(titulos, ["Alto", "Baixo", "Membros"]);
    }

    #[test]
    fn nomes_iguais_ou_com_caixa_diferente_ordenam_sem_distinguir_maiuscula() {
        let mut ele = remoto("c", "x", &[]);
        ele.user.display_name = Some("Élio".into());
        let grupos = agrupar_membros(
            vec![remoto("a", "Bruno", &[]), remoto("b", "ana", &[]), ele],
            &HashMap::new(),
            None,
        );
        let nomes: Vec<&str> = grupos[0].membros.iter().map(|m| m.nome.as_str()).collect();
        assert_eq!(nomes, ["ana", "Bruno", "Élio"]);
    }

    #[test]
    fn nome_de_exibicao_em_branco_cai_no_nome_de_usuario() {
        let mut vazio = remoto("a", "ana", &[]);
        vazio.user.display_name = Some("   ".into());
        let grupos = agrupar_membros(vec![vazio], &HashMap::new(), None);
        assert_eq!(grupos[0].membros[0].nome, "ana");
    }

    fn grupo(titulo: &str, membros: Vec<Membro>) -> GrupoDeMembros {
        GrupoDeMembros {
            titulo: titulo.into(),
            membros,
        }
    }

    fn lista_de_presenca() -> Vec<GrupoDeMembros> {
        vec![
            grupo(
                "Alto",
                vec![membro("d", "Dani", true), membro("e", "Edu", false)],
            ),
            grupo(
                "Membros",
                vec![
                    membro("b", "Beto", true),
                    membro("a", "ana", false),
                    membro("z", "Zeca", false),
                ],
            ),
        ]
    }

    fn nomes_do_grupo(grupos: &[GrupoDeMembros], posicao: usize) -> Vec<(&str, bool)> {
        grupos[posicao]
            .membros
            .iter()
            .map(|m| (m.nome.as_str(), m.online))
            .collect()
    }

    #[test]
    fn quem_fica_online_sobe_para_a_frente_do_grupo_pela_ordem_de_nome() {
        let grupos = com_presenca(lista_de_presenca(), "a", true, None);
        assert_eq!(
            nomes_do_grupo(&grupos, 1),
            [("ana", true), ("Beto", true), ("Zeca", false)]
        );
    }

    #[test]
    fn quem_fica_offline_desce_para_depois_dos_online() {
        let grupos = com_presenca(lista_de_presenca(), "b", false, None);
        assert_eq!(
            nomes_do_grupo(&grupos, 1),
            [("ana", false), ("Beto", false), ("Zeca", false)]
        );
    }

    #[test]
    fn a_presenca_mexe_so_no_grupo_da_pessoa() {
        let grupos = com_presenca(lista_de_presenca(), "e", true, None);
        assert_eq!(nomes_do_grupo(&grupos, 0), [("Dani", true), ("Edu", true)]);
        assert_eq!(grupos[1], lista_de_presenca()[1]);
    }

    #[test]
    fn presenca_de_quem_nao_esta_na_lista_nao_muda_nada() {
        assert_eq!(
            com_presenca(lista_de_presenca(), "fantasma", true, None),
            lista_de_presenca()
        );
    }

    #[test]
    fn a_minha_presenca_e_ignorada_porque_eu_estou_sempre_online() {
        let mut grupos = lista_de_presenca();
        grupos[1].membros[0].id = "u".into();
        assert_eq!(com_presenca(grupos.clone(), "u", false, Some("u")), grupos);
    }

    fn perfil_de(pessoa: &str, nome: &str, avatar: Option<&str>) -> PerfilAoVivo {
        PerfilAoVivo {
            pessoa: pessoa.into(),
            nome: nome.into(),
            avatar: avatar.map(str::to_owned),
        }
    }

    #[test]
    fn o_perfil_novo_troca_nome_e_foto_e_reordena_pelo_nome_novo() {
        let grupos = com_perfil(
            lista_de_presenca(),
            &perfil_de("z", "Abel", Some("https://cdn.exemplo/abel.webp")),
        );
        assert_eq!(
            nomes_do_grupo(&grupos, 1),
            [("Beto", true), ("Abel", false), ("ana", false)]
        );
        assert_eq!(
            grupos[1].membros[1].avatar.as_deref(),
            Some("https://cdn.exemplo/abel.webp")
        );
    }

    #[test]
    fn o_perfil_sem_foto_tira_a_foto_do_membro() {
        let mut grupos = lista_de_presenca();
        grupos[0].membros[0].avatar = Some("https://cdn.exemplo/dani.webp".into());
        let grupos = com_perfil(grupos, &perfil_de("d", "Dani", None));
        assert_eq!(grupos[0].membros[0].avatar, None);
    }

    #[test]
    fn o_perfil_mantem_presenca_e_cargos_do_membro() {
        let mut grupos = lista_de_presenca();
        grupos[0].membros[1].cargos = vec!["Guarda".into()];
        let grupos = com_perfil(grupos, &perfil_de("e", "Eduardo", None));
        let edu = &grupos[0].membros[1];
        assert_eq!(
            (edu.nome.as_str(), edu.online, edu.cargos.clone()),
            ("Eduardo", false, vec!["Guarda".to_owned()])
        );
    }

    #[test]
    fn o_perfil_mexe_so_no_grupo_da_pessoa() {
        let grupos = com_perfil(lista_de_presenca(), &perfil_de("e", "Eduardo", None));
        assert_eq!(grupos[1], lista_de_presenca()[1]);
    }

    #[test]
    fn perfil_de_quem_nao_esta_na_lista_nao_muda_nada() {
        assert_eq!(
            com_perfil(lista_de_presenca(), &perfil_de("fantasma", "Outro", None)),
            lista_de_presenca()
        );
    }

    #[test]
    fn o_meu_perfil_vale_porque_o_meu_nome_tambem_aparece_na_lista() {
        let grupos = com_perfil(lista_de_presenca(), &perfil_de("b", "Roberto", None));
        assert_eq!(grupos[1].membros[0].nome, "Roberto");
    }

    #[test]
    fn mesmo_perfil_repetido_nao_muda_a_lista() {
        let perfil = perfil_de("a", "Aninha", Some("https://cdn.exemplo/a.webp"));
        let uma_vez = com_perfil(lista_de_presenca(), &perfil);
        assert_eq!(com_perfil(uma_vez.clone(), &perfil), uma_vez);
    }

    #[test]
    fn mesma_presenca_repetida_nao_muda_a_lista() {
        let uma_vez = com_presenca(lista_de_presenca(), "a", true, None);
        assert_eq!(com_presenca(uma_vez.clone(), "a", true, None), uma_vez);
    }

    #[tokio::test]
    async fn o_involucro_le_a_minha_sessao_para_ignorar_a_minha_presenca() {
        let (_serie, _servidor) = preparar(api_de_membros).await;
        let mut grupos = lista_de_presenca();
        grupos[1].membros[0].id = "u".into();
        assert_eq!(aplicar_presenca(grupos.clone(), "u".into(), false), grupos);
        let ana = aplicar_presenca(grupos, "a".into(), true);
        assert!(ana[1].membros.iter().any(|m| m.id == "a" && m.online));
    }

    #[tokio::test]
    async fn presenca_vai_em_blocos_de_200_e_junta_as_respostas() {
        let muitos: Vec<String> = (0..450)
            .map(|i| {
                format!(
                    r#"{{"userId":"u{i}","user":{{"username":"p{i}","displayName":null}},"roles":[]}}"#
                )
            })
            .collect();
        let corpo_dos_membros = format!(r#"{{"data":[{}]}}"#, muitos.join(","));
        let (_serie, servidor) =
            preparar(
                move |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/servers/c1/members", Some("velho")) => {
                        Resposta::com(200, &corpo_dos_membros)
                    }
                    (caminho, Some("velho"))
                        if caminho.starts_with("/api/profile/presence?ids=") =>
                    {
                        let ids = ids_pedidos(recebido);
                        let online: Vec<String> =
                            ids.iter().map(|id| format!(r#""{id}":"ONLINE""#)).collect();
                        Resposta::com(200, &format!(r#"{{"data":{{{}}}}}"#, online.join(",")))
                    }
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        let grupos = listar_membros("c1".into()).await.unwrap();
        let tamanhos: Vec<usize> = servidor
            .recebidos()
            .iter()
            .skip(1)
            .map(|recebido| ids_pedidos(recebido).len())
            .collect();
        assert_eq!(tamanhos, [200, 200, 50]);
        assert_eq!(grupos[0].membros.len(), 450);
        assert!(grupos[0].membros.iter().all(|membro| membro.online));
    }

    #[tokio::test]
    async fn membro_com_id_estranho_fica_offline_e_nao_entra_no_pedido_de_presenca() {
        let (_serie, servidor) = preparar(|recebido| {
            match (recebido.caminho.as_str(), recebido.portador()) {
                ("/api/servers/c1/members", Some("velho")) => Resposta::com(
                    200,
                    r#"{"data":[
                        {"userId":"u1","user":{"username":"ana","displayName":null},"roles":[]},
                        {"userId":"u2&x=1","user":{"username":"beto","displayName":null},"roles":[]}]}"#,
                ),
                (caminho, Some("velho")) if caminho.starts_with("/api/profile/presence?ids=") => {
                    Resposta::com(200, r#"{"data":{"u1":"ONLINE"}}"#)
                }
                _ => Resposta::com(401, RECUSADO),
            }
        })
        .await;
        let grupos = listar_membros("c1".into()).await.unwrap();
        assert_eq!(
            grupos[0].membros,
            vec![membro("u1", "ana", true), membro("u2&x=1", "beto", false)]
        );
        assert_eq!(ids_pedidos(&servidor.recebidos()[1]), ["u1"]);
    }

    #[tokio::test]
    async fn constelacao_sem_membros_nao_pede_presenca() {
        let (_serie, servidor) = preparar(|_| Resposta::com(200, r#"{"data":[]}"#)).await;
        assert_eq!(listar_membros("c1".into()).await, Ok(vec![]));
        assert_eq!(servidor.recebidos().len(), 1);
    }

    #[tokio::test]
    async fn membros_de_constelacao_com_id_estranho_nem_chegam_ao_servidor() {
        let (_serie, servidor) = preparar(api_de_membros).await;
        for id in ["", "c1/../x", "c1?x=1", "c 1"] {
            assert_eq!(
                listar_membros(id.into()).await,
                Err(ErroDeAcesso::DadosInvalidos),
                "id {id:?}"
            );
        }
        assert!(servidor.recebidos().is_empty());
    }

    #[tokio::test]
    async fn membros_de_constelacao_negada_viram_erro_do_servidor_e_mantem_a_sessao() {
        let (_serie, servidor) = preparar(|_| Resposta::com(403, RECUSADO)).await;
        assert_eq!(
            listar_membros("c1".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 0);
        assert!(usuario_atual().is_some());
    }

    #[tokio::test]
    async fn falha_na_presenca_derruba_a_lista_inteira_em_vez_de_mostrar_todos_offline() {
        let (_serie, _servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/servers/c1/members", Some("velho")) => Resposta::com(200, MEMBROS),
                    _ => Resposta::com(500, RECUSADO),
                },
            )
            .await;
        assert_eq!(
            listar_membros("c1".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[tokio::test]
    async fn membros_com_acesso_vencido_renovam_e_repetem_so_o_que_falhou() {
        let (_serie, servidor) =
            preparar(
                |recebido| match (recebido.caminho.as_str(), recebido.portador()) {
                    ("/api/servers/c1/members", Some("novo")) => Resposta::com(200, MEMBROS),
                    (caminho, Some("novo"))
                        if caminho.starts_with("/api/profile/presence?ids=") =>
                    {
                        Resposta::com(200, PRESENCA)
                    }
                    ("/api/auth/refresh", Some("renovacao-velha")) => Resposta::com(200, RENOVADOS),
                    _ => Resposta::com(401, RECUSADO),
                },
            )
            .await;
        assert_eq!(listar_membros("c1".into()).await.map(|g| g.len()), Ok(3));
        assert_eq!(servidor.quantos("GET", "/api/servers/c1/members"), 2);
        assert_eq!(servidor.quantos("POST", "/api/auth/refresh"), 1);
    }

    #[tokio::test]
    async fn resposta_de_membros_sem_o_usuario_vira_erro_do_servidor() {
        let (_serie, _servidor) =
            preparar(|_| Resposta::com(200, r#"{"data":[{"userId":"u1","roles":[]}]}"#)).await;
        assert_eq!(
            listar_membros("c1".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
    }

    #[test]
    fn os_cargos_do_membro_vao_do_de_maior_posicao_ao_de_menor_inclusive_os_sem_destaque() {
        let grupos = agrupar_membros(
            vec![remoto(
                "a",
                "ana",
                &[
                    ("r1", "Baixo", 2, true),
                    ("r2", "Discreto", 9, false),
                    ("r3", "Alto", 8, true),
                ],
            )],
            &HashMap::new(),
            None,
        );
        assert_eq!(grupos[0].membros[0].cargos, ["Discreto", "Alto", "Baixo"]);
    }

    #[test]
    fn membro_sem_cargo_fica_com_a_lista_de_cargos_vazia() {
        let grupos = agrupar_membros(vec![remoto("a", "ana", &[])], &HashMap::new(), None);
        assert!(grupos[0].membros[0].cargos.is_empty());
    }
}
