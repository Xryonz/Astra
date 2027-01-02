use super::Leitura;
use crate::canais::espelhar;
use crate::conversa::inicial;
use crate::{Acoes, Dados, Presente, Principal, Voz};
use astra_nucleo::api::sessao;
use astra_nucleo::api::voz::{
    ensurdecer, entrar_na_voz, sair_da_voz, silenciar_microfone, EstadoDaVoz, FaseDaVoz,
    MotivoDaFalhaDaVoz,
};
use astra_nucleo::api::voz_ao_vivo::{ler_presenca_de_voz, PresencaDeVoz};
use slint::{ComponentHandle, ModelRc, VecModel};
use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::rc::Rc;

const SEM_NOME: &str = "Alguém";

#[derive(Default)]
pub(super) struct Salas {
    estado: Option<EstadoDaVoz>,
    pessoas: BTreeMap<String, BTreeSet<String>>,
    nomes: HashMap<String, String>,
    fotos: HashMap<String, String>,
    cartoes: Rc<VecModel<Presente>>,
}

struct Eu {
    id: String,
    nome: String,
}

fn presentes(salas: &Salas, sala: &str, eu: &Eu) -> Vec<Presente> {
    let um = |id: &str, falando: bool, mudo: bool, surdo: bool, silenciado: bool| {
        let sou_eu = id == eu.id;
        let nome = if sou_eu {
            eu.nome.as_str()
        } else {
            salas.nomes.get(id).map_or(SEM_NOME, String::as_str)
        };
        Presente {
            pessoa: id.into(),
            nome: nome.into(),
            inicial: inicial(nome).into(),
            foto: salas.fotos.get(id).map_or("", String::as_str).into(),
            eu: sou_eu,
            falando,
            mudo,
            surdo,
            silenciado,
        }
    };
    let a_minha = salas.estado.as_ref().filter(|estado| {
        matches!(estado.fase, FaseDaVoz::NaSala | FaseDaVoz::Voltando)
            && estado.canal.as_deref() == Some(sala)
    });
    let pela_presenca = salas
        .pessoas
        .get(sala)
        .into_iter()
        .flatten()
        .filter(|id| a_minha.is_none() || **id != eu.id)
        .map(|id| um(id, false, false, false, false));
    let mut presentes: Vec<Presente> = match a_minha {
        None => pela_presenca.collect(),
        Some(estado) => {
            let eu_mesmo = um(&eu.id, estado.eu_falando, estado.mudo, estado.surdo, false);
            let os_outros: Vec<Presente> =
                if estado.fase == FaseDaVoz::Voltando && estado.participantes.is_empty() {
                    pela_presenca.collect()
                } else {
                    estado
                        .participantes
                        .iter()
                        .filter(|pessoa| pessoa.id != eu.id)
                        .map(|pessoa| {
                            um(
                                &pessoa.id,
                                pessoa.falando,
                                pessoa.mudo,
                                pessoa.surdo,
                                pessoa.silenciado,
                            )
                        })
                        .collect()
                };
            std::iter::once(eu_mesmo).chain(os_outros).collect()
        }
    };
    presentes.sort_by_key(|presente| presente.nome.to_lowercase());
    presentes
}

fn escuta(estado: Option<&EstadoDaVoz>, pessoa: &str) -> &'static str {
    let na_minha_chamada = estado
        .filter(|estado| matches!(estado.fase, FaseDaVoz::NaSala | FaseDaVoz::Voltando))
        .and_then(|estado| estado.participantes.iter().find(|outra| outra.id == pessoa));
    match na_minha_chamada {
        None => "",
        Some(outra) if outra.silenciado => "silenciada",
        Some(_) => "ouvida",
    }
}

fn situacao(estado: &EstadoDaVoz) -> &'static str {
    match estado.fase {
        FaseDaVoz::Fora => "fora",
        FaseDaVoz::Entrando => "entrando",
        FaseDaVoz::NaSala => "na-sala",
        FaseDaVoz::Voltando => "voltando",
        FaseDaVoz::Falhou => "falhou",
    }
}

fn explicar_a_falha(motivo: MotivoDaFalhaDaVoz) -> &'static str {
    match motivo {
        MotivoDaFalhaDaVoz::SemMotor => "O motor de voz não foi encontrado neste computador.",
        MotivoDaFalhaDaVoz::SemCredencial => {
            "O servidor não liberou a sala. Tente de novo em instantes."
        }
        MotivoDaFalhaDaVoz::NaoEntrou => "Não foi possível entrar na sala. Confira a conexão.",
        MotivoDaFalhaDaVoz::SemResposta => "A sala não respondeu. Tente de novo.",
        MotivoDaFalhaDaVoz::Encerrada => "A chamada foi encerrada pelo servidor.",
        MotivoDaFalhaDaVoz::NaoVoltou => "A conexão caiu e não voltou. Entre de novo.",
    }
}

impl Leitura {
    pub(super) fn ligar_as_salas(self: &Rc<Self>, tela: &Principal) {
        let voz = tela.global::<Voz>();
        voz.set_cartoes(ModelRc::from(self.salas.borrow().cartoes.clone()));

        let do_palco = self.clone();
        voz.on_mudou_o_palco(move || {
            do_palco.com_a_tela(|leitura, tela| leitura.pintar_salas(tela));
        });

        let da_escuta = self.clone();
        tela.global::<Dados>().on_escuta_de(move |pessoa| {
            escuta(da_escuta.salas.borrow().estado.as_ref(), &pessoa).into()
        });

        let fraca = self.tela.clone();
        voz.on_entrar(move || {
            if let Some(tela) = fraca.upgrade() {
                entrar_na_voz(tela.global::<Voz>().get_palco().into());
            }
        });
        voz.on_sair(sair_da_voz);

        let fraca = self.tela.clone();
        voz.on_alternar_mudo(move || {
            if let Some(tela) = fraca.upgrade() {
                silenciar_microfone(!tela.global::<Voz>().get_mudo());
            }
        });
        let fraca = self.tela.clone();
        voz.on_alternar_surdo(move || {
            if let Some(tela) = fraca.upgrade() {
                ensurdecer(!tela.global::<Voz>().get_surdo());
            }
        });

        let da_volta = self.clone();
        voz.on_voltar(move || {
            da_volta.com_a_tela(|leitura, tela| leitura.voltar_a_sala(tela));
        });
    }

    fn voltar_a_sala(self: &Rc<Self>, tela: &Principal) {
        let sala = tela.global::<Voz>().get_sala();
        let Some((indice, _)) = self.achar_canal(&sala) else {
            return;
        };
        if usize::try_from(tela.get_constelacao()) != Ok(indice)
            || tela.global::<Dados>().get_nas_diretas()
        {
            self.mostrar_constelacao(tela, indice);
        }
        tela.global::<Acoes>().set_camada(Default::default());
        tela.global::<Voz>().set_palco(sala);
        self.pintar_salas(tela);
    }

    pub(super) fn receber_voz(self: &Rc<Self>, tela: &Principal, estado: EstadoDaVoz) {
        self.salas.borrow_mut().estado = Some(estado);
        self.pintar_salas(tela);
    }

    pub(super) fn receber_presenca_de_voz(self: &Rc<Self>, tela: &Principal, aviso: PresencaDeVoz) {
        let sem_nome = aviso.entrou && !self.salas.borrow().nomes.contains_key(&aviso.pessoa);
        if sem_nome && self.salas_abertas(tela).contains(&aviso.canal) {
            self.carregar_membros(tela);
        }
        {
            let mut salas = self.salas.borrow_mut();
            let pessoas = salas.pessoas.entry(aviso.canal).or_default();
            if aviso.entrou {
                pessoas.insert(aviso.pessoa);
            } else {
                pessoas.remove(&aviso.pessoa);
            }
        }
        self.pintar_salas(tela);
    }

    pub(super) fn carregar_presenca_de_voz(self: &Rc<Self>, tela: &Principal) {
        let pedidas = self.salas_abertas(tela);
        if pedidas.is_empty() {
            return;
        }
        self.buscar(
            ler_presenca_de_voz(pedidas.clone()),
            move |leitura, tela, resposta| {
                let Ok(ocupadas) = resposta else {
                    return;
                };
                {
                    let mut salas = leitura.salas.borrow_mut();
                    for sala in &pedidas {
                        salas.pessoas.remove(sala);
                    }
                    for sala in ocupadas {
                        salas
                            .pessoas
                            .insert(sala.canal, sala.pessoas.into_iter().collect());
                    }
                }
                leitura.pintar_salas(tela);
            },
        );
    }

    pub(super) fn nome_conhecido(&self, pessoa: &str) -> Option<String> {
        self.salas.borrow().nomes.get(pessoa).cloned()
    }

    pub(super) fn lembrar_fichas(&self, fichas: impl Iterator<Item = (String, String, String)>) {
        let mut salas = self.salas.borrow_mut();
        for (id, nome, foto) in fichas {
            salas.fotos.insert(id.clone(), foto);
            salas.nomes.insert(id, nome);
        }
    }

    pub(super) fn esquecer_as_salas(&self, tela: &Principal) {
        let cartoes = self.salas.borrow().cartoes.clone();
        *self.salas.borrow_mut() = Salas {
            cartoes,
            ..Default::default()
        };
        self.pintar_salas(tela);
    }

    fn salas_abertas(&self, tela: &Principal) -> Vec<String> {
        let indice: usize = tela.get_constelacao().try_into().unwrap_or_default();
        self.constelacoes
            .borrow()
            .get(indice)
            .into_iter()
            .flat_map(|constelacao| &constelacao.grupos)
            .flat_map(|grupo| &grupo.canais)
            .filter(|canal| canal.voz)
            .map(|canal| canal.id.clone())
            .collect()
    }

    fn achar_canal(&self, id: &str) -> Option<(usize, String)> {
        self.constelacoes
            .borrow()
            .iter()
            .enumerate()
            .find_map(|(indice, constelacao)| {
                constelacao
                    .grupos
                    .iter()
                    .flat_map(|grupo| &grupo.canais)
                    .find(|canal| canal.id == id)
                    .map(|canal| (indice, canal.nome.clone()))
            })
    }

    pub(super) fn pintar_salas(&self, tela: &Principal) {
        let voz = tela.global::<Voz>();
        let palco = voz.get_palco();
        let eu = Eu {
            id: sessao::usuario_atual()
                .map(|usuario| usuario.id)
                .unwrap_or_default(),
            nome: tela.get_eu().nome.into(),
        };
        let salas = self.salas.borrow();
        let estado = salas.estado.as_ref();
        let sala = estado
            .and_then(|estado| estado.canal.as_deref())
            .unwrap_or_default();
        let nome_do_canal = |id: &str| {
            self.achar_canal(id)
                .map(|(_, nome)| nome)
                .unwrap_or_default()
        };

        voz.set_sala(sala.into());
        voz.set_nome_da_sala(nome_do_canal(sala).into());
        voz.set_nome_do_palco(nome_do_canal(&palco).into());
        voz.set_situacao(estado.map_or("fora", situacao).into());
        voz.set_falha(
            estado
                .and_then(|estado| estado.motivo)
                .map(explicar_a_falha)
                .unwrap_or_default()
                .into(),
        );
        voz.set_mudo(estado.is_some_and(|estado| estado.mudo));
        voz.set_surdo(estado.is_some_and(|estado| estado.surdo));
        tela.invoke_voz_mudou();

        let lista = self.lista.borrow();
        for canal in self.salas_abertas(tela) {
            lista.definir_presentes(&canal, presentes(&salas, &canal, &eu));
        }
        let aberto = if palco.is_empty() {
            tela.get_canal()
        } else {
            palco.clone()
        };
        lista.atualizar(&aberto);
        espelhar(&salas.cartoes, presentes(&salas, &palco, &eu));
    }
}

#[cfg(test)]
mod testes {
    use super::*;
    use astra_nucleo::api::voz::ParticipanteDaVoz;

    fn resumo(presentes: Vec<Presente>) -> Vec<(String, bool, bool, bool)> {
        presentes
            .into_iter()
            .map(|presente| {
                (
                    presente.nome.into(),
                    presente.eu,
                    presente.falando,
                    presente.mudo,
                )
            })
            .collect()
    }

    #[test]
    fn a_minha_sala_vem_do_motor_e_as_outras_da_presenca() {
        let mut salas = Salas::default();
        salas.nomes.insert("o".into(), "Outra".into());
        for sala in ["minha", "alheia"] {
            salas.pessoas.insert(
                sala.into(),
                BTreeSet::from(["o".to_string(), "sem-nome".to_string()]),
            );
        }
        salas.estado = Some(EstadoDaVoz {
            fase: FaseDaVoz::NaSala,
            canal: Some("minha".into()),
            motivo: None,
            participantes: vec![ParticipanteDaVoz {
                id: "o".into(),
                falando: true,
                mudo: false,
                surdo: false,
                silenciado: false,
            }],
            eu_falando: false,
            mudo: true,
            surdo: false,
        });
        let eu = Eu {
            id: "e".into(),
            nome: "Pessoa".into(),
        };
        assert_eq!(
            resumo(presentes(&salas, "minha", &eu)),
            [
                ("Outra".to_string(), false, true, false),
                ("Pessoa".to_string(), true, false, true),
            ]
        );
        assert_eq!(
            resumo(presentes(&salas, "alheia", &eu)),
            [
                (SEM_NOME.to_string(), false, false, false),
                ("Outra".to_string(), false, false, false),
            ]
        );
        assert!(presentes(&salas, "vazia", &eu).is_empty());
        assert_eq!(escuta(salas.estado.as_ref(), "o"), "ouvida");
        assert_eq!(escuta(salas.estado.as_ref(), "sem-nome"), "");
        let mut calada = salas.estado.clone().expect("o estado foi posto acima");
        calada.participantes[0].silenciado = true;
        assert_eq!(escuta(Some(&calada), "o"), "silenciada");

        let estado = salas.estado.as_mut().expect("o estado foi posto acima");
        estado.fase = FaseDaVoz::Voltando;
        estado.participantes.clear();
        assert_eq!(
            resumo(presentes(&salas, "minha", &eu)),
            [
                (SEM_NOME.to_string(), false, false, false),
                ("Outra".to_string(), false, false, false),
                ("Pessoa".to_string(), true, false, true),
            ]
        );
    }
}
