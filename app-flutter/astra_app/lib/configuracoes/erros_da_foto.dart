import 'package:astra_app/configuracoes/erros_do_perfil.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/foto_de_perfil.dart' show ErroDaFoto;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;

String mensagemDoErroDaFoto(Textos textos, Object erro) => switch (erro) {
  ErroDaFoto.arquivoGrande => textos.configuracoesFotoErroGrande,
  ErroDaFoto.formatoNaoSuportado => textos.configuracoesFotoErroFormato,
  ErroDaFoto.imagemRecusada => textos.configuracoesFotoErroImagem,
  ErroDaFoto.arquivoIndisponivel => textos.configuracoesFotoErroArquivo,
  ErroDaFoto.dadosInvalidos => textos.configuracoesFotoErroEnquadramento,
  ErroDaFoto.credenciais => mensagemDoErroDoPerfil(textos, ErroDeAcesso.credenciais),
  ErroDaFoto.muitasTentativas => mensagemDoErroDoPerfil(textos, ErroDeAcesso.muitasTentativas),
  ErroDaFoto.semConexao => mensagemDoErroDoPerfil(textos, ErroDeAcesso.semConexao),
  _ => mensagemDoErroDoPerfil(textos, ErroDeAcesso.servidor),
};
