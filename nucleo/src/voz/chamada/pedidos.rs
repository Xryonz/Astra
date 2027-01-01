use super::{Chamada, Credenciais, Fabrica, Pedido};
use crate::voz::protocolo::Comando;

impl<F: Fabrica, C: Credenciais> Chamada<F, C> {
    pub(super) fn pedido(&mut self, pedido: Pedido) {
        match pedido {
            Pedido::Entrar(canal) => self.entrar(canal),
            Pedido::Sair => self.sair(),
            Pedido::Mudo(mudo) => {
                if !mudo && self.estado.surdo {
                    self.estado.surdo = false;
                    self.comandar(Comando::Surdo(false));
                }
                self.definir_mudo(mudo);
                self.publicar();
            }
            Pedido::Surdo(surdo) => {
                if surdo == self.estado.surdo {
                    return;
                }
                if surdo {
                    self.mudo_antes_de_ensurdecer = self.estado.mudo;
                }
                self.estado.surdo = surdo;
                self.comandar(Comando::Surdo(surdo));
                let mudo = surdo || self.mudo_antes_de_ensurdecer;
                if mudo != self.estado.mudo {
                    self.definir_mudo(mudo);
                }
                self.publicar();
            }
            Pedido::Silenciar { pessoa, silenciado } => {
                let mudou = if silenciado {
                    self.silenciados.insert(pessoa.clone())
                } else {
                    self.silenciados.remove(&pessoa)
                };
                if mudou {
                    self.comandar(Comando::Silenciar { pessoa, silenciado });
                    self.publicar();
                }
            }
            Pedido::Aparelhos(novos) => {
                for comando in novos.comandos_desde(&self.escolhidos) {
                    self.comandar(comando);
                }
                self.escolhidos = novos;
            }
        }
    }

    fn definir_mudo(&mut self, mudo: bool) {
        self.estado.mudo = mudo;
        self.estado.eu_falando &= !mudo;
        self.comandar(Comando::Mudo(mudo));
    }
}
