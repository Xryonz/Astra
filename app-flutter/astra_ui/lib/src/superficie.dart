import 'dart:math';

import 'package:flutter/widgets.dart';

import 'fundo_da_janela.dart';
import 'tema.dart';
import 'tokens.dart';

Color corDaSuperficie(Tema tema, int nivel) => tema.superficies[min(nivel, tema.superficies.length - 1)];

class NivelDeSuperficie extends InheritedWidget {
  const NivelDeSuperficie({super.key, required this.nivel, required super.child});

  final int nivel;

  static int of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<NivelDeSuperficie>()?.nivel ?? 0;

  @override
  bool updateShouldNotify(NivelDeSuperficie antigo) => nivel != antigo.nivel;
}

class Cartao extends StatelessWidget {
  const Cartao({
    super.key,
    required this.child,
    this.comBorda = false,
    this.corDaBorda,
    this.fundo,
    this.sobreOFundo = false,
    this.raio = Raios.padrao,
    this.respiro = const EdgeInsets.symmetric(horizontal: Espacos.cartaoX, vertical: Espacos.cartaoY),
  });

  final Widget child;
  final bool comBorda;
  final Color? corDaBorda;
  final Color? fundo;
  final bool sobreOFundo;
  final BorderRadius raio;
  final EdgeInsetsGeometry respiro;

  @override
  Widget build(BuildContext context) {
    final tema = context.tema;
    final nivel = min(NivelDeSuperficie.of(context) + 1, tema.superficies.length - 1);
    final cor = fundo ?? corDaSuperficie(tema, nivel);
    return NivelDeSuperficie(
      nivel: nivel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: sobreOFundo ? corSobreOFundo(context, cor) : cor,
          borderRadius: raio,
          border: comBorda ? Border.all(color: corDaBorda ?? tema.borderDim) : null,
        ),
        child: Padding(
          padding: respiro,
          child: child,
        ),
      ),
    );
  }
}

class CartaoDeCampo extends StatelessWidget {
  const CartaoDeCampo({super.key, required this.focado, required this.aoToque, required this.child});

  final bool focado;
  final VoidCallback aoToque;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: aoToque,
    excludeFromSemantics: true,
    child: AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duracoes.resposta,
      curve: Curvas.easeOutStd,
      foregroundDecoration: BoxDecoration(
        borderRadius: Raios.campoDeTexto,
        border: Border.all(
          color: focado
              ? context.tema.accent
              : (context.tema.comBordaDeRepouso ? context.tema.borderMid : context.tema.anelApagado),
          width: Medidas.anelDeFoco,
        ),
      ),
      child: Cartao(
        raio: Raios.campoDeTexto,
        respiro: const EdgeInsets.symmetric(horizontal: Espacos.campoX, vertical: Espacos.campoY),
        child: child,
      ),
    ),
  );
}
