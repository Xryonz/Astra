import 'package:flutter/widgets.dart';

import 'tema.dart';
import 'tokens.dart';

String inicialDoNome(String nome) => nome.trim().characters.firstOrNull?.toUpperCase() ?? '';

class AvatarDeInicial extends StatelessWidget {
  const AvatarDeInicial({
    super.key,
    required this.nome,
    this.grande = false,
    this.pequeno = false,
    this.falando = false,
  }) : assert(!(grande && pequeno));

  final String nome;
  final bool grande;
  final bool pequeno;
  final bool falando;

  @override
  Widget build(BuildContext context) {
    final tema = context.tema;
    final (dimensao, estilo) = grande
        ? (Medidas.avatarDoCartao, tema.inicialGrande)
        : pequeno
        ? (Medidas.avatarNaSala, tema.rotulo)
        : (Medidas.alvoDoIcone, tema.corpo);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(color: tema.overlay, shape: BoxShape.circle),
          child: SizedBox.square(
            dimension: dimensao,
            child: Center(child: Text(inicialDoNome(nome), style: estilo)),
          ),
        ),
        if (falando)
          Positioned.fill(
            left: -Medidas.anelDeFala,
            top: -Medidas.anelDeFala,
            right: -Medidas.anelDeFala,
            bottom: -Medidas.anelDeFala,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: tema.accent, width: Medidas.anelDeFala),
              ),
            ),
          ),
      ],
    );
  }
}
