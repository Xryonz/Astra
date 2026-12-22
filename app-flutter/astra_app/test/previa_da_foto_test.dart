import 'dart:io';
import 'dart:ui' as ui;

import 'package:astra_app/foto_do_perfil.dart';
import 'package:astra_app/src/rust/api/foto_de_perfil.dart' show ErroDaFoto;
import 'package:flutter/painting.dart' show Size;
import 'package:flutter_test/flutter_test.dart';

Future<String> gravarPng(Directory pasta, int largura, int altura) async {
  final imagem = await createTestImage(width: largura, height: altura);
  final dados = await imagem.toByteData(format: ui.ImageByteFormat.png);
  final arquivo = File('${pasta.path}/foto_${largura}x$altura.png')..writeAsBytesSync(dados!.buffer.asUint8List());
  return arquivo.path;
}

Future<PreviaDaFoto> decodificar(WidgetTester tester, String caminho) async {
  final previa = (await tester.runAsync(() => decodificarPrevia(caminho)))!;
  addTearDown(previa.liberar);
  return previa;
}

Future<Object?> erroAoDecodificar(WidgetTester tester, String caminho) async {
  return tester.runAsync<Object?>(() async {
    try {
      (await decodificarPrevia(caminho)).liberar();
      return null;
    } catch (erro) {
      return erro;
    }
  });
}

Future<List<int>> corEm(WidgetTester tester, PreviaDaFoto previa, int x, int y) async {
  final dados = (await tester.runAsync(() => previa.imagem.toByteData()))!;
  final inicio = (y * previa.imagem.width + x) * 4;
  return [for (var i = 0; i < 3; i++) dados.getUint8(inicio + i)];
}

void main() {
  late Directory pasta;

  setUp(() => pasta = Directory.systemTemp.createTempSync('astra-previa'));

  tearDown(() => pasta.deleteSync(recursive: true));

  group('o tamanho', () {
    testWidgets('imagem pequena fica do tamanho que tem', (tester) async {
      final caminho = (await tester.runAsync(() => gravarPng(pasta, 40, 20)))!;

      final previa = await decodificar(tester, caminho);

      expect(previa.tamanho, const Size(40, 20));
      expect((previa.imagem.width, previa.imagem.height), (40, 20));
    });

    testWidgets('imagem larga é reduzida pela largura, e o tamanho é o da original', (tester) async {
      final caminho = (await tester.runAsync(() => gravarPng(pasta, 2000, 500)))!;

      final previa = await decodificar(tester, caminho);

      expect(previa.tamanho, const Size(2000, 500));
      expect((previa.imagem.width, previa.imagem.height), (1024, 256));
    });

    testWidgets('imagem alta é reduzida pela altura, e o tamanho é o da original', (tester) async {
      final caminho = (await tester.runAsync(() => gravarPng(pasta, 500, 2000)))!;

      final previa = await decodificar(tester, caminho);

      expect(previa.tamanho, const Size(500, 2000));
      expect((previa.imagem.width, previa.imagem.height), (256, 1024));
    });

    testWidgets('imagem quadrada grande é reduzida dos dois lados', (tester) async {
      final caminho = (await tester.runAsync(() => gravarPng(pasta, 1500, 1500)))!;

      final previa = await decodificar(tester, caminho);

      expect(previa.tamanho, const Size(1500, 1500));
      expect((previa.imagem.width, previa.imagem.height), (1024, 1024));
    });

    testWidgets('imagem com o lado exato do limite não é mexida', (tester) async {
      final caminho = (await tester.runAsync(() => gravarPng(pasta, 1024, 512)))!;

      final previa = await decodificar(tester, caminho);

      expect((previa.imagem.width, previa.imagem.height), (1024, 512));
    });
  });

  group('a orientação do JPEG', () {
    testWidgets('com orientação 6 o tamanho já vem girado, como a pessoa vê', (tester) async {
      final previa = await decodificar(tester, 'test/fixtures/jpeg_girado.jpg');

      expect(previa.tamanho, const Size(20, 40));
      expect((previa.imagem.width, previa.imagem.height), (20, 40));
    });

    testWidgets('com orientação 6 a metade vermelha do original vai para cima', (tester) async {
      final previa = await decodificar(tester, 'test/fixtures/jpeg_girado.jpg');

      final emCima = await corEm(tester, previa, 10, 5);
      final embaixo = await corEm(tester, previa, 10, 35);

      expect(emCima[0], greaterThan(150));
      expect(emCima[2], lessThan(90));
      expect(embaixo[2], greaterThan(150));
      expect(embaixo[0], lessThan(90));
    });

    testWidgets('sem orientação o tamanho é o do arquivo', (tester) async {
      final previa = await decodificar(tester, 'test/fixtures/jpeg_reto.jpg');

      expect(previa.tamanho, const Size(40, 20));
    });
  });

  group('o que não é imagem', () {
    testWidgets('bytes soltos viram imagem recusada', (tester) async {
      final arquivo = File('${pasta.path}/nota.png')..writeAsStringSync('isto não é uma imagem');

      expect(await erroAoDecodificar(tester, arquivo.path), ErroDaFoto.imagemRecusada);
    });

    testWidgets('arquivo vazio vira imagem recusada', (tester) async {
      final arquivo = File('${pasta.path}/vazio.png')..writeAsBytesSync([]);

      expect(await erroAoDecodificar(tester, arquivo.path), ErroDaFoto.imagemRecusada);
    });
  });
}
