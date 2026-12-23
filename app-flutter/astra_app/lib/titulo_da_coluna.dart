import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class TituloDaColuna extends StatelessWidget {
  const TituloDaColuna({super.key, required this.titulo, this.acao});

  final String titulo;
  final Widget? acao;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: Medidas.alvoMinimo,
    child: Row(
      children: [
        Expanded(
          child: Text(titulo, style: context.tema.rotulo, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        ?acao,
      ],
    ),
  );
}
