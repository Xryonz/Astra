import 'package:astra_app/l10n/textos.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AbaSobre extends StatelessWidget {
  const AbaSobre({super.key, required this.versao});

  final String versao;

  @override
  Widget build(BuildContext context) => GrupoDeConfiguracao(
    children: [LinhaDeConfiguracao(rotulo: Textos.of(context).configuracoesSobreVersao, valor: versao)],
  );
}
