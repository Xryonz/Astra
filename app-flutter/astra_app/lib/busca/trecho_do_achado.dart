import 'dart:math';

import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _margemAntesDoTermo = 24;
const _reticencias = '…';
const _segundaMetadeDoPar = 0xDC00;
const _mascaraDoPar = 0xFC00;

typedef ParteDoTrecho = ({String texto, bool destaque});

List<ParteDoTrecho> partesDoTrecho(String conteudo, String termo) {
  final plano = conteudo.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (termo.isEmpty) return [(texto: plano, destaque: false)];
  final padrao = RegExp(RegExp.escape(termo), caseSensitive: false, unicode: true);
  final primeiro = padrao.firstMatch(plano);
  if (primeiro == null) return [(texto: plano, destaque: false)];
  var inicio = max(0, primeiro.start - _margemAntesDoTermo);
  if (inicio > 0 && (plano.codeUnitAt(inicio) & _mascaraDoPar) == _segundaMetadeDoPar) inicio++;
  final partes = <ParteDoTrecho>[if (inicio > 0) (texto: _reticencias, destaque: false)];
  var cursor = inicio;
  for (final achado in padrao.allMatches(plano, inicio)) {
    if (achado.start > cursor) partes.add((texto: plano.substring(cursor, achado.start), destaque: false));
    partes.add((texto: achado.group(0)!, destaque: true));
    cursor = achado.end;
  }
  if (cursor < plano.length) partes.add((texto: plano.substring(cursor), destaque: false));
  return partes;
}

class TrechoDoAchado extends StatelessWidget {
  const TrechoDoAchado({super.key, required this.conteudo, required this.termo});

  final String conteudo;
  final String termo;

  @override
  Widget build(BuildContext context) {
    final tema = context.tema;
    final destaque = TextStyle(color: tema.text1, backgroundColor: tema.accentDim);
    return Text.rich(
      TextSpan(
        children: [
          for (final parte in partesDoTrecho(conteudo, termo))
            TextSpan(text: parte.texto, style: parte.destaque ? destaque : null),
        ],
      ),
      style: tema.rotulo,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}
