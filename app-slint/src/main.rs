mod canais;
mod conversa;
mod exemplo;

use canais::Lista;
use conversa::Conversa;
use slint::fontique_012::fontique::GenericFamily;
use slint::{ComponentHandle, ModelRc, Timer, VecModel};
use std::cell::RefCell;
use std::rc::Rc;
use std::time::Duration;

slint::include_modules!();

fn main() -> Result<(), slint::PlatformError> {
    let tela = Principal::new()?;
    preferir_emoji_colorido();
    let conversa = Rc::new(RefCell::new(Conversa::nova(exemplo::mensagens())));
    let lista = Rc::new(RefCell::new(Lista::nova(exemplo::categorias())));
    let membros = exemplo::membros();

    tela.set_constelacoes(ModelRc::new(VecModel::from(exemplo::constelacoes())));
    tela.set_online(membros.iter().filter(|membro| membro.online).count() as i32);
    tela.set_membros(ModelRc::new(VecModel::from(membros)));
    tela.set_eu(exemplo::eu());
    tela.set_mensagens(conversa.borrow().modelo());
    tela.set_grupos(lista.borrow().modelo());
    abrir_canal(&tela, "geral", &mut lista.borrow_mut());

    let fraca = tela.as_weak();
    tela.on_constelacao_escolhida(move |indice| {
        if let Some(tela) = fraca.upgrade() {
            tela.set_constelacao(indice);
        }
    });

    let fraca = tela.as_weak();
    let dos_canais = lista.clone();
    tela.on_canal_escolhido(move |id| {
        if let Some(tela) = fraca.upgrade() {
            abrir_canal(&tela, &id, &mut dos_canais.borrow_mut());
        }
    });

    let fraca = tela.as_weak();
    tela.on_alternar_categoria(move |indice| {
        if let Some(tela) = fraca.upgrade() {
            let mut lista = lista.borrow_mut();
            let categoria = &mut lista.categorias[indice as usize];
            categoria.recolhida = !categoria.recolhida;
            lista.atualizar(&tela.get_canal());
        }
    });

    tela.set_digitando(exemplo::digitando().into());
    ligar_acoes(&tela, &conversa);

    let fraca = tela.as_weak();
    tela.on_enviar(move |texto| {
        let texto = texto.trim();
        let Some(tela) = fraca.upgrade() else {
            return;
        };
        if texto.is_empty() {
            return;
        }
        let acoes = tela.global::<Acoes>();
        let respondendo = acoes.get_respondendo();
        acoes.set_respondendo(Default::default());
        let resposta = (!respondendo.is_empty()).then(|| respondendo.to_string());
        let nova = exemplo::enviada(&conversa.borrow(), texto, resposta);
        conversa.borrow_mut().enviar(nova);
        tela.invoke_ir_para_o_fim();
    });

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
        acoes.set_respondendo(Default::default());
        acoes.set_editando(Default::default());
        canal.nao_lidas = 0;
        tela.set_titulo(canal.nome.clone());
        tela.set_canal(canal.id.clone());
        lista.atualizar(id);
    }
}

fn ligar_acoes(tela: &Principal, conversa: &Rc<RefCell<Conversa>>) {
    let acoes = tela.global::<Acoes>();
    acoes.on_limitar(|texto| conversa::limitar(&texto).into());

    let das_opcoes = conversa.clone();
    acoes.on_opcoes_de(move |id| ModelRc::new(VecModel::from(das_opcoes.borrow().opcoes(&id))));

    let das_fixadas = conversa.clone();
    acoes.on_fixadas_agora(move || ModelRc::new(VecModel::from(das_fixadas.borrow().fixadas())));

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
    let Some(mensagem) = conversa.borrow().mensagem(id).cloned() else {
        return;
    };
    match acao {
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
        "copiar-id" => tela.invoke_copiar(id.into()),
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
        }
    });
}
