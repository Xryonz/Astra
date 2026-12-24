import 'package:flutter/widgets.dart';

import 'superficie.dart';
import 'tema.dart';
import 'tokens.dart';

class PlacaDeCor extends StatelessWidget {
  const PlacaDeCor({super.key, this.cor});

  final Color? cor;

  @override
  Widget build(BuildContext context) => switch (cor) {
    final cor? => DecoratedBox(
      decoration: BoxDecoration(color: cor, borderRadius: Raios.padrao),
    ),
    null => const Cartao(respiro: EdgeInsets.zero, child: SizedBox.expand()),
  };
}

class FaixaDoPerfil extends StatelessWidget {
  const FaixaDoPerfil({super.key, required this.avatar, this.cor});

  final Widget avatar;
  final Color? cor;

  static const _metadeDoAvatar = Medidas.avatarDoCartao / 2;

  @override
  Widget build(BuildContext context) {
    final superficie = corDaSuperficie(context.tema, NivelDeSuperficie.of(context));
    return SizedBox(
      height: Medidas.faixaDoPerfil + _metadeDoAvatar + Medidas.anelDoAvatar,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 0,
            right: 0,
            height: Medidas.faixaDoPerfil,
            child: PlacaDeCor(cor: cor),
          ),
          Positioned(
            left: Espacos.cartaoX,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(color: superficie, shape: BoxShape.circle),
              child: Padding(padding: const EdgeInsets.all(Medidas.anelDoAvatar), child: avatar),
            ),
          ),
        ],
      ),
    );
  }
}
