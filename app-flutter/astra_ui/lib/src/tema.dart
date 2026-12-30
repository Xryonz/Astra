import 'package:flutter/widgets.dart';

import 'derivacao_do_tema.dart';
import 'temas_predefinidos.dart';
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

  factory Tema.derivar({String? destaque, String? fundo, bool altoContraste = false}) {
    final cor = corDoDestaque(destaque);
    final (:vazio, :raised) = coresDoFundo(fundo);
    final hover = elevar(raised, 0.075);
    return Tema(
      vazio: afundar(vazio),
      base: misturar(vazio, raised, 0.4),
      raised: raised,
      overlay: elevar(raised, 0.045),
      hover: hover,
      active: elevar(raised, 0.105),
      accent: cor,
      accentDim: cor.withAlpha(0x33),
      anelApagado: cor.withAlpha(0),
      borderDim: altoContraste ? clarear(raised, 2.30, 0.235) : clarear(raised, 1.55, 0.115),
      borderMid: altoContraste ? clarear(raised, 2.70, 0.310) : clarear(raised, 1.85, 0.17),
      text1: altoContraste ? Cores.text1Alto : Cores.text1,
      text2: altoContraste ? Cores.text2Alto : Cores.text2,
      text3: garantirContraste(altoContraste ? Cores.text3Alto : Cores.text3, sobre: hover),
      veu: Cores.veu,
      camadaSobre: Cores.camadaSobre,
      comBordaDeRepouso: altoContraste,
    );
  }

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

  @override
  bool operator ==(Object other) =>
      other is Tema &&
      other.vazio == vazio &&
      other.base == base &&
      other.raised == raised &&
      other.overlay == overlay &&
      other.hover == hover &&
      other.active == active &&
      other.accent == accent &&
      other.accentDim == accentDim &&
      other.anelApagado == anelApagado &&
      other.borderDim == borderDim &&
      other.borderMid == borderMid &&
      other.text1 == text1 &&
      other.text2 == text2 &&
      other.text3 == text3 &&
      other.veu == veu &&
      other.camadaSobre == camadaSobre &&
      other.comBordaDeRepouso == comBordaDeRepouso;

  @override
  int get hashCode => Object.hash(
    vazio,
    base,
    raised,
    overlay,
    hover,
    active,
    accent,
    accentDim,
    anelApagado,
    borderDim,
    borderMid,
    text1,
    text2,
    text3,
    veu,
    camadaSobre,
    comBordaDeRepouso,
  );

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
