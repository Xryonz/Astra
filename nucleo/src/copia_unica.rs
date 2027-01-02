use std::fs::{self, File, OpenOptions, TryLockError};
use std::io::{Read, Write};
use std::net::{Ipv4Addr, TcpListener, TcpStream};
use std::path::Path;
use std::thread;
use std::time::Duration;

use crate::aparelho::pasta_do_aplicativo;

const TRAVA: &str = "copia.trava";
const PORTA: &str = "copia.porta";
const CHAMADO: u8 = b'a';
const TENTATIVAS: u32 = 20;
const PAUSA: Duration = Duration::from_millis(150);

pub struct Copia {
    _trava: Option<File>,
}

pub fn abrir_copia(ao_chamar: impl Fn() + Send + 'static) -> Option<Copia> {
    abrir_em(&pasta_do_aplicativo(), ao_chamar)
}

fn abrir_em(pasta: &Path, ao_chamar: impl Fn() + Send + 'static) -> Option<Copia> {
    let _ = fs::create_dir_all(pasta);
    let Ok(trava) = OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(pasta.join(TRAVA))
    else {
        return Some(Copia { _trava: None });
    };
    match trava.try_lock() {
        Ok(()) => {
            escutar(pasta, ao_chamar);
            Some(Copia {
                _trava: Some(trava),
            })
        }
        Err(TryLockError::WouldBlock) => {
            chamar(pasta);
            None
        }
        Err(TryLockError::Error(_)) => Some(Copia { _trava: None }),
    }
}

fn escutar(pasta: &Path, ao_chamar: impl Fn() + Send + 'static) {
    let Ok(ouvinte) = TcpListener::bind((Ipv4Addr::LOCALHOST, 0)) else {
        return;
    };
    let Ok(endereco) = ouvinte.local_addr() else {
        return;
    };
    if fs::write(pasta.join(PORTA), endereco.port().to_string()).is_err() {
        return;
    }
    thread::spawn(move || {
        for mut ligacao in ouvinte.incoming().flatten() {
            let mut recado = [0];
            let _ = ligacao.set_read_timeout(Some(PAUSA));
            if ligacao.read_exact(&mut recado).is_ok() && recado[0] == CHAMADO {
                ao_chamar();
            }
        }
    });
}

fn chamar(pasta: &Path) {
    for _ in 0..TENTATIVAS {
        let porta = fs::read_to_string(pasta.join(PORTA))
            .ok()
            .and_then(|texto| texto.trim().parse::<u16>().ok());
        let entregue = porta
            .and_then(|porta| TcpStream::connect((Ipv4Addr::LOCALHOST, porta)).ok())
            .is_some_and(|mut ligacao| ligacao.write_all(&[CHAMADO]).is_ok());
        if entregue {
            return;
        }
        thread::sleep(PAUSA);
    }
}

#[cfg(test)]
mod testes {
    use std::sync::mpsc;

    use super::*;

    #[test]
    fn a_segunda_copia_chama_a_primeira_e_desiste_ate_ela_sair() {
        let pasta = std::env::temp_dir().join(format!("astra-copia-{}", uuid::Uuid::new_v4()));
        let (avisar, chamados) = mpsc::channel();
        let primeira = abrir_em(&pasta, move || {
            let _ = avisar.send(());
        });
        assert!(primeira.is_some());
        assert!(abrir_em(&pasta, || {}).is_none());
        assert_eq!(chamados.recv_timeout(Duration::from_secs(5)), Ok(()));
        drop(primeira);
        let depois = abrir_em(&pasta, || {});
        let _ = fs::remove_dir_all(&pasta);
        assert!(depois.is_some());
    }
}
