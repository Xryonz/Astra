import 'package:flutter/widgets.dart';

import 'item.dart';
import 'tema.dart';
import 'tokens.dart';

class ReferenciaDaMensagem {
  const ReferenciaDaMensagem({
    required this.autor,
    required this.resumo,
    required this.rotulo,
    this.aoIrParaOriginal,
    this.rotuloDeIrParaOriginal,
  }) : assert((aoIrParaOriginal == null) == (rotuloDeIrParaOriginal == null));

  final String autor;
  final String resumo;
  final String rotulo;
  final VoidCallback? aoIrParaOriginal;
  final String? rotuloDeIrParaOriginal;
}

class MiniCartaoDeReferencia extends StatelessWidget {
  const MiniCartaoDeReferencia({super.key, required this.referencia});

  final ReferenciaDaMensagem referencia;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: Medidas.alvoMinimo),
    child: ItemDeLista(
      compacto: true,
      aoToque: referencia.aoIrParaOriginal,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: referencia.autor,
              style: context.tema.rotulo.copyWith(color: context.tema.text1),
            ),
            TextSpan(text: '  ${referencia.resumo}', style: context.tema.apoio),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}
