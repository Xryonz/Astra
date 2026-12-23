import 'package:astra_app/l10n/textos.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

void abrirMenuDaMensagem(
  BuildContext context, {
  required Offset posicao,
  required VoidCallback aoResponder,
  VoidCallback? aoEditar,
  VoidCallback? aoApagar,
  VoidCallback? aoFixar,
  bool fixada = false,
}) {
  final textos = Textos.of(context);
  abrirMenuDeContexto(
    context,
    posicao: posicao,
    itens: [
      ItemDeMenu(rotulo: textos.conversaResponder, aoEscolher: aoResponder),
      if (aoFixar != null)
        ItemDeMenu(rotulo: fixada ? textos.conversaDesafixar : textos.conversaFixar, aoEscolher: aoFixar),
      if (aoEditar != null) ItemDeMenu(rotulo: textos.conversaEditar, aoEscolher: aoEditar),
      if (aoApagar != null) ItemDeMenu(rotulo: textos.conversaApagar, perigo: true, aoEscolher: aoApagar),
    ],
  );
}
