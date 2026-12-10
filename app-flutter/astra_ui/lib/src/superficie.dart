import 'dart:math';

import 'package:flutter/widgets.dart';

import 'tokens.dart';

const _rampaDeAninhamento = [Cores.vazio, Cores.base, Cores.raised, Cores.overlay];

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
    this.fundo,
    this.raio = Raios.padrao,
    this.respiro = const EdgeInsets.symmetric(horizontal: Espacos.cartaoX, vertical: Espacos.cartaoY),
  });

  final Widget child;
  final bool comBorda;
  final Color? fundo;
  final BorderRadius raio;
  final EdgeInsetsGeometry respiro;

  @override
  Widget build(BuildContext context) {
    final nivel = min(NivelDeSuperficie.of(context) + 1, _rampaDeAninhamento.length - 1);
    return NivelDeSuperficie(
      nivel: nivel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fundo ?? _rampaDeAninhamento[nivel],
          borderRadius: raio,
          border: comBorda ? Border.all(color: Cores.borderDim) : null,
        ),
        child: Padding(
          padding: respiro,
          child: child,
        ),
      ),
    );
  }
}
