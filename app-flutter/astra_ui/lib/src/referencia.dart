import 'package:flutter/widgets.dart';

import 'superficie.dart';
import 'tokens.dart';

class ReferenciaDaMensagem {
  const ReferenciaDaMensagem({required this.autor, required this.resumo, required this.rotulo});

  final String autor;
  final String resumo;
  final String rotulo;
}

class MiniCartaoDeReferencia extends StatelessWidget {
  const MiniCartaoDeReferencia({super.key, required this.referencia});

  final ReferenciaDaMensagem referencia;

  @override
  Widget build(BuildContext context) => Cartao(
    respiro: const EdgeInsets.symmetric(horizontal: Espacos.cartaoX, vertical: Espacos.respiroDoMenu),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: referencia.autor,
            style: Tipos.rotulo.copyWith(color: Cores.text1),
          ),
          TextSpan(text: '  ${referencia.resumo}', style: Tipos.apoio),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}
