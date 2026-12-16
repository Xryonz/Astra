import 'package:flutter/widgets.dart';

import 'tokens.dart';

@immutable
final class Tema {
  const Tema({
    required this.vazio,
    required this.base,
    required this.raised,
    required this.overlay,
    required this.hover,
    required this.active,
    required this.accent,
    required this.accentDim,
    required this.anelApagado,
    required this.borderDim,
    required this.borderMid,
    required this.text1,
    required this.text2,
    required this.text3,
    required this.veu,
    required this.camadaSobre,
    required this.comBordaDeRepouso,
  });

  static const fabrica = Tema(
    vazio: Cores.vazio,
    base: Cores.base,
    raised: Cores.raised,
    overlay: Cores.overlay,
    hover: Cores.hover,
    active: Cores.active,
    accent: Cores.accent,
    accentDim: Cores.accentDim,
    anelApagado: Cores.anelApagado,
    borderDim: Cores.borderDim,
    borderMid: Cores.borderMid,
    text1: Cores.text1,
    text2: Cores.text2,
    text3: Cores.text3,
    veu: Cores.veu,
    camadaSobre: Cores.camadaSobre,
    comBordaDeRepouso: false,
  );

  static const altoContraste = Tema(
    vazio: Cores.vazio,
    base: Cores.base,
    raised: Cores.raised,
    overlay: Cores.overlay,
    hover: Cores.hover,
    active: Cores.active,
    accent: Cores.accent,
    accentDim: Cores.accentDim,
    anelApagado: Cores.anelApagado,
    borderDim: Cores.borderDimAlto,
    borderMid: Cores.borderMidAlto,
    text1: Cores.text1Alto,
    text2: Cores.text2Alto,
    text3: Cores.text3Alto,
    veu: Cores.veu,
    camadaSobre: Cores.camadaSobre,
    comBordaDeRepouso: true,
  );

  final Color vazio;
  final Color base;
  final Color raised;
  final Color overlay;
  final Color hover;
  final Color active;
  final Color accent;
  final Color accentDim;
  final Color anelApagado;
  final Color borderDim;
  final Color borderMid;
  final Color text1;
  final Color text2;
  final Color text3;
  final Color veu;
  final Color camadaSobre;
  final bool comBordaDeRepouso;

  List<Color> get superficies => [vazio, base, raised, overlay];

  TextStyle get corpo => Tipos.corpo.copyWith(color: text1);
  TextStyle get rotulo => Tipos.rotulo.copyWith(color: text2);
  TextStyle get apoio => Tipos.apoio.copyWith(color: text3);
  TextStyle get inicialGrande => Tipos.inicialGrande.copyWith(color: text1);
  TextStyle get tituloDoDialogo => Tipos.tituloDoDialogo.copyWith(color: text1);
}

class TemaDoAstra extends InheritedWidget {
  const TemaDoAstra({required this.tema, required super.child, super.key});

  final Tema tema;

  static Tema of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TemaDoAstra>()?.tema ?? Tema.fabrica;

  @override
  bool updateShouldNotify(TemaDoAstra antigo) => tema != antigo.tema;
}

extension TemaNoContexto on BuildContext {
  Tema get tema => TemaDoAstra.of(this);
}
