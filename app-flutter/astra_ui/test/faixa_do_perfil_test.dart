import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _azul = Color(0xFF3A7BD5);
const _avatar = SizedBox.square(key: Key('avatar'), dimension: Medidas.avatarDoCartao);

Widget app({Color? cor}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 280,
        child: Cartao(
          child: FaixaDoPerfil(cor: cor, avatar: _avatar),
        ),
      ),
    ),
  ),
);

Iterable<DecoratedBox> caixas(WidgetTester tester) => tester.widgetList<DecoratedBox>(
  find.descendant(of: find.byType(FaixaDoPerfil), matching: find.byType(DecoratedBox)),
);

DecoratedBox faixa(WidgetTester tester) =>
    caixas(tester).firstWhere((caixa) => (caixa.decoration as BoxDecoration).shape == BoxShape.rectangle);

DecoratedBox anel(WidgetTester tester) =>
    caixas(tester).firstWhere((caixa) => (caixa.decoration as BoxDecoration).shape == BoxShape.circle);

Color? corDe(DecoratedBox caixa) => (caixa.decoration as BoxDecoration).color;

void main() {
  test('as medidas aprovadas são 80 dp de faixa e 4 dp de anel', () {
    expect(Medidas.faixaDoPerfil, 80);
    expect(Medidas.anelDoAvatar, 4);
  });

  testWidgets('a faixa tem 80 dp de altura, a largura do cartão e cantos de 8 dp, na cor escolhida', (tester) async {
    await tester.pumpWidget(app(cor: _azul));

    final retangulo = tester.getRect(find.byWidget(faixa(tester)));
    expect(retangulo.height, Medidas.faixaDoPerfil);
    expect(retangulo.width, 280 - 2 * Espacos.cartaoX);
    expect(corDe(faixa(tester)), _azul);
    expect((faixa(tester).decoration as BoxDecoration).borderRadius, Raios.padrao);
  });

  testWidgets('o avatar fica metade sobre a faixa e metade abaixo, a 12 dp da borda mais o anel', (tester) async {
    await tester.pumpWidget(app(cor: _azul));

    final faixaRect = tester.getRect(find.byWidget(faixa(tester)));
    final avatar = tester.getRect(find.byKey(const Key('avatar')));
    expect(avatar.size, const Size.square(Medidas.avatarDoCartao));
    expect(avatar.center.dy, faixaRect.bottom);
    expect(avatar.left, faixaRect.left + Espacos.cartaoX + Medidas.anelDoAvatar);
  });

  testWidgets('o anel de 4 dp tem a cor da superfície do cartão e o conjunto acaba no pé do anel', (tester) async {
    await tester.pumpWidget(app(cor: _azul));

    final tema = (tester.element(find.byType(FaixaDoPerfil)).tema);
    final anelRect = tester.getRect(find.byWidget(anel(tester)));
    expect(anelRect.size, const Size.square(Medidas.avatarDoCartao + 2 * Medidas.anelDoAvatar));
    expect(corDe(anel(tester)), corDaSuperficie(tema, 1));
    final faixaRect = tester.getRect(find.byWidget(faixa(tester)));
    expect(tester.getSize(find.byType(FaixaDoPerfil)).height, anelRect.bottom - faixaRect.top);
  });

  testWidgets('sem cor a faixa é um degrau acima do cartão, sem cor nova', (tester) async {
    await tester.pumpWidget(app());

    final tema = (tester.element(find.byType(FaixaDoPerfil)).tema);
    expect(corDe(faixa(tester)), corDaSuperficie(tema, 2));
    expect(corDe(anel(tester)), corDaSuperficie(tema, 1));
  });
}
