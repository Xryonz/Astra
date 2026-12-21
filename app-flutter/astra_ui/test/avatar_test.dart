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

    testWidgets('o avatar grande do cartão tem 64 dp e a inicial em 26', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'beto', grande: true)));

      expect(tester.getSize(find.byType(AvatarDeInicial)), const Size.square(64));
      expect(tester.widget<Text>(find.text('B')).style, Tipos.inicialGrande);
      expect(Tipos.inicialGrande.fontSize, 26);
      expect(tester.getCenter(find.text('B')), tester.getCenter(find.byType(AvatarDeInicial)));
    });

    testWidgets('o avatar pequeno da sala tem 20 dp, a inicial no rótulo e continua centrada', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'ana', pequeno: true)));

      expect(tester.getSize(find.byType(AvatarDeInicial)), const Size.square(20));
      expect(tester.widget<Text>(find.text('A')).style, Tipos.rotulo);
      expect(tester.getCenter(find.text('A')), tester.getCenter(find.byType(AvatarDeInicial)));
      expect(Medidas.avatarNaSala, 20);
    });

    testWidgets('o avatar pequeno segue num círculo de overlay', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'ana', pequeno: true)));

      final decoracao = tester.widget<DecoratedBox>(find.byType(DecoratedBox)).decoration as BoxDecoration;
      expect(decoracao.shape, BoxShape.circle);
      expect(decoracao.color, Cores.overlay);
    });

    testWidgets('o avatar grande segue num círculo de overlay', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'beto', grande: true)));

      final decoracao = tester.widget<DecoratedBox>(find.byType(DecoratedBox)).decoration as BoxDecoration;
      expect(decoracao.shape, BoxShape.circle);
      expect(decoracao.color, Cores.overlay);
    });

    testWidgets('nome vazio não desenha inicial nem quebra', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: '   ')));

      expect(tester.takeException(), isNull);
      expect(tester.widget<Text>(find.byType(Text)).data, '');
    });

    testWidgets('sem falar não há anel', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'ana', pequeno: true)));

      expect(find.byType(DecoratedBox), findsOneWidget);
    });

    testWidgets('falando, um anel de 2 dp no accent contorna o círculo por fora e nada muda de lugar', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'ana', pequeno: true)));
      final centroDaInicial = tester.getCenter(find.text('A'));
      final tamanho = tester.getSize(find.byType(AvatarDeInicial));

      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'ana', pequeno: true, falando: true)));

      final anel = tester.widget<DecoratedBox>(find.byType(DecoratedBox).last).decoration as BoxDecoration;
      expect(anel.shape, BoxShape.circle);
      expect(anel.color, isNull);
      expect(anel.border, Border.all(color: Cores.accent, width: 2));
      expect(Medidas.anelDeFala, 2);
      expect(tester.getSize(find.byType(AvatarDeInicial)), tamanho);
      expect(tester.getCenter(find.text('A')), centroDaInicial);
      final caixa = tester.getRect(find.byType(DecoratedBox).last);
      final circulo = tester.getRect(find.byType(DecoratedBox).first);
      expect(caixa, circulo.inflate(2));
    });

    testWidgets('o anel não tira o preenchimento do círculo', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'ana', pequeno: true, falando: true)));

      final circulo = tester.widget<DecoratedBox>(find.byType(DecoratedBox).first).decoration as BoxDecoration;
      expect(circulo.color, Cores.overlay);
      expect(circulo.border, isNull);
    });
  });

  group('Medidas', () {
    test('o offline esmaece a 40%, o mesmo do Kotlin', () {
      expect(Medidas.opacidadeDoOffline, 0.4);
    });
  });
}
