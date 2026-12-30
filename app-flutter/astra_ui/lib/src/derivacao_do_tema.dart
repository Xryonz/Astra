import 'package:flutter/painting.dart';

import 'tokens.dart';

const contrasteMinimoDoTexto = 4.5;
const _fundoMaisFundo = 0.45;
const _pontaClara = Cores.text1Alto;

const _opacidadeTotal = 1.0;
const _passosPorCanal = 255;

double _canal(double valor) => (valor.clamp(0.0, 1.0) * _passosPorCanal).round() / _passosPorCanal;

Color _opaca(double vermelho, double verde, double azul) =>
    Color.from(alpha: _opacidadeTotal, red: _canal(vermelho), green: _canal(verde), blue: _canal(azul));

Color afundar(Color cor) =>
    _opaca(cor.r * (1 - _fundoMaisFundo), cor.g * (1 - _fundoMaisFundo), cor.b * (1 - _fundoMaisFundo));

Color elevar(Color cor, double quanto) => _opaca(cor.r + quanto, cor.g + quanto, cor.b + quanto);

Color misturar(Color de, Color para, double parte) =>
    _opaca(de.r + (para.r - de.r) * parte, de.g + (para.g - de.g) * parte, de.b + (para.b - de.b) * parte);

Color clarear(Color cor, double ganho, double piso) =>
    _opaca(cor.r * ganho + piso, cor.g * ganho + piso, cor.b * ganho + piso);

double razaoDeContraste(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final claro = la > lb ? la : lb;
  final escuro = la > lb ? lb : la;
  return (claro + 0.05) / (escuro + 0.05);
}

Color garantirContraste(Color texto, {required Color sobre}) {
  if (razaoDeContraste(texto, sobre) >= contrasteMinimoDoTexto) return texto;
  for (var passo = 1; passo <= 100; passo++) {
    final candidato = misturar(texto, _pontaClara, passo / 100);
    if (razaoDeContraste(candidato, sobre) >= contrasteMinimoDoTexto) return candidato;
  }
  return _pontaClara;
}
