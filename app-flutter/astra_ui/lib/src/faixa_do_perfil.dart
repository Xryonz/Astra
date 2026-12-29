import 'package:flutter/widgets.dart';

import 'anexos.dart';
import 'primeiro_quadro.dart';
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

class _ImagemDoBanner extends StatelessWidget {
  const _ImagemDoBanner({required this.fonte, required this.escala, required this.posicaoY});

  final ImageProvider fonte;
  final int escala;
  final int posicaoY;

  @override
  Widget build(BuildContext context) {
    final alinhamento = Alignment(0, posicaoY.clamp(0, 100) / 50 - 1);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: Raios.padrao,
        child: Transform.scale(
          scale: escala.clamp(50, 300) / 100,
          alignment: alinhamento,
          child: PrimeiroQuadro(
            fonte: fonte,
            ajuste: BoxFit.contain,
            alinhamento: alinhamento,
            falha: const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

class PlacaDoBanner extends StatelessWidget {
  const PlacaDoBanner({super.key, this.cor, this.fonte, this.escala = 100, this.posicaoY = 50});

  final Color? cor;
  final ImageProvider? fonte;
  final int escala;
  final int posicaoY;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      PlacaDeCor(cor: cor),
      if (fonte case final fonte?) _ImagemDoBanner(fonte: fonte, escala: escala, posicaoY: posicaoY),
    ],
  );
}

class FaixaDoPerfil extends StatelessWidget {
  const FaixaDoPerfil({super.key, required this.avatar, this.cor, this.imagem, this.escala = 100, this.posicaoY = 50});

  final Widget avatar;
  final Color? cor;
  final String? imagem;
  final int escala;
  final int posicaoY;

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
            child: PlacaDoBanner(
              cor: cor,
              fonte: imagem == null ? null : ProvedorDeImagens.of(context)(imagem!),
              escala: escala,
              posicaoY: posicaoY,
            ),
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
