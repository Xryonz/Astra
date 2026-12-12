import 'package:flutter/widgets.dart';

import 'tokens.dart';

String inicialDoNome(String nome) => nome.trim().characters.firstOrNull?.toUpperCase() ?? '';

class AvatarDeInicial extends StatelessWidget {
  const AvatarDeInicial({super.key, required this.nome, this.grande = false});

  final String nome;
  final bool grande;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(color: Cores.overlay, shape: BoxShape.circle),
    child: SizedBox.square(
      dimension: grande ? Medidas.avatarDoCartao : Medidas.alvoDoIcone,
      child: Center(child: Text(inicialDoNome(nome), style: grande ? Tipos.inicialGrande : Tipos.corpo)),
    ),
  );
}
