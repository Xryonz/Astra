import 'dart:async';
import 'dart:ui' as ui;

import 'package:astra_ui/astra_ui.dart';
import 'package:astra_ui/src/primeiro_quadro.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho) => Directionality(
  textDirection: TextDirection.ltr,
  child: Align(alignment: Alignment.topLeft, child: filho),
);

class ImagemProntaDeTeste extends ImageProvider<ImagemProntaDeTeste> {
  const ImagemProntaDeTeste(this.imagem);

  final ui.Image imagem;

  @override
  Future<ImagemProntaDeTeste> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ImagemProntaDeTeste key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: imagem.clone())));
}

class ImagemDeTesteComResultado extends ImageProvider<ImagemDeTesteComResultado> {
  const ImagemDeTesteComResultado(this.resultado);

  final Future<ImageInfo> Function() resultado;

  @override
  Future<ImagemDeTesteComResultado> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ImagemDeTesteComResultado key, ImageDecoderCallback decode) =>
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

class CompletorManual extends ImageStreamCompleter {
  void quadro(ui.Image imagem) => setImage(ImageInfo(image: imagem));
}

class ImagemDeCompletorManual extends ImageProvider<ImagemDeCompletorManual> {
  const ImagemDeCompletorManual(this.completor);

  final CompletorManual completor;

  @override
  Future<ImagemDeCompletorManual> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ImagemDeCompletorManual key, ImageDecoderCallback decode) => completor;
}

Widget comFabrica(FabricaDeImagem fabrica, Widget filho) => ProvedorDeImagens(fabrica: fabrica, child: app(filho));

void main() {
  group('AvatarDeInicial com foto', () {
    testWidgets('com a foto carregada ela cobre a inicial e o círculo continua de 34 dp', (tester) async {
      final foto = ImagemProntaDeTeste(await umPixel(tester));

      await tester.pumpWidget(comFabrica((_) => foto, const AvatarDeInicial(nome: 'ana', foto: '/a.webp')));

      expect(find.byType(RawImage), findsOneWidget);
      expect(find.text('A'), findsNothing);
      expect(tester.getSize(find.byType(AvatarDeInicial)), const Size.square(34));
    });

    testWidgets('a fábrica recebe o endereço da foto', (tester) async {
      final recebidos = <String>[];
      final foto = ImagemProntaDeTeste(await umPixel(tester));

      await tester.pumpWidget(
        comFabrica((url) {
          recebidos.add(url);
          return foto;
        }, const AvatarDeInicial(nome: 'ana', foto: 'https://cdn.exemplo/ana.webp')),
      );

      expect(recebidos, ['https://cdn.exemplo/ana.webp']);
    });

    testWidgets('enquanto a foto não chega a inicial fica no lugar', (tester) async {
      final foto = ImagemDeTesteComResultado(() => Completer<ImageInfo>().future);

      await tester.pumpWidget(comFabrica((_) => foto, const AvatarDeInicial(nome: 'ana', foto: '/a.webp')));

      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('enquanto a foto animada não chega a inicial fica no lugar', (tester) async {
      final foto = ImagemDeTesteComResultado(() => Completer<ImageInfo>().future);

      await tester.pumpWidget(
        comFabrica((_) => foto, const AvatarDeInicial(nome: 'ana', foto: '/a.webp', animada: true)),
      );

      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('a foto preenche o círculo recortando as sobras e só existe recorte quando há foto', (tester) async {
      final foto = ImagemProntaDeTeste(await umPixel(tester));

      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'ana')));
      expect(find.byType(ClipOval), findsNothing);

      await tester.pumpWidget(comFabrica((_) => foto, const AvatarDeInicial(nome: 'ana', foto: '/a.webp')));

      expect(find.byType(ClipOval), findsOneWidget);
      expect(tester.widget<RawImage>(find.byType(RawImage)).fit, BoxFit.cover);
    });

    testWidgets('se a foto falha a inicial continua e nada quebra', (tester) async {
      await tester.pumpWidget(
        comFabrica(
          (_) => ImagemDeTesteComResultado(() => Future<ImageInfo>.error(StateError('falhou'))),
          const AvatarDeInicial(nome: 'ana', foto: '/a.webp'),
        ),
      );
      await tester.pump();

      expect(find.text('A'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('se a foto animada falha a inicial continua e nada quebra', (tester) async {
      await tester.pumpWidget(
        comFabrica(
          (_) => ImagemDeTesteComResultado(() => Future<ImageInfo>.error(StateError('falhou'))),
          const AvatarDeInicial(nome: 'ana', foto: '/a.webp', animada: true),
        ),
      );
      await tester.pump();

      expect(find.text('A'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sem foto não existe imagem na árvore', (tester) async {
      await tester.pumpWidget(app(const AvatarDeInicial(nome: 'ana')));

      expect(find.byType(RawImage), findsNothing);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a foto parada é decodificada no tamanho do círculo vezes a densidade da tela', (tester) async {
      final foto = ImagemProntaDeTeste(await umPixel(tester));

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 2),
          child: comFabrica((_) => foto, const AvatarDeInicial(nome: 'ana', grande: true, foto: '/a.webp')),
        ),
      );

      final redimensionada = tester.widget<PrimeiroQuadro>(find.byType(PrimeiroQuadro)).fonte as ResizeImage;
      expect((redimensionada.width, redimensionada.height), (128, 128));
    });

    testWidgets('a foto animada é decodificada no tamanho do círculo vezes a densidade da tela', (tester) async {
      final foto = ImagemProntaDeTeste(await umPixel(tester));

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 2),
          child: comFabrica(
            (_) => foto,
            const AvatarDeInicial(nome: 'ana', grande: true, foto: '/a.webp', animada: true),
          ),
        ),
      );

      final redimensionada = tester.widget<Image>(find.byType(Image)).image as ResizeImage;
      expect((redimensionada.width, redimensionada.height), (128, 128));
    });

    testWidgets('parado, só o primeiro quadro aparece e os seguintes são ignorados', (tester) async {
      final primeiro = await umPixel(tester);
      final segundo = await umPixel(tester);
      final completor = CompletorManual();

      await tester.pumpWidget(
        comFabrica(
          (_) => ImagemDeCompletorManual(completor),
          const AvatarDeInicial(nome: 'ana', foto: '/a.gif'),
        ),
      );
      completor.quadro(primeiro);
      await tester.pump();
      completor.quadro(segundo);
      await tester.pump();

      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.isCloneOf(primeiro), isTrue);
    });

    testWidgets('animado, os quadros seguintes substituem o primeiro', (tester) async {
      final primeiro = await umPixel(tester);
      final segundo = await umPixel(tester);
      final completor = CompletorManual();

      await tester.pumpWidget(
        comFabrica(
          (_) => ImagemDeCompletorManual(completor),
          const AvatarDeInicial(nome: 'ana', foto: '/a.gif', animada: true),
        ),
      );
      completor.quadro(primeiro);
      await tester.pump();
      completor.quadro(segundo);
      await tester.pump();

      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.isCloneOf(segundo), isTrue);
    });

    testWidgets('o anel de quem fala continua por fora da foto', (tester) async {
      final foto = ImagemProntaDeTeste(await umPixel(tester));

      await tester.pumpWidget(
        comFabrica((_) => foto, const AvatarDeInicial(nome: 'ana', pequeno: true, falando: true, foto: '/a.webp')),
      );

      final anel = tester.widget<DecoratedBox>(find.byType(DecoratedBox).last).decoration as BoxDecoration;
      expect(anel.border, Border.all(color: Cores.accent, width: 2));
      expect(find.byType(RawImage), findsOneWidget);
    });
  });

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
