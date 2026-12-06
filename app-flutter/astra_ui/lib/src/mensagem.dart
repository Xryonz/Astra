import 'package:flutter/widgets.dart';

import 'superficie.dart';
import 'tokens.dart';

String inicialDoNome(String nome) => nome.trim().characters.firstOrNull?.toUpperCase() ?? '';

class CartaoDeMensagem extends StatelessWidget {
  const CartaoDeMensagem({super.key, required this.autor, required this.hora, required this.texto});

  final String autor;
  final String hora;
  final String texto;

  @override
  Widget build(BuildContext context) => Semantics(
    label: hora.isEmpty ? '$autor: $texto' : '$autor, $hora: $texto',
    excludeSemantics: true,
    child: Cartao(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(color: Cores.overlay, shape: BoxShape.circle),
            child: SizedBox.square(
              dimension: Medidas.alvoDoIcone,
              child: Center(child: Text(inicialDoNome(autor), style: Tipos.corpo)),
            ),
          ),
          const SizedBox(width: Espacos.rodapeDoDialogo),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(autor, style: Tipos.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    if (hora.isNotEmpty) ...[
                      const SizedBox(width: Espacos.rodapeDoDialogo),
                      Text(hora, style: Tipos.apoio),
                    ],
                  ],
                ),
                Text(texto, style: Tipos.corpo),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
