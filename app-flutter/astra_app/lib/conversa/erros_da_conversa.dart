import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;

String mensagemDoErroDeEnvio(ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.dadosInvalidos => 'A mensagem está vazia ou passa de 4000 caracteres. Ajuste o texto e tente de novo.',
  ErroDeAcesso.credenciais => 'A sessão terminou. Entre de novo para enviar mensagens.',
  ErroDeAcesso.muitasTentativas => 'Muitas mensagens seguidas. Aguarde alguns segundos e tente de novo.',
  ErroDeAcesso.semConexao || ErroDeAcesso.servidor => mensagemDoErro(erro),
};

String mensagemDoErroDeExclusao(ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.credenciais => 'A sessão terminou. Entre de novo para apagar mensagens.',
  ErroDeAcesso.muitasTentativas => 'Muitas ações seguidas. Aguarde alguns segundos e tente de novo.',
  ErroDeAcesso.semConexao => mensagemDoErro(erro),
  ErroDeAcesso.dadosInvalidos || ErroDeAcesso.servidor => mensagemDoErro(ErroDeAcesso.servidor),
};
