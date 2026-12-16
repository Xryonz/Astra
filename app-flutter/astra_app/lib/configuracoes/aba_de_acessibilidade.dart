import 'package:astra_app/l10n/textos.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AbaDeAcessibilidade extends StatelessWidget {
  const AbaDeAcessibilidade({super.key, required this.reduzirMovimento, required this.aoMudarReduzirMovimento});

  final bool reduzirMovimento;
  final ValueChanged<bool> aoMudarReduzirMovimento;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return GrupoDeConfiguracao(
      children: [
        LinhaDeChave(
          rotulo: textos.configuracoesAcessibilidadeReduzirMovimento,
          descricao: textos.configuracoesAcessibilidadeReduzirMovimentoDescricao,
          ligada: reduzirMovimento,
          aoMudar: aoMudarReduzirMovimento,
        ),
      ],
    );
  }
}
