import 'package:flutter/widgets.dart';

import 'tema.dart';
import 'tokens.dart';

String inicialDoNome(String nome) => nome.trim().characters.firstOrNull?.toUpperCase() ?? '';

class AvatarDeInicial extends StatelessWidget {
  const AvatarDeInicial({super.key, required this.nome, this.grande = false});

  final String nome;
  final bool grande;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: context.tema.overlay, shape: BoxShape.circle),
    child: SizedBox.square(
      dimension: grande ? Medidas.avatarDoCartao : Medidas.alvoDoIcone,
      child: Center(child: Text(inicialDoNome(nome), style: grande ? context.tema.inicialGrande : context.tema.corpo)),
    ),
  );
}
