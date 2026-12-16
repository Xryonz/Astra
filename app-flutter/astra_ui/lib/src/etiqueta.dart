import 'package:flutter/widgets.dart';

import 'superficie.dart';
import 'tema.dart';
import 'tokens.dart';

class Etiqueta extends StatelessWidget {
  const Etiqueta({super.key, required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) => Cartao(
    raio: Raios.itemDePainel,
    respiro: const EdgeInsets.symmetric(horizontal: Espacos.etiquetaX, vertical: Espacos.etiquetaY),
    child: Text(
      texto,
      style: context.tema.apoio.copyWith(color: context.tema.text2),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}
