mod anexos;
mod aparelhos;
mod bandeja;
mod busca;
mod canais;
mod colar;
mod conta;
mod conversa;
mod dados;
mod estrelas;
mod exemplo;
mod fonte;
mod fotos;
mod miniaturas;
mod recorte;
mod seletor;
mod tocador;

use anexos::{Anexo, Anexos, Pendentes};
use canais::Lista;
use conversa::Conversa;
use miniaturas::Miniaturas;
use slint::fontique_012::fontique::GenericFamily;
use slint::{ComponentHandle, Image, ModelRc, Timer, VecModel};
use std::cell::RefCell;
use std::path::PathBuf;
use std::rc::Rc;
use std::time::Duration;
use tocador::Tocador;

slint::include_modules!();

struct Anexacao {
    pendentes: Pendentes,
    de_exemplo: bool,
    tocador: Option<Tocador>,
    miniaturas: Miniaturas,
    escolhendo: bool,
}

fn main() -> Result<(), slint::PlatformError> {
    anexos::escutar_o_seletor();
    let tela = Principal::new()?;
    let exemplo = std::env::var_os("ASTRA_EXEMPLO").is_some();
    let chamada = tela.as_weak();
    let copia = (!exemplo).then(|| {
        astra_nucleo::copia_unica::abrir_copia(move || {
            let _ = chamada.upgrade_in_event_loop(|tela| bandeja::mostrar(&tela));
        })
    });
    if matches!(copia, Some(None)) {
        return Ok(());
    }
    slint::set_xdg_app_id("astra")?;
    preferir_emoji_colorido();
    let conversa = Rc::new(RefCell::new(Conversa::nova(
        exemplo.then(exemplo::mensagens).unwrap_or_default(),
    )));
    let lista = Rc::new(RefCell::new(Lista::nova(
        exemplo.then(exemplo::categorias).unwrap_or_default(),
    )));
    let anexacao = Rc::new(RefCell::new(Anexacao {
        pendentes: Pendentes::default(),
        de_exemplo: exemplo,
        tocador: None,
        miniaturas: Miniaturas::new(tela.as_weak(), |tela, chave, miniatura| {
            tela.global::<Acoes>()
                .invoke_miniatura_chegou(chave, miniatura);
        }),
        escolhendo: false,
    }));
    fotos::ligar(&tela);
    let estrelas = estrelas::ligar(&tela);
    if exemplo {
        estrelas
            .borrow_mut()
            .receber(exemplo::grupos(), Some(exemplo::EU.into()));
        estrelas.borrow().mostrar_contagem(&tela);
    }
    let constelacoes = exemplo.then(exemplo::constelacoes).unwrap_or_default();

    tela.set_constelacoes(ModelRc::new(VecModel::from(constelacoes)));
    tela.set_mensagens(conversa.borrow().modelo());
    tela.set_grupos(lista.borrow().modelo());
    abrir_canal(&tela, "geral", &mut lista.borrow_mut());

    let fraca = tela.as_weak();
    tela.on_constelacao_escolhida(move |indice| {
        if let Some(tela) = fraca.upgrade() {
            tela.set_constelacao(indice);
            tela.global::<Dados>().invoke_carregar_constelacao(indice);
        }
    });

    let fraca = tela.as_weak();
    let dos_canais = lista.clone();
    let do_canal = anexacao.clone();
    tela.on_canal_escolhido(move |id| {
        if let Some(tela) = fraca.upgrade() {
            if abrir_palco(&tela, &id, &dos_canais) {
                return;
            }
            let anterior = tela.get_canal();
            abrir_canal(&tela, &id, &mut dos_canais.borrow_mut());
            if tela.get_canal() != anterior {
                largar_pendentes(&tela, &mut do_canal.borrow_mut());
            }
            if tela.get_canal() == id {
                tela.global::<Dados>().invoke_carregar_canal(id);
            }
        }
    });

    let fraca = tela.as_weak();
    let da_troca = anexacao.clone();
    tela.on_conversa_trocou(move || {
        if let Some(tela) = fraca.upgrade() {
            largar_pendentes(&tela, &mut da_troca.borrow_mut());
        }
    });

    let fraca = tela.as_weak();
    let para_recolher = lista.clone();
    tela.on_alternar_categoria(move |indice| {
        if let Some(tela) = fraca.upgrade() {
            let mut lista = para_recolher.borrow_mut();
            let categoria = &mut lista.categorias[indice as usize];
            categoria.recolhida = !categoria.recolhida;
            let palco = tela.global::<Voz>().get_palco();
            let aberto = if palco.is_empty() {
                tela.get_canal()
            } else {
                palco
            };
            lista.atualizar(&aberto);
        }
    });

    let _motor = if exemplo {
        tela.set_eu(exemplo::eu());
        tela.set_digitando(exemplo::digitando().into());
        conta::mostrar_exemplo(&tela);
        ligar_envio_de_exemplo(&tela, &conversa, &anexacao);
        None
    } else {
        let motor = conta::ligar(&tela).map_err(|erro| erro.to_string())?;
        fonte::ligar_rede(motor.handle().clone());
        dados::ligar(
            &tela,
            motor.handle().clone(),
            conversa.clone(),
            lista.clone(),
            anexacao.borrow().pendentes.clone(),
            estrelas,
        );
        Some(motor)
    };
    ligar_acoes(&tela, &conversa);
    seletor::ligar(&tela);
    ligar_anexos(&tela, &conversa, &anexacao);
    let _bandeja = (!exemplo).then(|| bandeja::ligar(&tela));

    let fraca = tela.as_weak();
    Timer::single_shot(Duration::from_millis(50), move || {
        if let Some(tela) = fraca.upgrade() {
            tela.invoke_ir_para_o_fim();
        }
    });

    tela.run()
}

fn preferir_emoji_colorido() {
    let mut fontes = slint::fontique_012::shared_collection();
    let Some(emoji) = fontes.family_id("Noto Color Emoji") else {
        return;
    };
    let mut familias: Vec<_> = fontes
        .generic_families(GenericFamily::SansSerif)
        .take(1)
        .collect();
    familias.push(emoji);
    for generica in [
        GenericFamily::SansSerif,
        GenericFamily::SystemUi,
        GenericFamily::UiSansSerif,
    ] {
        fontes.set_generic_families(generica, familias.iter().copied());
    }
}

fn abrir_canal(tela: &Principal, id: &str, lista: &mut Lista) {
    let canal = lista
        .categorias
        .iter_mut()
        .flat_map(|categoria| categoria.canais.iter_mut())
        .find(|canal| canal.id == id && !canal.voz);
    if let Some(canal) = canal {
        let acoes = tela.global::<Acoes>();
        acoes.set_camada(Default::default());
        if !tela.global::<Dados>().get_ao_servidor() {
            acoes.set_respondendo(Default::default());
        }
        acoes.set_editando(Default::default());
        canal.nao_lidas = 0;
        tela.set_titulo(canal.nome.clone());
        tela.set_canal(canal.id.clone());
        acoes.set_pedir_caixa(acoes.get_pedir_caixa().wrapping_add(1));
        lista.atualizar(id);
    }
}

fn abrir_palco(tela: &Principal, id: &str, lista: &RefCell<Lista>) -> bool {
    let sala = lista.borrow().canal(id).filter(|canal| canal.voz).cloned();
    let voz = tela.global::<Voz>();
    let Some(sala) = sala else {
        voz.set_palco(Default::default());
        return false;
    };
    tela.global::<Acoes>().set_camada(Default::default());
    voz.set_palco(sala.id.clone());
    lista.borrow().atualizar(&sala.id);
    if tela.global::<Dados>().get_ao_servidor() {
        voz.invoke_mudou_o_palco();
    } else {
        voz.set_nome_do_palco(sala.nome);
        voz.set_cartoes(sala.presentes);
    }
    true
}

fn largar_pendentes(tela: &Principal, anexacao: &mut Anexacao) {
    parar_animacao(tela, anexacao);
    if anexacao.de_exemplo {
        anexacao.pendentes.borrow_mut().clear();
        anexos::mostrar(tela, &[], None);
    }
}

fn ligar_anexos(
    tela: &Principal,
    conversa: &Rc<RefCell<Conversa>>,
    anexacao: &Rc<RefCell<Anexacao>>,
) {
    let acoes = tela.global::<Acoes>();

    let fraca = tela.as_weak();
    let dos_anexos = anexacao.clone();
    let da_conversa = conversa.clone();
    acoes.on_miniatura(move |chave, _versao| {
        let mut anexacao = dos_anexos.borrow_mut();
        if let Some(miniatura) = anexacao.miniaturas.guardada(&chave) {
            return miniatura;
        }
        let (Some(tela), Ok(conversa)) = (fraca.upgrade(), da_conversa.try_borrow()) else {
            return Miniatura::default();
        };
        if let Some(anexo) = conversa.anexo(&chave) {
            let caixa = caixa_na_tela(&tela);
            anexacao.miniaturas.pedir(&chave, anexo.previa(), caixa);
        }
        Miniatura::default()
    });

    let fraca = tela.as_weak();
    let dos_anexos = anexacao.clone();
    acoes.on_miniatura_chegou(move |chave, miniatura| {
        dos_anexos
            .borrow_mut()
            .miniaturas
            .guardar(&chave, miniatura);
        if let Some(tela) = fraca.upgrade() {
            redesenhar_figuras(&tela);
        }
    });

    let fraca = tela.as_weak();
    let dos_anexos = anexacao.clone();
    let da_conversa = conversa.clone();
    acoes.on_acionar_anexo(move |chave| {
        let anexo = da_conversa.borrow().anexo(&chave).cloned();
        if let (Some(tela), Some(anexo)) = (fraca.upgrade(), anexo) {
            acionar(&tela, &mut dos_anexos.borrow_mut(), &anexo);
        }
    });

    let fraca = tela.as_weak();
    let dos_anexos = anexacao.clone();
    let da_conversa = conversa.clone();
    acoes.on_quadro_chegou(move |chave, quadro| {
        let Some(tela) = fraca.upgrade() else {
            return;
        };
        let mut anexacao = dos_anexos.borrow_mut();
        if anexacao
            .tocador
            .as_ref()
            .is_none_or(|tocador| tocador.chave != chave.as_str())
        {
            return;
        }
        if da_conversa.borrow().anexo(&chave).is_none() {
            parar_animacao(&tela, &mut anexacao);
            return;
        }
        let acoes = tela.global::<Acoes>();
        acoes.set_quadro(quadro);
        acoes.set_tocando(chave);
    });

    let fraca = tela.as_weak();
    let dos_anexos = anexacao.clone();
    let da_conversa = conversa.clone();
    acoes.on_liberar_figura(move || {
        let Some(tela) = fraca.upgrade() else {
            return;
        };
        tela.global::<Acoes>().set_figura_aberta(Image::default());
        let mut anexacao = dos_anexos.borrow_mut();
        let ampliado = anexacao.tocador.as_ref().filter(|tocador| tocador.inteiro);
        let anexo =
            ampliado.and_then(|tocador| da_conversa.borrow().anexo(&tocador.chave).cloned());
        if let Some(anexo) = anexo {
            let caixa = Some(caixa_na_tela(&tela));
            let tocador = tocar_na_conversa(&tela, &anexo, caixa);
            anexacao.tocador = Some(tocador);
        }
    });

    let da_conversa = conversa.clone();
    acoes.on_abrir_fora(move |chave| {
        if let Some(anexo) = da_conversa.borrow().anexo(&chave) {
            anexos::abrir_fora(&anexo.caminho);
        }
    });

    let fraca = tela.as_weak();
    let dos_anexos = anexacao.clone();
    acoes.on_anexar(move || {
        if let Some(tela) = fraca.upgrade() {
            escolher_arquivos(&tela, dos_anexos.clone());
        }
    });

    let fraca = tela.as_weak();
    let dos_anexos = anexacao.clone();
    acoes.on_colar(move || {
        fraca
            .upgrade()
            .is_some_and(|tela| colar_anexos(&tela, &mut dos_anexos.borrow_mut()))
    });

    let fraca = tela.as_weak();
    let dos_anexos = anexacao.clone();
    acoes.on_remover_anexo(move |indice| {
        let pendentes = dos_anexos.borrow().pendentes.clone();
        let indice = indice as usize;
        if indice < pendentes.borrow().len() {
            pendentes.borrow_mut().remove(indice);
        }
        if let Some(tela) = fraca.upgrade() {
            anexos::mostrar(&tela, &pendentes.borrow(), None);
        }
    });
}

fn redesenhar_figuras(tela: &Principal) {
    let acoes = tela.global::<Acoes>();
    acoes.set_versao_das_imagens(acoes.get_versao_das_imagens().wrapping_add(1));
}

fn caixa_na_tela(tela: &Principal) -> (u32, u32) {
    let escala = tela.window().scale_factor();
    (
        (anexos::CAIXA.0 as f32 * escala).round() as u32,
        (anexos::CAIXA.1 as f32 * escala).round() as u32,
    )
}

fn parar_animacao(tela: &Principal, anexacao: &mut Anexacao) {
    anexacao.tocador = None;
    let acoes = tela.global::<Acoes>();
    acoes.set_tocando(Default::default());
    acoes.set_quadro(Default::default());
}

fn tocar_na_conversa(tela: &Principal, anexo: &Anexo, caixa: Option<(u32, u32)>) -> Tocador {
    Tocador::ligar(
        tela.as_weak(),
        &anexo.chave,
        anexo.inteira(),
        caixa,
        |tela, chave, quadro| {
            tela.global::<Acoes>().invoke_quadro_chegou(chave, quadro);
        },
    )
}

fn acionar(tela: &Principal, anexacao: &mut Anexacao, anexo: &Anexo) {
    let acoes = tela.global::<Acoes>();
    let miniatura = anexacao
        .miniaturas
        .guardada(&anexo.chave)
        .unwrap_or_default();
    if !anexo.imagem() || miniatura.falhou {
        anexos::abrir_fora(&anexo.caminho);
        acoes.invoke_devolver_foco();
        return;
    }
    let animada = miniatura.anima && !tela.global::<Tema>().get_movimento_reduzido();
    let ja_toca = anexacao
        .tocador
        .as_ref()
        .is_some_and(|tocador| tocador.chave == anexo.chave);
    if animada && !ja_toca {
        let caixa = Some(caixa_na_tela(tela));
        let tocador = tocar_na_conversa(tela, anexo, caixa);
        anexacao.tocador = Some(tocador);
        acoes.invoke_devolver_foco();
        return;
    }
    if anexo.figurinha() {
        acoes.invoke_devolver_foco();
        return;
    }
    acoes.set_figura_aberta(miniatura.figura);
    if animada {
        let tocador = tocar_na_conversa(tela, anexo, None);
        anexacao.tocador = Some(tocador);
    } else {
        anexacao
            .miniaturas
            .pedir_inteira(&anexo.chave, anexo.inteira());
    }
    let (largura, altura) = anexo.dimensoes.unwrap_or_default();
    acoes.set_largura_aberta(largura as i32);
    acoes.set_altura_aberta(altura as i32);
    acoes.set_aberta(anexo.chave.as_str().into());
    acoes.set_nome_aberto(anexo.nome.as_str().into());
    acoes.set_camada("imagem".into());
}

fn escolher_arquivos(tela: &Principal, anexacao: Rc<RefCell<Anexacao>>) {
    if std::mem::replace(&mut anexacao.borrow_mut().escolhendo, true) {
        return;
    }
    let janela = tela.window().window_handle();
    let canal = tela.get_canal();
    let fraca = tela.as_weak();
    let escolha = async move {
        let escolhidos = rfd::AsyncFileDialog::new()
            .set_title("Anexar arquivos")
            .set_parent(&janela)
            .pick_files()
            .await;
        anexacao.borrow_mut().escolhendo = false;
        let Some(tela) = fraca.upgrade() else {
            return;
        };
        let falhou = anexos::seletor_falhou();
        if tela.get_canal() != canal {
            return;
        }
        match escolhidos {
            Some(arquivos) => {
                let caminhos: Vec<PathBuf> = arquivos
                    .iter()
                    .map(|arquivo| arquivo.path().to_path_buf())
                    .collect();
                juntar_arquivos(&tela, &mut anexacao.borrow_mut(), caminhos);
            }
            None if falhou => {
                let aviso = "Não foi possível abrir o seletor de arquivos".to_string();
                let pendentes = anexacao.borrow().pendentes.clone();
                anexos::mostrar(&tela, &pendentes.borrow(), Some(aviso));
            }
            None => {}
        }
        let acoes = tela.global::<Acoes>();
        acoes.set_pedir_caixa(acoes.get_pedir_caixa() + 1);
    };
    let _ = slint::spawn_local(escolha);
}

fn colar_anexos(tela: &Principal, anexacao: &mut Anexacao) -> bool {
    match colar::ler() {
        colar::Colado::Arquivos(caminhos) => juntar_arquivos(tela, anexacao, caminhos),
        colar::Colado::Imagem(png) => {
            let momento = chrono::Utc::now().timestamp_millis();
            let aviso = anexos::juntar_imagem(&mut anexacao.pendentes.borrow_mut(), png, momento);
            anexos::mostrar(tela, &anexacao.pendentes.borrow(), aviso);
        }
        colar::Colado::Nada => return false,
    }
    true
}

fn juntar_arquivos(tela: &Principal, anexacao: &mut Anexacao, caminhos: Vec<PathBuf>) {
    let aviso = anexos::juntar(&mut anexacao.pendentes.borrow_mut(), caminhos);
    anexos::mostrar(tela, &anexacao.pendentes.borrow(), aviso);
}

fn ligar_envio_de_exemplo(
    tela: &Principal,
    conversa: &Rc<RefCell<Conversa>>,
    anexacao: &Rc<RefCell<Anexacao>>,
) {
    let fraca = tela.as_weak();
    let conversa = conversa.clone();
    let anexacao = anexacao.clone();
    tela.on_enviar(move |texto| {
        let texto = texto.trim();
        let Some(tela) = fraca.upgrade() else {
            return;
        };
        if texto.is_empty() && anexacao.borrow().pendentes.borrow().is_empty() {
            return;
        }
        let acoes = tela.global::<Acoes>();
        let respondendo = acoes.get_respondendo();
        acoes.set_respondendo(Default::default());
        let resposta = (!respondendo.is_empty()).then(|| respondendo.to_string());
        let anexos = Anexos::new(anexacao.borrow().pendentes.take());
        anexos::mostrar(&tela, &[], None);
        let nova = exemplo::enviada(&conversa.borrow(), texto, resposta, anexos);
        conversa.borrow_mut().enviar(nova);
        tela.invoke_ir_para_o_fim();
    });
}

fn ligar_acoes(tela: &Principal, conversa: &Rc<RefCell<Conversa>>) {
    let acoes = tela.global::<Acoes>();
    acoes.on_limitar(|texto| conversa::limitar(&texto).into());

    let das_opcoes = conversa.clone();
    acoes.on_opcoes_de(move |id| ModelRc::new(VecModel::from(das_opcoes.borrow().opcoes(&id))));

    let das_fixadas = conversa.clone();
    acoes.on_fixadas_agora(move || ModelRc::new(VecModel::from(das_fixadas.borrow().fixadas())));

    let das_carregadas = conversa.clone();
    acoes.on_carregada(move |id| das_carregadas.borrow().posicao(&id).is_some());

    let da_edicao = conversa.clone();
    acoes.on_salvar(move |id, texto| da_edicao.borrow_mut().editar(&id, &texto));

    let fraca = tela.as_weak();
    let conversa = conversa.clone();
    acoes.on_agir(move |acao, id| {
        if let Some(tela) = fraca.upgrade() {
            agir(&tela, &conversa, &acao, &id);
        }
    });
}

fn agir(tela: &Principal, conversa: &Rc<RefCell<Conversa>>, acao: &str, id: &str) {
    let acoes = tela.global::<Acoes>();
    if acao == "copiar-id" {
        tela.invoke_copiar(id.into());
        return;
    }
    if acao == "silenciar" || acao == "ouvir" {
        astra_nucleo::api::voz::silenciar_pessoa(id.into(), acao == "silenciar");
        return;
    }
    let Some(mensagem) = conversa.borrow().mensagem(id).cloned() else {
        return;
    };
    match acao {
        "perfil" => acoes.invoke_abrir_perfil(
            FichaDePerfil {
                inicial: conversa::inicial(&mensagem.autor).into(),
                pessoa: mensagem.autor_id.into(),
                nome: mensagem.autor.into(),
                foto: mensagem.foto.into(),
                eu: mensagem.minha,
                ..Default::default()
            },
            acoes.get_x(),
            acoes.get_y(),
            acoes.get_pelo_teclado(),
            false,
        ),
        "responder" => {
            acoes.set_respondendo_a(mensagem.autor.into());
            acoes.set_respondendo(id.into());
        }
        "editar" => {
            acoes.set_rascunho(mensagem.texto.into());
            acoes.set_editando(id.into());
        }
        "original" => {
            if let Some(original) = mensagem.resposta {
                saltar(tela, &conversa.borrow(), &original);
            }
        }
        "ir" => saltar(tela, &conversa.borrow(), id),
        "copiar-texto" => tela.invoke_copiar(mensagem.texto.into()),
        "fixar" => conversa.borrow_mut().alternar_fixada(id),
        "confirmar-apagar" => apagar_com_saida(tela, conversa.clone(), mensagem.id),
        _ => {}
    }
}

fn saltar(tela: &Principal, conversa: &Conversa, id: &str) {
    if let Some(indice) = conversa.posicao(id) {
        tela.global::<Acoes>().set_realcada(id.into());
        tela.invoke_ir_para(indice as i32);
    }
}

fn apagar_com_saida(tela: &Principal, conversa: Rc<RefCell<Conversa>>, id: String) {
    let acoes = tela.global::<Acoes>();
    acoes.set_apagando(id.as_str().into());
    if acoes.get_respondendo() == id.as_str() {
        acoes.set_respondendo(Default::default());
    }
    if acoes.get_editando() == id.as_str() {
        acoes.set_editando(Default::default());
    }
    let saida = if tela.global::<Tema>().get_movimento_reduzido() {
        Duration::ZERO
    } else {
        Duration::from_millis(200)
    };
    let fraca = tela.as_weak();
    Timer::single_shot(saida, move || {
        conversa.borrow_mut().apagar(&id);
        if let Some(tela) = fraca.upgrade() {
            tela.global::<Acoes>().set_apagando(Default::default());
            let dados = tela.global::<Dados>();
            dados.set_novas(conversa.borrow().nao_vistas() as i32);
            if conversa.borrow().ultima().is_none() {
                dados.set_conversa("vazio".into());
            }
        }
    });
}
