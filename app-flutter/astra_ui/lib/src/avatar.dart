import 'package:flutter/widgets.dart';

import 'tema.dart';
import 'tokens.dart';

String inicialDoNome(String nome) => nome.trim().characters.firstOrNull?.toUpperCase() ?? '';

class AvatarDeInicial extends StatelessWidget {
  const AvatarDeInicial({super.key, required this.nome, this.grande = false, this.pequeno = false})
    : assert(!(grande && pequeno));

  final String nome;
  final bool grande;
  final bool pequeno;

  @override
  Widget build(BuildContext context) {
    final tema = context.tema;
    final (dimensao, estilo) = grande
        ? (Medidas.avatarDoCartao, tema.inicialGrande)
        : pequeno
        ? (Medidas.avatarNaSala, tema.rotulo)
        : (Medidas.alvoDoIcone, tema.corpo);
    return DecoratedBox(
      decoration: BoxDecoration(color: tema.overlay, shape: BoxShape.circle),
      child: SizedBox.square(
        dimension: dimensao,
        child: Center(child: Text(inicialDoNome(nome), style: estilo)),
      ),
    );
  }
}
