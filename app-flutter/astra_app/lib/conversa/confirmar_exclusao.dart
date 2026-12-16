import 'package:astra_app/l10n/textos.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

Future<bool> confirmarExclusao(BuildContext context) {
  final textos = Textos.of(context);
  return pedirConfirmacao(
    context,
    titulo: textos.conversaApagarTitulo,
    texto: textos.conversaApagarTexto,
    rotuloDeConfirmar: textos.conversaApagar,
    rotuloDeCancelar: textos.conversaCancelar,
  );
}
