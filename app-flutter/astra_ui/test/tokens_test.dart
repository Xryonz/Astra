import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

double contraste(Color a, Color b) {
  final claro = a.computeLuminance() > b.computeLuminance() ? a : b;
  final escuro = identical(claro, a) ? b : a;
  return (claro.computeLuminance() + 0.05) / (escuro.computeLuminance() + 0.05);
}

void main() {
  const fundos = [Cores.base, Cores.raised, Cores.overlay];

  test('text1 fica perto de 15:1 sobre os fundos, sem passar do ponto da halação', () {
    for (final fundo in fundos) {
      expect(contraste(Cores.text1, fundo), inInclusiveRange(13, 17));
    }
  });

  test('text2 e text3 chegam a AA sobre os fundos', () {
    for (final fundo in fundos) {
      expect(contraste(Cores.text2, fundo), greaterThanOrEqualTo(4.5));
      expect(contraste(Cores.text3, fundo), greaterThanOrEqualTo(4.5));
    }
  });

  test('a hierarquia de texto desce: text1 acima de text2 acima de text3', () {
    expect(Cores.text1.computeLuminance(), greaterThan(Cores.text2.computeLuminance()));
    expect(Cores.text2.computeLuminance(), greaterThan(Cores.text3.computeLuminance()));
  });

  test('o anel de foco e a borda do campo em uso passam de 3:1 sobre o fundo do campo', () {
    expect(contraste(Cores.accent, Cores.base), greaterThanOrEqualTo(3));
  });

  test('perigo em texto chega a AA sobre raised e sobre overlay, onde o Sair da barra o usa', () {
    expect(contraste(Cores.danger, Cores.raised), greaterThanOrEqualTo(4.5));
    expect(contraste(Cores.danger, Cores.overlay), greaterThanOrEqualTo(4.5));
  });

  test('a rampa de superfície sobe de luminosidade a cada degrau', () {
    const rampa = [Cores.vazio, Cores.base, Cores.raised, Cores.overlay, Cores.hover, Cores.active];
    for (var i = 1; i < rampa.length; i++) {
      expect(rampa[i].computeLuminance(), greaterThan(rampa[i - 1].computeLuminance()));
    }
  });

  test('a rolagem até a mensagem original dura 220 ms e o destaque fica 1,2 s', () {
    expect(Duracoes.rolagemAteAMensagem, const Duration(milliseconds: 220));
    expect(Duracoes.destaqueDaMensagem, const Duration(milliseconds: 1200));
  });
}
