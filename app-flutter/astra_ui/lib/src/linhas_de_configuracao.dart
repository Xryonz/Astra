import 'package:flutter/widgets.dart';

import 'superficie.dart';
import 'tema.dart';
import 'tokens.dart';

class GrupoDeConfiguracao extends StatelessWidget {
  const GrupoDeConfiguracao({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Cartao(
    raio: Raios.painelDeMenu,
    respiro: const EdgeInsets.symmetric(vertical: Espacos.respiroDoMenu),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
  );
}

class LinhaDeConfiguracao extends StatelessWidget {
  const LinhaDeConfiguracao({super.key, required this.rotulo, required this.valor});

  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Medidas.alturaDaLinhaDeConfiguracao),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Espacos.respiroDoDialogo, vertical: Espacos.campoY),
        child: Row(
          children: [
            Text(rotulo, style: context.tema.corpo.copyWith(color: context.tema.text2), maxLines: 1),
            const SizedBox(width: Espacos.cartaoX),
            Expanded(
              child: Text(
                valor,
                style: context.tema.corpo,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
