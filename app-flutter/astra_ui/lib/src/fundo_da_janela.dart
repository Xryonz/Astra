import 'package:flutter/widgets.dart';

import 'tokens.dart';

class FundoDaJanela extends InheritedWidget {
  const FundoDaJanela({super.key, required this.desenhado, required super.child});

  final bool desenhado;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FundoDaJanela>()?.desenhado ?? false;

  @override
  bool updateShouldNotify(FundoDaJanela antigo) => desenhado != antigo.desenhado;
}

Color corSobreOFundo(BuildContext context, Color cor) =>
    FundoDaJanela.of(context) ? cor.withValues(alpha: Opacidades.painelSobreOFundo) : cor;
