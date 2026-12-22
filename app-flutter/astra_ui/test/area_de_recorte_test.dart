import 'dart:ui' as ui;

import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const lado = 200.0;

class Montagem {
  Montagem(this.tester, this.controle, this.preview);

  final WidgetTester tester;
  final ControleDoRecorte controle;
  final ui.Image preview;

  Finder get area => find.byType(AreaDeRecorte);

  Finder get nome => find.bySemanticsLabel('Enquadramento da foto');

  Rect get imagem => tester.getRect(find.byType(RawImage));

  Rect get janela => tester.getRect(area);
}

Future<Montagem> montar(
  WidgetTester tester, {
  double largura = 400,
  double altura = 200,
  bool autofoco = false,
  Tema tema = Tema.fabrica,
}) async {
  final preview = (await tester.runAsync(() => createTestImage(width: 40, height: 20)))!;
  final controle = ControleDoRecorte(imagem: Size(largura, altura));
  addTearDown(controle.dispose);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: TemaDoAstra(
        tema: tema,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: lado,
            child: AreaDeRecorte(
              controle: controle,
              preview: preview,
              rotulo: 'Enquadramento da foto',
              autofoco: autofoco,
            ),
          ),
        ),
      ),
    ),
  );
  return Montagem(tester, controle, preview);
}

Future<void> rolar(WidgetTester tester, Offset onde, double dy) async {
  final ponteiro = TestPointer(1, PointerDeviceKind.mouse);
  await tester.sendEventToBinding(ponteiro.hover(onde));
  await tester.sendEventToBinding(ponteiro.scroll(Offset(0, dy)));
}

CustomPaint mascara(WidgetTester tester) => tester.widget<CustomPaint>(
  find.descendant(of: find.byType(AreaDeRecorte), matching: find.byType(CustomPaint)).last,
);

Future<ByteData> pintar(WidgetTester tester, CustomPainter pintor, Size tamanho) async {
  final gravador = ui.PictureRecorder();
  pintor.paint(Canvas(gravador), tamanho);
  final imagem = await tester.runAsync(
    () => gravador.endRecording().toImage(tamanho.width.toInt(), tamanho.height.toInt()),
  );
  return (await tester.runAsync(() => imagem!.toByteData()))!;
}

void agir(WidgetTester tester, SemanticsAction acao) =>
    tester.semantics.performAction(find.semantics.byLabel('Enquadramento da foto'), acao);

int alfaEm(ByteData pixels, int largura, int x, int y) => pixels.getUint8((y * largura + x) * 4 + 3);

void main() {
  group('o que aparece', () {
    testWidgets('é um quadrado do tamanho da largura disponível', (tester) async {
      final m = await montar(tester);

      expect(m.janela.size, const Size(lado, lado));
    });

    testWidgets('sem zoom, a imagem larga enche a altura e sobra dos lados', (tester) async {
      final m = await montar(tester);

      expect(m.imagem, Rect.fromLTWH(m.janela.left - 100, m.janela.top, 400, 200));
    });

    testWidgets('com zoom 2 a imagem dobra e fica centrada', (tester) async {
      final m = await montar(tester);

      m.controle.definirZoom(2);
      await tester.pump();

      expect(m.imagem, Rect.fromLTWH(m.janela.left - 300, m.janela.top - 100, 800, 400));
    });

    testWidgets('a imagem acompanha o centro quando ele anda', (tester) async {
      final m = await montar(tester);
      m.controle.definirZoom(2);

      m.controle.mover(const Offset(20, 10));
      await tester.pump();

      expect(m.imagem.topLeft, m.janela.topLeft + const Offset(-340, -120));
    });

    testWidgets('o resto da imagem não aparece fora do quadrado', (tester) async {
      final m = await montar(tester);

      expect(find.descendant(of: m.area, matching: find.byType(ClipRRect)), findsOneWidget);
      final recorte = tester.renderObject<RenderClipRRect>(
        find.descendant(of: m.area, matching: find.byType(ClipRRect)),
      );
      expect(recorte.borderRadius, Raios.painelDeMenu);
    });

    testWidgets('o cursor sobre a área é a mão aberta', (tester) async {
      final m = await montar(tester);

      expect(
        find.descendant(
          of: m.area,
          matching: find.byWidgetPredicate((w) => w is MouseRegion && w.cursor == SystemMouseCursors.grab),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a imagem é esticada ao quadro, sem cortar, porque a prévia tem a mesma proporção', (tester) async {
      await montar(tester);

      expect(tester.widget<RawImage>(find.byType(RawImage)).fit, BoxFit.fill);
    });
  });

  group('a máscara redonda', () {
    testWidgets('escurece os cantos e deixa o círculo limpo', (tester) async {
      await montar(tester);
      final pintor = mascara(tester).painter!;

      final pixels = await pintar(tester, pintor, const Size(lado, lado));

      expect(alfaEm(pixels, 200, 2, 2), Tema.fabrica.veu.a * 255 ~/ 1);
      expect(alfaEm(pixels, 200, 197, 2), Tema.fabrica.veu.a * 255 ~/ 1);
      expect(alfaEm(pixels, 200, 2, 197), Tema.fabrica.veu.a * 255 ~/ 1);
      expect(alfaEm(pixels, 200, 197, 197), Tema.fabrica.veu.a * 255 ~/ 1);
      expect(alfaEm(pixels, 200, 100, 100), 0);
      expect(alfaEm(pixels, 200, 100, 3), 0);
      expect(alfaEm(pixels, 200, 3, 100), 0);
    });

    testWidgets('a máscara usa o véu do tema e só repinta quando ele muda', (tester) async {
      const outroVeu = Color(0x80123456);
      final fabrica = Tema.fabrica;
      final outro = Tema(
        vazio: fabrica.vazio,
        base: fabrica.base,
        raised: fabrica.raised,
        overlay: fabrica.overlay,
        hover: fabrica.hover,
        active: fabrica.active,
        accent: fabrica.accent,
        accentDim: fabrica.accentDim,
        anelApagado: fabrica.anelApagado,
        borderDim: fabrica.borderDim,
        borderMid: fabrica.borderMid,
        text1: fabrica.text1,
        text2: fabrica.text2,
        text3: fabrica.text3,
        veu: outroVeu,
        camadaSobre: fabrica.camadaSobre,
        comBordaDeRepouso: false,
      );
      await montar(tester);
      final padrao = mascara(tester).painter!;
      await montar(tester, tema: outro);
      final trocada = mascara(tester).painter!;
      await montar(tester);
      final igual = mascara(tester).painter!;

      expect(trocada.shouldRepaint(padrao), isTrue);
      expect(igual.shouldRepaint(padrao), isFalse);
      final pixels = await pintar(tester, trocada, const Size(lado, lado));
      final canto = 2 * 200 * 4 + 2 * 4;
      expect(pixels.getUint8(canto), closeTo(9, 1));
      expect(pixels.getUint8(canto + 2), closeTo(43, 1));
      expect(pixels.getUint8(canto + 3), 0x80);
    });

    testWidgets('não segura o toque: o arrasto chega por baixo', (tester) async {
      final m = await montar(tester);

      await tester.dragFrom(m.janela.center, const Offset(-50, 0));

      expect(m.controle.quadro.x, 150);
    });
  });

  group('arrastar', () {
    testWidgets('arrastar a imagem para a esquerda leva o enquadramento para a direita', (tester) async {
      final m = await montar(tester);

      await tester.dragFrom(m.janela.center, const Offset(-50, 0));

      expect(m.controle.quadro, (x: 150, y: 0, lado: 200));
    });

    testWidgets('o deslocamento conta em pixels da imagem, não da tela', (tester) async {
      final m = await montar(tester);
      m.controle.definirZoom(2);
      await tester.pump();

      await tester.dragFrom(m.janela.center, const Offset(-40, 20));

      expect(m.controle.quadro, (x: 170, y: 40, lado: 100));
    });

    testWidgets('não passa da borda da imagem', (tester) async {
      final m = await montar(tester);

      await tester.dragFrom(m.janela.center, const Offset(-400, 0));

      expect(m.controle.quadro.x, 200);
    });
  });

  group('roda do mouse', () {
    testWidgets('rolar para cima aproxima', (tester) async {
      final m = await montar(tester);

      await rolar(tester, m.janela.center, -100);

      expect(m.controle.zoom, 1.25);
    });

    testWidgets('rolar para baixo afasta', (tester) async {
      final m = await montar(tester);
      m.controle.definirZoom(2);

      await rolar(tester, m.janela.center, 100);

      expect(m.controle.zoom, 1.75);
    });

    testWidgets('quatrocentos pixels de rolagem valem um zoom inteiro', (tester) async {
      final m = await montar(tester);

      await rolar(tester, m.janela.center, -400);

      expect(m.controle.zoom, 2);
    });

    testWidgets('quem tem rolagem por cima não recebe o gesto de volta', (tester) async {
      final m = await montar(tester);
      final rolagem = ScrollController();
      addTearDown(rolagem.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            height: 300,
            child: SingleChildScrollView(
              controller: rolagem,
              child: Column(
                children: [
                  SizedBox(
                    width: lado,
                    child: AreaDeRecorte(controle: m.controle, preview: m.preview, rotulo: 'Enquadramento da foto'),
                  ),
                  const SizedBox(height: 600),
                ],
              ),
            ),
          ),
        ),
      );

      await rolar(tester, tester.getCenter(find.byType(AreaDeRecorte)), -100);

      expect(m.controle.zoom, 1.25);
      expect(rolagem.offset, 0);
    });
  });

  group('teclado', () {
    testWidgets('as setas movem a foto em passos de 8 dp da tela', (tester) async {
      final m = await montar(tester, autofoco: true);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(m.controle.centro, const Offset(208, 100));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(m.controle.centro, const Offset(192, 100));
    });

    testWidgets('com zoom, o passo da seta encolhe junto com a imagem', (tester) async {
      final m = await montar(tester, autofoco: true);
      m.controle.definirZoom(2);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);

      expect(m.controle.centro, const Offset(204, 100));
    });

    testWidgets('as setas para cima e para baixo movem na vertical', (tester) async {
      final m = await montar(tester, autofoco: true);
      m.controle.definirZoom(2);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(m.controle.centro, const Offset(200, 104));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(m.controle.centro, const Offset(200, 96));
    });

    testWidgets('+ e = aproximam; − afasta', (tester) async {
      final m = await montar(tester, autofoco: true);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await simulateKeyDownEvent(LogicalKeyboardKey.add, physicalKey: PhysicalKeyboardKey.equal);
      await simulateKeyUpEvent(LogicalKeyboardKey.add, physicalKey: PhysicalKeyboardKey.equal);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
      expect(m.controle.zoom, 1.75);
      await tester.sendKeyEvent(LogicalKeyboardKey.minus);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadSubtract);
      expect(m.controle.zoom, 1.25);
    });

    testWidgets('sem foco as teclas não fazem nada', (tester) async {
      final m = await montar(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);

      expect(m.controle.centro, const Offset(200, 100));
      expect(m.controle.zoom, 1);
    });

    testWidgets('tocar na área dá o foco a ela', (tester) async {
      final m = await montar(tester);

      await tester.dragFrom(m.janela.center, Offset.zero);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);

      expect(m.controle.zoom, 1.25);
    });

    testWidgets('o anel de foco aparece só com o teclado', (tester) async {
      final m = await montar(tester, autofoco: true);
      await tester.pump();
      Finder anel() => find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.position == DecorationPosition.foreground &&
            (widget.decoration as BoxDecoration).border != null,
      );

      expect(anel(), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();

      final decoracao = tester.widget<DecoratedBox>(anel()).decoration as BoxDecoration;
      expect(decoracao.border, Border.all(color: Tema.fabrica.accent, width: Medidas.anelDeFoco));
      expect(decoracao.borderRadius, Raios.painelDeMenu);
      expect(m.controle.zoom, 1);
    });
  });

  group('leitor de tela', () {
    testWidgets('anuncia o rótulo e o zoom em porcentagem', (tester) async {
      final semantica = tester.ensureSemantics();
      final m = await montar(tester);

      var no = tester.getSemantics(m.nome);
      expect(no.label, 'Enquadramento da foto');
      expect(no.value, '100%');

      m.controle.definirZoom(1.75);
      await tester.pump();
      no = tester.getSemantics(m.nome);
      expect(no.value, '175%');
      semantica.dispose();
    });

    testWidgets('aumentar e diminuir são ações do leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      final m = await montar(tester);
      m.controle.definirZoom(2);
      await tester.pump();

      expect(tester.getSemantics(m.nome).getSemanticsData().increasedValue, '225%');
      expect(tester.getSemantics(m.nome).getSemanticsData().decreasedValue, '175%');
      agir(tester, SemanticsAction.increase);
      expect(m.controle.zoom, 2.25);
      agir(tester, SemanticsAction.decrease);
      agir(tester, SemanticsAction.decrease);
      expect(m.controle.zoom, 1.75);
      semantica.dispose();
    });

    testWidgets('no limite a ação que não cabe some', (tester) async {
      final semantica = tester.ensureSemantics();
      final m = await montar(tester);

      expect(tester.getSemantics(m.nome), isNot(isSemantics(hasDecreaseAction: true)));
      expect(tester.getSemantics(m.nome), isSemantics(hasIncreaseAction: true));
      m.controle.definirZoom(4);
      await tester.pump();
      expect(tester.getSemantics(m.nome), isSemantics(hasDecreaseAction: true));
      expect(tester.getSemantics(m.nome), isNot(isSemantics(hasIncreaseAction: true)));
      semantica.dispose();
    });
  });
}
