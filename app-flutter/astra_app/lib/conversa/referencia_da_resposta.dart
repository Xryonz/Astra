import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/mensagens.dart' show Referencia;
import 'package:astra_ui/astra_ui.dart';

ReferenciaDaMensagem? referenciaDaResposta(Textos textos, Referencia? referencia, Set<String> apagadas) {
  if (referencia == null) return null;
  final apagada = referencia.resumo.isEmpty || apagadas.contains(referencia.id);
  final resumo = apagada ? textos.conversaOriginalApagado : referencia.resumo;
  return ReferenciaDaMensagem(
    autor: referencia.autor,
    resumo: resumo,
    rotulo: textos.conversaEmRespostaA(referencia.autor, resumo),
  );
}
