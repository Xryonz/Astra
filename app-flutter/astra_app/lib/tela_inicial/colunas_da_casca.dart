import 'dart:math';

import 'package:astra_app/tela_inicial/coluna.dart' show larguraDaColunaLateral;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _larguraDaColunaDeMembros = 280.0;

class ColunasDaCasca extends StatelessWidget {
  const ColunasDaCasca({super.key, required this.lateral, required this.barraDeVoz, this.conversa, this.membros});

  final Widget lateral;
  final Widget barraDeVoz;
  final Widget? conversa;
  final Widget? membros;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, area) {
      final espaco = conversa == null ? area.maxWidth : (area.maxWidth - Espacos.respiroDoDialogo) / 2;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: min(larguraDaColunaLateral, espaco),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Align(alignment: Alignment.topLeft, child: lateral),
                ),
                barraDeVoz,
              ],
            ),
          ),
          if (conversa case final conversa?) ...[
            const SizedBox(width: Espacos.respiroDoDialogo),
            Expanded(child: conversa),
          ] else if (membros != null)
            const Spacer(),
          if (membros case final membros?) ...[
            const SizedBox(width: Espacos.respiroDoDialogo),
            SizedBox(
              width: _larguraDaColunaDeMembros,
              child: Align(alignment: Alignment.topLeft, child: membros),
            ),
          ],
        ],
      );
    },
  );
}
