import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho) => Directionality(
  textDirection: TextDirection.ltr,
  child: Align(alignment: Alignment.topLeft, child: filho),
);

void main() {
  testWidgets('a etiqueta é um cartão de 6 dp de raio, um degrau acima do pai, sem borda', (tester) async {
    await tester.pumpWidget(app(const Etiqueta(texto: 'Trickster')));

    final caixa = tester.widget<DecoratedBox>(
      find.descendant(of: find.byType(Etiqueta), matching: find.byType(DecoratedBox)),
    );
    final decoracao = caixa.decoration as BoxDecoration;
    expect(decoracao.borderRadius, BorderRadius.circular(6));
    expect(decoracao.border, isNull);
    expect(decoracao.color, Cores.base);
  });

  testWidgets('dentro de um cartão a etiqueta sobe um degrau', (tester) async {
    await tester.pumpWidget(app(const Cartao(child: Etiqueta(texto: 'Trickster'))));

    final caixas = tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)).map((caixa) => caixa.decoration);
    expect(caixas.map((decoracao) => (decoracao as BoxDecoration).color), [Cores.base, Cores.raised]);
  });

  testWidgets('o respiro é de 7 dp dos lados e 3 dp de cima e de baixo', (tester) async {
    await tester.pumpWidget(app(const Etiqueta(texto: 'Trickster')));

    final texto = tester.getRect(find.text('Trickster'));
    final etiqueta = tester.getRect(find.byType(Etiqueta));
    expect(texto.left - etiqueta.left, 7);
    expect(etiqueta.right - texto.right, 7);
    expect(texto.top - etiqueta.top, 3);
    expect(etiqueta.bottom - texto.bottom, 3);
  });

  testWidgets('o texto é de apoio, em text2, e não quebra de linha', (tester) async {
    await tester.pumpWidget(app(const Etiqueta(texto: 'Trickster')));

    final texto = tester.widget<Text>(find.text('Trickster'));
    expect(texto.style, Tipos.apoio.copyWith(color: Cores.text2));
    expect(texto.maxLines, 1);
    expect(texto.overflow, TextOverflow.ellipsis);
  });
}
