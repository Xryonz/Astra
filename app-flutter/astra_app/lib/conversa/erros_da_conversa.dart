import 'package:astra_app/conversa/anexos_a_enviar.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/envio_de_anexos.dart' show MotivoDaFalha;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;

String mensagemDoErroDeEnvio(Textos textos, ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.dadosInvalidos => textos.conversaErroEnvioDadosInvalidos,
  ErroDeAcesso.credenciais => textos.conversaErroEnvioSessao,
  ErroDeAcesso.muitasTentativas => textos.conversaErroEnvioMuitas,
  ErroDeAcesso.semConexao || ErroDeAcesso.servidor || ErroDeAcesso.recusado => mensagemDoErro(textos, erro),
};

String mensagemDaFalhaNoEnvio(Textos textos, Object erro) => switch (erro) {
  FalhaNoEnvioDeAnexo(:final motivo, :final nome) => mensagemDoMotivoDeAnexo(textos, motivo, nome),
  ErroDeAcesso() => mensagemDoErroDeEnvio(textos, erro),
  _ => mensagemDoErroDeEnvio(textos, ErroDeAcesso.servidor),
};

String mensagemDoMotivoDeAnexo(Textos textos, MotivoDaFalha motivo, String nome) => switch (motivo) {
  MotivoDaFalha.dadosInvalidos => mensagemDoErroDeEnvio(textos, ErroDeAcesso.dadosInvalidos),
  MotivoDaFalha.credenciais => mensagemDoErroDeEnvio(textos, ErroDeAcesso.credenciais),
  MotivoDaFalha.muitasTentativas => mensagemDoErroDeEnvio(textos, ErroDeAcesso.muitasTentativas),
  MotivoDaFalha.semConexao => mensagemDoErroDeEnvio(textos, ErroDeAcesso.semConexao),
  MotivoDaFalha.servidor => mensagemDoErroDeEnvio(textos, ErroDeAcesso.servidor),
  MotivoDaFalha.recusado => mensagemDoErroDeEnvio(textos, ErroDeAcesso.recusado),
  MotivoDaFalha.arquivoIndisponivel => textos.conversaErroAnexoIndisponivel(nome),
  MotivoDaFalha.arquivoGrande => textos.conversaErroAnexoGrande(nome),
  MotivoDaFalha.tipoNaoPermitido => textos.conversaErroAnexoTipo(nome),
  MotivoDaFalha.arquivosDemais => textos.conversaErroAnexosDemais,
};

String mensagemDoErroDeExclusao(Textos textos, ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.credenciais => textos.conversaErroExclusaoSessao,
  ErroDeAcesso.muitasTentativas => textos.conversaErroExclusaoMuitas,
  ErroDeAcesso.semConexao => mensagemDoErro(textos, erro),
  ErroDeAcesso.dadosInvalidos ||
  ErroDeAcesso.servidor ||
  ErroDeAcesso.recusado => mensagemDoErro(textos, ErroDeAcesso.servidor),
};

String mensagemDoErroDeFixacao(Textos textos, ErroDeAcesso erro, {required bool fixando}) => switch (erro) {
  ErroDeAcesso.recusado => fixando ? textos.conversaErroFixarSemPermissao : textos.conversaErroDesafixarSemPermissao,
  ErroDeAcesso.credenciais => textos.conversaErroFixacaoSessao,
  ErroDeAcesso.muitasTentativas => textos.conversaErroFixacaoMuitas,
  ErroDeAcesso.semConexao => mensagemDoErro(textos, erro),
  ErroDeAcesso.dadosInvalidos || ErroDeAcesso.servidor => mensagemDoErro(textos, ErroDeAcesso.servidor),
};
