use std::path::Path;

use reqwest::Method;
use serde::Deserialize;
use serde_json::{json, Map, Value};

use crate::acesso::{autenticada, ler_dados, pedido};
use crate::api::preferencias::{caminho_do_arquivo, gravar, ler, Preferencias};
use crate::api::sessao::ErroDeAcesso;

const ROTA: &str = "/api/profile/preferences";
const CHAVE_DO_DESTAQUE: &str = "accent";
const CHAVE_DO_FUNDO: &str = "bg";
const MARCA_DO_TEMA_CONFERIDO: &str = "temaConferido";
const LIMITE_DO_SACO: usize = 4096;
const DESTAQUE_ANTIGO_DE_FABRICA: &str = "white";
const FUNDO_ANTIGO_DE_FABRICA: &str = "void";

#[derive(Deserialize)]
struct RespostaDoSaco {
    preferences: Map<String, Value>,
}

async fn ler_saco() -> Result<Map<String, Value>, ErroDeAcesso> {
    let resposta = autenticada(|acesso| pedido(Method::GET, ROTA).bearer_auth(acesso)).await?;
    let saco: RespostaDoSaco = ler_dados(resposta).await?;
    Ok(saco.preferences)
}

fn texto_da_chave<'a>(saco: &'a Map<String, Value>, chave: &str) -> Option<&'a str> {
    saco.get(chave)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|texto| !texto.is_empty())
}

fn tema_escolhido(saco: &Map<String, Value>) -> Option<(&str, &str)> {
    let destaque = texto_da_chave(saco, CHAVE_DO_DESTAQUE)?;
    let fundo = texto_da_chave(saco, CHAVE_DO_FUNDO)?;
    let padrao_antigo_sem_marca = !saco.contains_key(MARCA_DO_TEMA_CONFERIDO)
        && destaque == DESTAQUE_ANTIGO_DE_FABRICA
        && fundo == FUNDO_ANTIGO_DE_FABRICA;
    (!padrao_antigo_sem_marca).then_some((destaque, fundo))
}

fn gravar_tema(arquivo: &Path, destaque: &str, fundo: &str) -> Result<bool, ErroDeAcesso> {
    let atuais = ler(arquivo);
    if atuais.destaque == destaque && atuais.fundo == fundo {
        return Ok(false);
    }
    let novas = Preferencias {
        destaque: destaque.to_owned(),
        fundo: fundo.to_owned(),
        ..atuais
    };
    gravar(arquivo, &novas).map_err(|_| ErroDeAcesso::Servidor)?;
    Ok(true)
}

async fn adotar_em(arquivo: &Path) -> Result<bool, ErroDeAcesso> {
    let antes = ler(arquivo);
    let saco = ler_saco().await?;
    let agora = ler(arquivo);
    let escolhido_durante_a_leitura =
        (antes.destaque, antes.fundo) != (agora.destaque, agora.fundo);
    let Some((destaque, fundo)) = tema_escolhido(&saco).filter(|_| !escolhido_durante_a_leitura)
    else {
        return Ok(false);
    };
    gravar_tema(arquivo, destaque, fundo)
}

pub async fn adotar_tema_da_conta() -> Result<bool, ErroDeAcesso> {
    adotar_em(&caminho_do_arquivo()).await
}

pub async fn enviar_tema_para_a_conta(destaque: String, fundo: String) -> Result<(), ErroDeAcesso> {
    let mut saco = ler_saco().await?;
    saco.insert(CHAVE_DO_DESTAQUE.to_owned(), Value::String(destaque));
    saco.insert(CHAVE_DO_FUNDO.to_owned(), Value::String(fundo));
    saco.insert(MARCA_DO_TEMA_CONFERIDO.to_owned(), Value::Bool(true));
    let tamanho = serde_json::to_string(&saco).map_or(usize::MAX, |texto| texto.len());
    if tamanho > LIMITE_DO_SACO {
        return Err(ErroDeAcesso::DadosInvalidos);
    }
    let corpo = json!({ "preferences": saco });
    let resposta =
        autenticada(|acesso| pedido(Method::PATCH, ROTA).bearer_auth(acesso).json(&corpo)).await?;
    ler_dados::<Value>(resposta).await.map(|_| ())
}

#[cfg(test)]
mod testes {
    use std::env;
    use std::fs;
    use std::path::PathBuf;

    use super::*;
    use crate::acesso::apoio::*;
    use crate::servidor_falso::{Recebido, Resposta};

    fn arquivo_do_teste(nome: &str) -> PathBuf {
        env::temp_dir()
            .join(format!("astra-tema-da-conta-{}-{nome}", std::process::id()))
            .join("preferencias.json")
    }

    fn limpar(arquivo: &Path) {
        if let Some(pasta) = arquivo.parent() {
            let _ = fs::remove_dir_all(pasta);
        }
    }

    fn api_da_conta(saco: &'static str) -> impl Fn(&Recebido) -> Resposta {
        move |recebido| match (
            recebido.metodo.as_str(),
            recebido.caminho.as_str(),
            recebido.portador(),
        ) {
            ("GET", ROTA, Some("velho")) => Resposta::com(200, saco),
            ("PATCH", ROTA, Some("velho")) => Resposta::com(200, r#"{"data":{"preferences":{}}}"#),
            _ => Resposta::com(401, RECUSADO),
        }
    }

    fn saco_da_conta(conteudo: &str) -> &'static str {
        Box::leak(format!(r#"{{"data":{{"preferences":{conteudo}}}}}"#).into_boxed_str())
    }

    fn corpo_do_patch(servidor: &crate::servidor_falso::ServidorFalso) -> Value {
        let enviados: Vec<_> = servidor
            .recebidos()
            .into_iter()
            .filter(|recebido| recebido.metodo == "PATCH")
            .collect();
        assert_eq!(enviados.len(), 1);
        serde_json::from_str(&enviados[0].corpo).unwrap()
    }

    #[tokio::test]
    async fn tema_diferente_na_conta_vira_o_do_aparelho_sem_escrever_na_conta() {
        let arquivo = arquivo_do_teste("adota");
        let conta = saco_da_conta(r#"{"accent":"gold","bg":"navy","temaConferido":true}"#);
        let (_serie, servidor) = preparar(api_da_conta(conta)).await;
        assert_eq!(adotar_em(&arquivo).await, Ok(true));
        let guardadas = ler(&arquivo);
        assert_eq!(
            (guardadas.destaque.as_str(), guardadas.fundo.as_str()),
            ("gold", "navy")
        );
        assert_eq!(servidor.quantos("PATCH", ROTA), 0);
        limpar(&arquivo);
    }

    #[tokio::test]
    async fn adotar_preserva_as_outras_preferencias_do_aparelho() {
        let arquivo = arquivo_do_teste("preserva");
        gravar(
            &arquivo,
            &Preferencias {
                reduzir_movimento: true,
                ..ler(&arquivo)
            },
        )
        .unwrap();
        let conta = saco_da_conta(r#"{"accent":"gold","bg":"navy"}"#);
        let (_serie, _servidor) = preparar(api_da_conta(conta)).await;
        assert_eq!(adotar_em(&arquivo).await, Ok(true));
        assert!(ler(&arquivo).reduzir_movimento);
        limpar(&arquivo);
    }

    #[tokio::test]
    async fn tema_igual_ao_do_aparelho_nao_cria_nem_muda_arquivo() {
        let arquivo = arquivo_do_teste("igual");
        let conta = saco_da_conta(r#"{"accent":"neutral-white","bg":"neutral-black"}"#);
        let (_serie, _servidor) = preparar(api_da_conta(conta)).await;
        assert_eq!(adotar_em(&arquivo).await, Ok(false));
        assert!(!arquivo.exists());
        limpar(&arquivo);
    }

    #[tokio::test]
    async fn conta_sem_tema_ou_com_so_um_dos_dois_mantem_o_aparelho() {
        for conteudo in [
            r#"{}"#,
            r#"{"accent":"gold"}"#,
            r#"{"accent":"gold","bg":"  "}"#,
            r#"{"accent":5,"bg":"navy"}"#,
        ] {
            let arquivo = arquivo_do_teste("sem-tema");
            let (_serie, _servidor) = preparar(api_da_conta(saco_da_conta(conteudo))).await;
            assert_eq!(adotar_em(&arquivo).await, Ok(false), "{conteudo}");
            assert!(!arquivo.exists(), "{conteudo}");
            limpar(&arquivo);
        }
    }

    #[tokio::test]
    async fn padrao_antigo_sem_marca_nao_conta_como_escolha_e_com_marca_conta() {
        let sem_marca = saco_da_conta(r#"{"accent":"white","bg":"void"}"#);
        let com_marca = saco_da_conta(r#"{"accent":"white","bg":"void","temaConferido":true}"#);
        for (conta, esperado) in [(sem_marca, false), (com_marca, true)] {
            let arquivo = arquivo_do_teste("antigo");
            let (_serie, _servidor) = preparar(api_da_conta(conta)).await;
            assert_eq!(adotar_em(&arquivo).await, Ok(esperado), "{conta}");
            limpar(&arquivo);
        }
    }

    #[tokio::test]
    async fn tema_escolhido_enquanto_a_conta_era_lida_nao_e_sobrescrito() {
        let arquivo = arquivo_do_teste("escolha-no-meio");
        let no_meio = arquivo.clone();
        let conta = saco_da_conta(r#"{"accent":"gold","bg":"navy"}"#);
        let (_serie, _servidor) = preparar(move |recebido| {
            gravar_tema(&no_meio, "teal", "forest").unwrap();
            api_da_conta(conta)(recebido)
        })
        .await;
        assert_eq!(adotar_em(&arquivo).await, Ok(false));
        assert_eq!(ler(&arquivo).destaque, "teal");
        limpar(&arquivo);
    }

    #[tokio::test]
    async fn id_desconhecido_da_conta_e_guardado_como_veio() {
        let arquivo = arquivo_do_teste("desconhecido");
        let conta = saco_da_conta(r#"{"accent":"verde-do-futuro","bg":"neutral-black"}"#);
        let (_serie, _servidor) = preparar(api_da_conta(conta)).await;
        assert_eq!(adotar_em(&arquivo).await, Ok(true));
        assert_eq!(ler(&arquivo).destaque, "verde-do-futuro");
        limpar(&arquivo);
    }

    #[tokio::test]
    async fn falha_ao_ler_a_conta_deixa_o_aparelho_como_estava() {
        let arquivo = arquivo_do_teste("falha");
        let (_serie, _servidor) = preparar(|_| Resposta::com(500, r#"{"error":"falhou"}"#)).await;
        assert_eq!(adotar_em(&arquivo).await, Err(ErroDeAcesso::Servidor));
        assert!(!arquivo.exists());
        limpar(&arquivo);
    }

    #[tokio::test]
    async fn enviar_troca_o_tema_e_preserva_todas_as_outras_chaves_da_conta() {
        let conta = saco_da_conta(
            r#"{"accent":"gold","bg":"void","notificacoes":{"som":false,"salas":[1,2]},"limite":3}"#,
        );
        let (_serie, servidor) = preparar(api_da_conta(conta)).await;
        assert_eq!(
            enviar_tema_para_a_conta("teal".into(), "forest".into()).await,
            Ok(())
        );
        let esperado = json!({"preferences": {
            "accent": "teal", "bg": "forest", "temaConferido": true,
            "notificacoes": {"som": false, "salas": [1, 2]}, "limite": 3,
        }});
        assert_eq!(corpo_do_patch(&servidor), esperado);
    }

    #[tokio::test]
    async fn enviar_com_a_conta_vazia_cria_so_as_tres_chaves_do_tema() {
        let (_serie, servidor) = preparar(api_da_conta(saco_da_conta("{}"))).await;
        assert!(enviar_tema_para_a_conta("teal".into(), "forest".into())
            .await
            .is_ok());
        let esperado =
            json!({"preferences": {"accent": "teal", "bg": "forest", "temaConferido": true}});
        assert_eq!(corpo_do_patch(&servidor), esperado);
    }

    #[tokio::test]
    async fn enviar_sem_conseguir_ler_a_conta_nao_escreve_nada() {
        let (_serie, servidor) = preparar(|_| Resposta::com(500, r#"{"error":"falhou"}"#)).await;
        assert_eq!(
            enviar_tema_para_a_conta("teal".into(), "forest".into()).await,
            Err(ErroDeAcesso::Servidor)
        );
        assert_eq!(servidor.quantos("PATCH", ROTA), 0);
    }

    #[tokio::test]
    async fn enviar_com_o_saco_grande_demais_nao_chega_a_escrever() {
        let enorme = format!(r#"{{"lixo":"{}"}}"#, "x".repeat(LIMITE_DO_SACO));
        let (_serie, servidor) = preparar(api_da_conta(saco_da_conta(&enorme))).await;
        assert_eq!(
            enviar_tema_para_a_conta("teal".into(), "forest".into()).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
        assert_eq!(servidor.quantos("PATCH", ROTA), 0);
    }

    #[tokio::test]
    async fn enviar_recusado_pelo_servidor_devolve_o_erro() {
        let (_serie, _servidor) = preparar(|recebido| match recebido.metodo.as_str() {
            "GET" => Resposta::com(200, r#"{"data":{"preferences":{}}}"#),
            _ => Resposta::com(400, r#"{"error":"invalido"}"#),
        })
        .await;
        assert_eq!(
            enviar_tema_para_a_conta("teal".into(), "forest".into()).await,
            Err(ErroDeAcesso::DadosInvalidos)
        );
    }
}
