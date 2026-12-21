import 'package:flutter/widgets.dart';

import 'anexos.dart';
import 'primeiro_quadro.dart';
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
    this.foto,
    this.animada = false,
  }) : assert(!(grande && pequeno));

  final String nome;
  final bool grande;
  final bool pequeno;
  final bool falando;
  final String? foto;
  final bool animada;

  @override
  Widget build(BuildContext context) {
    final tema = context.tema;
    final (dimensao, estilo) = grande
        ? (Medidas.avatarDoCartao, tema.inicialGrande)
        : pequeno
        ? (Medidas.avatarNaSala, tema.rotulo)
        : (Medidas.alvoDoIcone, tema.corpo);
    final inicial = Center(child: Text(inicialDoNome(nome), style: estilo));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(color: tema.overlay, shape: BoxShape.circle),
          child: SizedBox.square(
            dimension: dimensao,
            child: switch (foto) {
              final endereco? => ClipOval(
                child: _Foto(endereco: endereco, dimensao: dimensao, animada: animada, inicial: inicial),
              ),
              null => inicial,
            },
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

class _Foto extends StatelessWidget {
  const _Foto({required this.endereco, required this.dimensao, required this.animada, required this.inicial});

  final String endereco;
  final double dimensao;
  final bool animada;
  final Widget inicial;

  @override
  Widget build(BuildContext context) {
    final pixels = (dimensao * MediaQuery.devicePixelRatioOf(context)).round();
    final fonte = ResizeImage.resizeIfNeeded(pixels, pixels, ProvedorDeImagens.of(context)(endereco));
    if (!animada) return PrimeiroQuadro(fonte: fonte, ajuste: BoxFit.cover, falha: inicial, carregando: inicial);
    return Image(
      image: fonte,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      frameBuilder: (context, filho, quadro, _) => quadro == null ? inicial : filho,
      errorBuilder: (context, erro, pilha) => inicial,
    );
  }
}
