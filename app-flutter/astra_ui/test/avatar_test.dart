import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho) => Directionality(
  textDirection: TextDirection.ltr,
  child: Align(alignment: Alignment.topLeft, child: filho),
);

void main() {
  group('AvatarDeInicial', () {
    testWidgets('é um círculo de 34 dp um degrau acima do cartão, com a inicial em maiúscula', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: '  ana')));

      final circulo = tester.widget<DecoratedBox>(find.byType(DecoratedBox));
      final decoracao = circulo.decoration as BoxDecoration;
      expect(decoracao.shape, BoxShape.circle);
      expect(decoracao.color, Cores.overlay);
      expect(tester.getSize(find.byType(AvatarDeInicial)), const Size.square(34));
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('a inicial fica centrada e usa o texto do corpo', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'beto')));

      expect(tester.getCenter(find.text('B')), tester.getCenter(find.byType(AvatarDeInicial)));
      expect(tester.widget<Text>(find.text('B')).style, Tipos.corpo);
    });

    testWidgets('nome vazio não desenha inicial nem quebra', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: '   ')));

      expect(tester.takeException(), isNull);
      expect(tester.widget<Text>(find.byType(Text)).data, '');
    });
  });

  group('Medidas', () {
    test('o offline esmaece a 40%, o mesmo do Kotlin', () {
      expect(Medidas.opacidadeDoOffline, 0.4);
    });
  });
}
