import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;

String mensagemDoErroDeEnvio(Textos textos, ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.dadosInvalidos => textos.conversaErroEnvioDadosInvalidos,
  ErroDeAcesso.credenciais => textos.conversaErroEnvioSessao,
  ErroDeAcesso.muitasTentativas => textos.conversaErroEnvioMuitas,
  ErroDeAcesso.semConexao || ErroDeAcesso.servidor || ErroDeAcesso.recusado => mensagemDoErro(textos, erro),
};

String mensagemDoErroDeExclusao(Textos textos, ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.credenciais => textos.conversaErroExclusaoSessao,
  ErroDeAcesso.muitasTentativas => textos.conversaErroExclusaoMuitas,
  ErroDeAcesso.semConexao => mensagemDoErro(textos, erro),
  ErroDeAcesso.dadosInvalidos ||
  ErroDeAcesso.servidor ||
  ErroDeAcesso.recusado => mensagemDoErro(textos, ErroDeAcesso.servidor),
};
