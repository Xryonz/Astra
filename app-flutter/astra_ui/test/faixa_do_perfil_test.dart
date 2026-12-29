import 'dart:async';
import 'dart:ui' as ui;

import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _azul = Color(0xFF3A7BD5);
const _avatar = SizedBox.square(key: Key('avatar'), dimension: Medidas.avatarDoCartao);

class _ImagemPronta extends ImageProvider<_ImagemPronta> {
  const _ImagemPronta(this.imagem);

  final ui.Image imagem;

  @override
  Future<_ImagemPronta> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_ImagemPronta key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: imagem.clone())));
}

class _ImagemComResultado extends ImageProvider<_ImagemComResultado> {
  const _ImagemComResultado(this.resultado);

  final Future<ImageInfo> Function() resultado;

  @override
  Future<_ImagemComResultado> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_ImagemComResultado key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(resultado());
}

Future<ui.Image> umPixel(WidgetTester tester) async {
  final imagem = await tester.runAsync(() {
    final gravador = ui.PictureRecorder();
    Canvas(gravador).drawRect(const Rect.fromLTWH(0, 0, 1, 1), Paint()..color = const Color(0xFFFF0000));
    return gravador.endRecording().toImage(1, 1);
  });
  return imagem!;
}

Widget app({Color? cor, String? imagem, int escala = 100, int posicaoY = 50}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 280,
        child: Cartao(
          child: FaixaDoPerfil(cor: cor, avatar: _avatar, imagem: imagem, escala: escala, posicaoY: posicaoY),
        ),
      ),
    ),
  ),
);

Widget comImagem(ImageProvider fonte, {int escala = 100, int posicaoY = 50}) => ProvedorDeImagens(
  fabrica: (_) => fonte,
  child: app(cor: _azul, imagem: 'https://exemplo.test/banner.webp', escala: escala, posicaoY: posicaoY),
);

Finder quadro() => find.descendant(of: find.byType(FaixaDoPerfil), matching: find.byType(RawImage));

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

  testWidgets('sem endereço de imagem a faixa não desenha quadro nenhum', (tester) async {
    await tester.pumpWidget(app(cor: _azul));

    expect(quadro(), findsNothing);
  });

  testWidgets('a imagem cobre a cor: inteira, centrada, no retângulo da faixa, com a cor por baixo', (tester) async {
    await tester.pumpWidget(comImagem(_ImagemPronta(await umPixel(tester))));
    await tester.pump();

    final desenho = tester.widget<RawImage>(quadro());
    expect(desenho.fit, BoxFit.contain);
    expect(desenho.alignment, Alignment.center);
    expect(tester.getRect(quadro()), tester.getRect(find.byWidget(faixa(tester))));
    expect(corDe(faixa(tester)), _azul);
  });

  testWidgets('a posição vertical de 0 a 100 vira o alinhamento de cima a baixo', (tester) async {
    final fonte = _ImagemPronta(await umPixel(tester));
    for (final (posicao, esperado) in [(0, -1.0), (25, -0.5), (50, 0.0), (100, 1.0), (-30, -1.0), (180, 1.0)]) {
      await tester.pumpWidget(comImagem(fonte, posicaoY: posicao));
      await tester.pump();

      expect(tester.widget<RawImage>(quadro()).alignment, Alignment(0, esperado), reason: 'posição $posicao');
    }
  });

  testWidgets(
    'o zoom de 50 a 300 amplia a camada a partir da linha da posição e o excesso é cortado nos cantos da faixa',
    (
      tester,
    ) async {
      final fonte = _ImagemPronta(await umPixel(tester));
      for (final (escala, esperado) in [(100, 1.0), (200, 2.0), (300, 3.0), (10, 0.5), (900, 3.0)]) {
        await tester.pumpWidget(comImagem(fonte, escala: escala));
        await tester.pump();

        final camada = find.descendant(of: find.byType(FaixaDoPerfil), matching: find.byType(Transform));
        expect(tester.widget<Transform>(camada).transform.storage[0], esperado, reason: 'zoom $escala');
      }
      final corte = find.descendant(of: find.byType(FaixaDoPerfil), matching: find.byType(ClipRRect));
      expect(tester.widget<ClipRRect>(corte).borderRadius, Raios.padrao);
    },
  );

  testWidgets('imagem que falha ou que ainda carrega deixa a cor à vista, sem erro', (tester) async {
    await tester.pumpWidget(comImagem(_ImagemComResultado(() => Future<ImageInfo>.error(StateError('falhou')))));
    await tester.pump();

    expect(quadro(), findsNothing);
    expect(corDe(faixa(tester)), _azul);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(comImagem(_ImagemComResultado(() => Completer<ImageInfo>().future)));
    await tester.pump();

    expect(quadro(), findsNothing);
    expect(corDe(faixa(tester)), _azul);
  });

  testWidgets('a imagem da faixa é decoração: fica fora da árvore de semântica', (tester) async {
    await tester.pumpWidget(comImagem(_ImagemPronta(await umPixel(tester))));
    await tester.pump();

    final fora = find.descendant(of: find.byType(FaixaDoPerfil), matching: find.byType(ExcludeSemantics));
    expect(find.descendant(of: fora.first, matching: find.byType(RawImage)), findsOneWidget);
  });
}
