import 'package:astra_ui/astra_ui.dart';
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
}
