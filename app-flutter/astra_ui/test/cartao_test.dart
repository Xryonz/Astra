import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

List<Color?> coresDosCartoes(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(find.byType(DecoratedBox))
    .map((caixa) => (caixa.decoration as BoxDecoration).color)
    .toList();

void main() {
  testWidgets('cartão dentro de cartão sobe um degrau da rampa e para em overlay', (tester) async {
    await tester.pumpWidget(
      const Cartao(
        child: Cartao(
          child: Cartao(child: Cartao(child: SizedBox())),
        ),
      ),
    );

    expect(coresDosCartoes(tester), [Cores.base, Cores.raised, Cores.overlay, Cores.overlay]);
  });

  testWidgets('a borda só aparece quando pedida', (tester) async {
    await tester.pumpWidget(const Cartao(comBorda: true, child: Cartao(child: SizedBox())));

    final bordas = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((caixa) => (caixa.decoration as BoxDecoration).border)
        .toList();
    expect(bordas, [Border.all(color: Cores.borderDim), null]);
  });

  group('CartaoDeCampo', () {
    Widget campo({required bool focado, bool reduzir = false, Widget? dentro, VoidCallback? aoToque}) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: reduzir),
        child: Align(
          alignment: Alignment.topLeft,
          child:
              dentro ??
              CartaoDeCampo(
                focado: focado,
                aoToque: aoToque ?? () {},
                child: const SizedBox(width: 100, height: 16),
              ),
        ),
      ),
    );

    BoxDecoration camada(WidgetTester tester, DecorationPosition posicao) =>
        tester
                .widgetList<DecoratedBox>(
                  find.descendant(of: find.byType(CartaoDeCampo), matching: find.byType(DecoratedBox)),
                )
                .firstWhere((caixa) => caixa.position == posicao)
                .decoration
            as BoxDecoration;

    Color? corDoAnel(WidgetTester tester) => camada(tester, DecorationPosition.foreground).border?.top.color;

    testWidgets('é um cartão de 16 dp sem borda em repouso, com um anel de 2 dp apagado por cima', (tester) async {
      await tester.pumpWidget(campo(focado: false));

      final fundo = camada(tester, DecorationPosition.background);
      final anel = camada(tester, DecorationPosition.foreground);
      expect(fundo.borderRadius, BorderRadius.circular(16));
      expect(fundo.border, isNull);
      expect(anel.borderRadius, BorderRadius.circular(16));
      expect(anel.border!.top.width, 2);
      expect(corDoAnel(tester), Cores.anelApagado);
    });

    testWidgets('sobre a página o fundo é base, e dentro de um cartão sobe um degrau', (tester) async {
      await tester.pumpWidget(campo(focado: false));
      expect(camada(tester, DecorationPosition.background).color, Cores.base);

      await tester.pumpWidget(
        campo(
          focado: false,
          dentro: Cartao(
            child: CartaoDeCampo(focado: false, aoToque: () {}, child: const SizedBox(width: 100, height: 16)),
          ),
        ),
      );
      expect(camada(tester, DecorationPosition.background).color, Cores.raised);
    });

    testWidgets('o conteúdo fica a 12 dp dos lados e a 10 dp de cima e de baixo', (tester) async {
      await tester.pumpWidget(campo(focado: false));

      final cartao = tester.getRect(find.byType(CartaoDeCampo));
      final conteudo = tester.getRect(find.byType(SizedBox).last);
      expect(conteudo.left - cartao.left, 12);
      expect(conteudo.top - cartao.top, 10);
      expect(cartao.right - conteudo.right, 12);
      expect(cartao.bottom - conteudo.bottom, 10);
    });

    testWidgets('o anel acende no destaque em 120 ms, com a curva de saída suave', (tester) async {
      await tester.pumpWidget(campo(focado: false));
      await tester.pumpWidget(campo(focado: true));

      await tester.pump(const Duration(milliseconds: 60));
      expect(corDoAnel(tester)!.a, allOf(greaterThan(0.6), lessThan(1)));

      await tester.pump(const Duration(milliseconds: 50));
      expect(corDoAnel(tester)!.a, lessThan(1));

      await tester.pump(const Duration(milliseconds: 10));
      expect(corDoAnel(tester), Cores.accent);
    });

    testWidgets('o anel volta ao apagado quando o foco sai', (tester) async {
      await tester.pumpWidget(campo(focado: true));
      await tester.pumpAndSettle();
      expect(corDoAnel(tester), Cores.accent);

      await tester.pumpWidget(campo(focado: false));
      await tester.pumpAndSettle();

      expect(corDoAnel(tester), Cores.anelApagado);
    });

    testWidgets('com movimento reduzido o anel muda de uma vez', (tester) async {
      await tester.pumpWidget(campo(focado: false, reduzir: true));
      await tester.pumpWidget(campo(focado: true, reduzir: true));

      expect(corDoAnel(tester), Cores.accent);
    });

    testWidgets('tocar no respiro de cima e no da esquerda chama aoToque, uma vez cada', (tester) async {
      var toques = 0;
      await tester.pumpWidget(campo(focado: false, aoToque: () => toques++));
      final cartao = tester.getRect(find.byType(CartaoDeCampo));

      await tester.tapAt(cartao.topLeft + const Offset(62, 3));
      expect(toques, 1);

      await tester.tapAt(cartao.topLeft + const Offset(4, 17));
      expect(toques, 2);
    });

    testWidgets('tocar fora do cartão, ou no canto arredondado que ele não pinta, não chama aoToque', (tester) async {
      var toques = 0;
      await tester.pumpWidget(campo(focado: false, aoToque: () => toques++));
      final cartao = tester.getRect(find.byType(CartaoDeCampo));

      await tester.tapAt(cartao.topLeft + const Offset(-4, 17));
      await tester.tapAt(cartao.topRight + const Offset(4, 17));
      await tester.tapAt(cartao.bottomLeft + const Offset(62, 4));
      await tester.tapAt(cartao.topLeft + const Offset(2, 2));

      expect(toques, 0);
    });

    testWidgets('o toque no cartão não vira ação de toque para o leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(campo(focado: false));

      expect(find.semantics.byAction(SemanticsAction.tap), findsNothing);
      semantica.dispose();
    });
  });
}
