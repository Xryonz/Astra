import 'dart:ui' as ui;

import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _vermelho = 'vermelho';
const _verde = 'verde';
const _azul = 'azul';
const _fundo = 'fundo';

class _ImagemPronta extends ImageProvider<_ImagemPronta> {
  const _ImagemPronta(this.imagem);

  final ui.Image imagem;

  @override
  Future<_ImagemPronta> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_ImagemPronta key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: imagem.clone())));
}

class _ImagemSemCache extends ImageProvider<_ImagemSemCache> {
  const _ImagemSemCache(this.imagem);

  final ui.Image imagem;

  @override
  Future<_ImagemSemCache> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  void resolveStreamForKey(
    ImageConfiguration configuration,
    ImageStream stream,
    _ImagemSemCache key,
    ImageErrorListener handleError,
  ) => stream.setCompleter(OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: imagem.clone()))));

  @override
  ImageStreamCompleter loadImage(_ImagemSemCache key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: imagem.clone())));
}

Future<ImageProvider> umaImagemSemCache(WidgetTester tester) async {
  final imagem = await tester.runAsync(() {
    final gravador = ui.PictureRecorder();
    Canvas(gravador).drawRect(const Rect.fromLTWH(0, 0, 8, 8), Paint()..color = const Color(0xFFFF0000));
    return gravador.endRecording().toImage(8, 8);
  });
  return _ImagemSemCache(imagem!);
}

Future<ImageProvider> tresFaixas(WidgetTester tester, int largura, int altura) async {
  final imagem = await tester.runAsync(() {
    final gravador = ui.PictureRecorder();
    final tela = Canvas(gravador);
    final terco = altura / 3;
    tela.drawRect(Rect.fromLTWH(0, 0, largura.toDouble(), terco), Paint()..color = const Color(0xFFFF0000));
    tela.drawRect(Rect.fromLTWH(0, terco, largura.toDouble(), terco), Paint()..color = const Color(0xFF00FF00));
    tela.drawRect(Rect.fromLTWH(0, 2 * terco, largura.toDouble(), terco), Paint()..color = const Color(0xFF0000FF));
    return gravador.endRecording().toImage(largura, altura);
  });
  return _ImagemPronta(imagem!);
}

String _nome(int vermelho, int verde, int azul) => switch ((vermelho, verde, azul)) {
  (255, 0, 0) => _vermelho,
  (0, 255, 0) => _verde,
  (0, 0, 255) => _azul,
  (0, 0, 0) => _fundo,
  _ => '$vermelho,$verde,$azul',
};

Future<List<String>> coresDeCimaMeioEBaixo(
  WidgetTester tester,
  ImageProvider fonte, {
  required int escala,
  required int posicaoY,
}) async {
  final chave = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: RepaintBoundary(
          key: chave,
          child: SizedBox(
            width: Medidas.larguraDoBannerNoCartao,
            height: Medidas.faixaDoPerfil,
            child: PlacaDoBanner(cor: const Color(0xFF000000), fonte: fonte, escala: escala, posicaoY: posicaoY),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  final limite = chave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final pixels = (await tester.runAsync(() async => (await (await limite.toImage()).toByteData())!))!;
  final largura = Medidas.larguraDoBannerNoCartao.toInt();
  String ponto(int x, int y) {
    final inicio = (y * largura + x) * 4;
    return _nome(pixels.getUint8(inicio), pixels.getUint8(inicio + 1), pixels.getUint8(inicio + 2));
  }

  return [ponto(largura ~/ 2, 4), ponto(largura ~/ 2, 40), ponto(largura ~/ 2, 75)];
}

void main() {
  testWidgets('sem fonte a placa é só a cor', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(width: 100, height: 40, child: PlacaDoBanner(cor: Color(0xFF3A7BD5))),
      ),
    );

    expect(find.byType(RawImage), findsNothing);
    expect(find.byType(PlacaDeCor), findsOneWidget);
  });

  testWidgets('foto 16:9 com zoom: a posição 0 mostra o topo, a 50 o meio e a 100 a base', (tester) async {
    final foto = await tresFaixas(tester, 160, 90);

    expect(await coresDeCimaMeioEBaixo(tester, foto, escala: 300, posicaoY: 0), [_vermelho, _vermelho, _vermelho]);
    expect(await coresDeCimaMeioEBaixo(tester, foto, escala: 300, posicaoY: 50), [_verde, _verde, _verde]);
    expect(await coresDeCimaMeioEBaixo(tester, foto, escala: 300, posicaoY: 100), [_azul, _azul, _azul]);
  });

  testWidgets('foto 16:9 em zoom 100 cabe inteira na altura e a posição não muda nada', (tester) async {
    final foto = await tresFaixas(tester, 160, 90);
    final esperado = [_vermelho, _verde, _azul];

    for (final posicao in [0, 50, 100]) {
      expect(await coresDeCimaMeioEBaixo(tester, foto, escala: 100, posicaoY: posicao), esperado);
    }
  });

  testWidgets('na posição 50 o zoom cresce pelo centro, como o Kotlin sempre desenhou', (tester) async {
    final foto = await tresFaixas(tester, 160, 90);

    expect(await coresDeCimaMeioEBaixo(tester, foto, escala: 150, posicaoY: 50), [_vermelho, _verde, _azul]);
  });

  testWidgets('imagem panorâmica sobra na altura: sem zoom a posição empurra a imagem para cima ou para baixo', (
    tester,
  ) async {
    final foto = await tresFaixas(tester, 640, 120);

    expect(await coresDeCimaMeioEBaixo(tester, foto, escala: 100, posicaoY: 0), [_vermelho, _azul, _fundo]);
    expect(await coresDeCimaMeioEBaixo(tester, foto, escala: 100, posicaoY: 50), [_fundo, _verde, _fundo]);
    expect(await coresDeCimaMeioEBaixo(tester, foto, escala: 100, posicaoY: 100), [_fundo, _vermelho, _azul]);
  });

  testWidgets('fluxo que se descarta ao perder o ouvinte não derruba a placa ao sair da tela', (tester) async {
    final foto = await umaImagemSemCache(tester);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(width: 100, height: 40, child: PlacaDoBanner(fonte: foto)),
      ),
    );
    await tester.pump();
    expect(find.byType(RawImage), findsOneWidget);

    await tester.pumpWidget(const SizedBox());

    expect(tester.takeException(), isNull);
  });

  testWidgets('trocar a fonte depois de o fluxo anterior se descartar também não lança', (tester) async {
    final primeira = await umaImagemSemCache(tester);
    final segunda = await umaImagemSemCache(tester);
    Widget placa(ImageProvider fonte) => Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(width: 100, height: 40, child: PlacaDoBanner(fonte: fonte)),
    );
    await tester.pumpWidget(placa(primeira));
    await tester.pump();

    await tester.pumpWidget(placa(segunda));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(RawImage), findsOneWidget);
  });
}
