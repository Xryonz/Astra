import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/mensagens.dart' show Referencia;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

ReferenciaDaMensagem? referenciaDaResposta(
  Textos textos,
  Referencia? referencia,
  Set<String> apagadas, {
  required Set<String> carregadas,
  required ValueChanged<String> irPara,
}) {
  if (referencia == null) return null;
  final apagada = referencia.resumo.isEmpty || apagadas.contains(referencia.id);
  final resumo = apagada ? textos.conversaOriginalApagado : referencia.resumo;
  final podeIr = carregadas.contains(referencia.id);
  return ReferenciaDaMensagem(
    autor: referencia.autor,
    resumo: resumo,
    rotulo: textos.conversaEmRespostaA(referencia.autor, resumo),
    aoIrParaOriginal: podeIr ? () => irPara(referencia.id) : null,
    rotuloDeIrParaOriginal: podeIr ? textos.conversaIrParaOriginal : null,
  );
}
