import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;

String mensagemDoErroDoPerfil(Textos textos, Object erro) => switch (erro) {
  ErroDeAcesso.dadosInvalidos => textos.configuracoesPerfilErroDadosInvalidos,
  ErroDeAcesso.credenciais => textos.configuracoesPerfilErroSessao,
  ErroDeAcesso.muitasTentativas => textos.configuracoesPerfilErroMuitas,
  ErroDeAcesso.semConexao => mensagemDoErro(textos, ErroDeAcesso.semConexao),
  _ => mensagemDoErro(textos, ErroDeAcesso.servidor),
};
