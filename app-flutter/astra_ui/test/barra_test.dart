import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho, {bool reduzir = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduzir),
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: FocusScope(
          autofocus: true,
          child: FocusTraversalGroup(
            child: Overlay.wrap(
              child: Align(alignment: Alignment.topLeft, child: filho),
            ),
          ),
        ),
      ),
    ),
  ),
);

Widget barra({int? selecionado, int quantidade = 3}) => BarraLateral(
  selecionado: selecionado,
  filhos: [for (var i = 0; i < quantidade; i++) SizedBox(key: ValueKey(i))],
);

Finder get indicador => find.byWidgetPredicate(
  (widget) =>
      widget is DecoratedBox &&
      widget.decoration ==
          const BoxDecoration(
            borderRadius: Raios.itemDaBarra,
            border: Border.fromBorderSide(BorderSide(color: Cores.accent)),
          ),
);

double raioDoIndicador(WidgetTester tester) {
  final caixa = tester.widget<DecoratedBox>(
    find.byWidgetPredicate(
      (widget) =>
          widget is DecoratedBox &&
          widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).border == const Border.fromBorderSide(BorderSide(color: Cores.accent)),
    ),
  );
  return ((caixa.decoration as BoxDecoration).borderRadius! as BorderRadius).topLeft.x;
}

double raio(WidgetTester tester) {
  final caixa = tester.widget<DecoratedBox>(
    find.descendant(of: find.byType(AnimatedContainer), matching: find.byType(DecoratedBox)).first,
  );
  return ((caixa.decoration as BoxDecoration).borderRadius! as BorderRadius).topLeft.x;
}

int aneisDeFoco(WidgetTester tester) {
  final anel = Border.all(color: Cores.accent, width: Medidas.anelDeFoco);
  return tester
      .widgetList<DecoratedBox>(find.byType(DecoratedBox))
      .where((caixa) => caixa.decoration is BoxDecoration && (caixa.decoration as BoxDecoration).border == anel)
      .length;
}

Color? fundo(WidgetTester tester) {
  final caixa = tester.widget<DecoratedBox>(
    find.descendant(of: find.byType(AnimatedContainer), matching: find.byType(DecoratedBox)).first,
  );
  return (caixa.decoration as BoxDecoration).color;
}

ItemDaBarra item({
  VoidCallback? aoToque,
  bool selecionado = false,
  Widget? balao = const Text('Órbita'),
}) => ItemDaBarra(
  rotulo: 'Órbita',
  aoToque: aoToque,
  selecionado: selecionado,
  balao: balao,
  child: const Text('Ó'),
);

Future<TestGesture> passarMouse(WidgetTester tester, Finder alvo) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: const Offset(400, 400));
  addTearDown(mouse.removePointer);
  await mouse.moveTo(tester.getCenter(alvo));
  await tester.pump();
  return mouse;
}

void main() {
  group('BarraLateral', () {
    testWidgets('cada filho ocupa um quadrado do tamanho do alvo, com o respiro do menu entre eles', (tester) async {
      await tester.pumpWidget(app(barra()));

      final retangulos = [for (var i = 0; i < 3; i++) tester.getRect(find.byKey(ValueKey(i)))];
      expect(retangulos.map((r) => r.size).toSet(), {const Size.square(Medidas.alvoDoIcone)});
      expect(retangulos[1].top - retangulos[0].bottom, Espacos.respiroDoMenu);
      expect(retangulos[2].top - retangulos[1].bottom, Espacos.respiroDoMenu);
    });

    testWidgets('o indicador envolve o item selecionado desde o primeiro quadro', (tester) async {
      await tester.pumpWidget(app(barra(selecionado: 1)));

      expect(tester.getRect(indicador), tester.getRect(find.byKey(const ValueKey(1))));
    });

    testWidgets('o indicador da seleção tem cantos de 12 dp', (tester) async {
      await tester.pumpWidget(app(barra(selecionado: 1)));

      expect(raioDoIndicador(tester), 12);
    });

    testWidgets('sem seleção não há indicador', (tester) async {
      await tester.pumpWidget(app(barra()));

      expect(indicador, findsNothing);
    });

    testWidgets('descendo, a ponta de baixo chega em 220 ms e a de cima só em 300 ms', (tester) async {
      await tester.pumpWidget(app(barra(selecionado: 0)));
      await tester.pumpWidget(app(barra(selecionado: 2)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 230));

      final alvo = tester.getRect(find.byKey(const ValueKey(2)));
      expect(tester.getRect(indicador).bottom, alvo.bottom);
      expect(tester.getRect(indicador).top, isNot(alvo.top));

      await tester.pump(const Duration(milliseconds: 80));

      expect(tester.getRect(indicador), alvo);
    });

    testWidgets('subindo, a ponta de cima chega em 220 ms e a de baixo só em 300 ms', (tester) async {
      await tester.pumpWidget(app(barra(selecionado: 2)));
      await tester.pumpWidget(app(barra(selecionado: 0)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 230));

      final alvo = tester.getRect(find.byKey(const ValueKey(0)));
      expect(tester.getRect(indicador).top, alvo.top);
      expect(tester.getRect(indicador).bottom, isNot(alvo.bottom));

      await tester.pump(const Duration(milliseconds: 80));

      expect(tester.getRect(indicador), alvo);
    });

    testWidgets('a curva espacial passa um pouco do alvo no caminho e volta a ele', (tester) async {
      await tester.pumpWidget(app(barra(selecionado: 0)));
      await tester.pumpWidget(app(barra(selecionado: 2)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 125));

      final alvo = tester.getRect(find.byKey(const ValueKey(2)));
      expect(tester.getRect(indicador).bottom, greaterThan(alvo.bottom));
      expect(tester.getRect(indicador).bottom - alvo.bottom, lessThan(2));
    });

    testWidgets('com o movimento reduzido o indicador vai direto ao item', (tester) async {
      await tester.pumpWidget(app(barra(selecionado: 0), reduzir: true));
      await tester.pumpWidget(app(barra(selecionado: 2), reduzir: true));
      await tester.pump();
      await tester.pump();

      expect(tester.getRect(indicador), tester.getRect(find.byKey(const ValueKey(2))));
    });

    testWidgets('o item selecionado continua recebendo toque e mouse por baixo do indicador', (tester) async {
      var toques = 0;
      await tester.pumpWidget(
        app(
          BarraLateral(
            selecionado: 0,
            filhos: [item(aoToque: () => toques++)],
          ),
        ),
      );

      await tester.tap(find.text('Ó'));
      expect(toques, 1);

      await passarMouse(tester, find.text('Ó'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('Órbita'), findsOneWidget);
    });

    testWidgets('com muitos itens e pouca altura a barra rola sem estourar', (tester) async {
      await tester.pumpWidget(app(SizedBox(height: 200, child: barra(selecionado: 0, quantidade: 40))));

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(BarraLateral)).height, 200);
      expect(tester.getRect(find.byKey(const ValueKey(39))).top, greaterThanOrEqualTo(200));

      await tester.drag(find.byType(ListView), const Offset(0, -20000));
      await tester.pump();

      expect(tester.getRect(find.byKey(const ValueKey(39))).bottom, lessThanOrEqualTo(200));
    });

    testWidgets('a barra encolhe até o conteúdo quando há folga', (tester) async {
      await tester.pumpWidget(app(ConstrainedBox(constraints: const BoxConstraints(maxHeight: 600), child: barra())));

      expect(
        tester.getSize(find.byType(BarraLateral)),
        const Size(
          Medidas.alvoDoIcone + Espacos.respiroDoMenu * 2,
          Medidas.alvoDoIcone * 3 + Espacos.respiroDoMenu * 4,
        ),
      );
    });
  });

  group('ItemDaBarra', () {
    testWidgets('tocar chama o callback uma vez', (tester) async {
      var toques = 0;
      await tester.pumpWidget(
        app(
          SizedBox.square(
            dimension: Medidas.alvoDoIcone,
            child: item(aoToque: () => toques++),
          ),
        ),
      );

      await tester.tap(find.text('Ó'));

      expect(toques, 1);
    });

    testWidgets('o leitor de tela lê o rótulo, e não a inicial, como botão com estado de seleção', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          SizedBox.square(
            dimension: Medidas.alvoDoIcone,
            child: item(aoToque: () {}, selecionado: true),
          ),
        ),
      );

      expect(find.bySemanticsLabel('Ó'), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Órbita')),
        matchesSemantics(
          label: 'Órbita',
          isButton: true,
          isFocusable: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      semantica.dispose();
    });

    testWidgets('sem callback não é botão, não recebe o foco do Tab e não abre o balão pelo teclado', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app(SizedBox.square(dimension: Medidas.alvoDoIcone, child: item())));

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      expect(tester.getSemantics(find.bySemanticsLabel('Órbita')), matchesSemantics(label: 'Órbita'));
      expect(find.text('Órbita'), findsNothing);
      semantica.dispose();
    });

    testWidgets('dois itens inativos na barra são dois nós de leitura, não um texto só', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          BarraLateral(
            filhos: [
              item(),
              const ItemDaBarra(rotulo: 'Sala', child: Text('S')),
            ],
          ),
        ),
      );

      expect(find.bySemanticsLabel('Órbita'), findsOneWidget);
      expect(find.bySemanticsLabel('Sala'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('clicar no item dá foco a ele, para o teclado seguir dali', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          SizedBox.square(
            dimension: Medidas.alvoDoIcone,
            child: item(aoToque: () {}),
          ),
        ),
      );
      Matcher focado({required bool sim}) => matchesSemantics(
        label: 'Órbita',
        isButton: true,
        isFocusable: true,
        isFocused: sim,
        hasSelectedState: true,
        hasTapAction: true,
        hasFocusAction: true,
      );

      expect(tester.getSemantics(find.bySemanticsLabel('Órbita')), focado(sim: false));

      await tester.tap(find.text('Ó'));
      await tester.pump();

      expect(tester.getSemantics(find.bySemanticsLabel('Órbita')), focado(sim: true));
      semantica.dispose();
    });

    testWidgets('o balão não passa de 220 dp de largura e corta o texto comprido', (tester) async {
      await tester.pumpWidget(
        app(
          SizedBox.square(
            dimension: Medidas.alvoDoIcone,
            child: item(
              aoToque: () {},
              balao: Text('muito ' * 80, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
      );

      await passarMouse(tester, find.text('Ó'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      expect(tester.getSize(find.textContaining('muito')).width, lessThanOrEqualTo(220 - 2 * Espacos.dicaX));
      expect(tester.takeException(), isNull);
    });

    testWidgets('fora de seleção é círculo e ao selecionar vira quadrado de cantos de 12 dp em 160 ms', (tester) async {
      Widget tela({required bool selecionado}) => app(
        SizedBox.square(
          dimension: Medidas.alvoDoIcone,
          child: item(aoToque: () {}, selecionado: selecionado),
        ),
      );
      await tester.pumpWidget(tela(selecionado: false));
      expect(raio(tester), Medidas.alvoDoIcone / 2);

      await tester.pumpWidget(tela(selecionado: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(raio(tester), inExclusiveRange(12, Medidas.alvoDoIcone / 2));

      await tester.pump(const Duration(milliseconds: 120));
      expect(raio(tester), 12);
    });

    testWidgets('o balão só aparece 90 ms depois de o mouse chegar e some quando ele sai', (tester) async {
      await tester.pumpWidget(
        app(
          SizedBox.square(
            dimension: Medidas.alvoDoIcone,
            child: item(aoToque: () {}),
          ),
        ),
      );

      final mouse = await passarMouse(tester, find.text('Ó'));
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('Órbita'), findsNothing);

      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();
      expect(find.text('Órbita'), findsOneWidget);

      await mouse.moveTo(const Offset(400, 400));
      await tester.pump();
      expect(find.text('Órbita'), findsNothing);
    });

    testWidgets('o balão tem cantos de 12 dp', (tester) async {
      await tester.pumpWidget(
        app(
          SizedBox.square(
            dimension: Medidas.alvoDoIcone,
            child: item(aoToque: () {}),
          ),
        ),
      );

      await passarMouse(tester, find.text('Ó'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      final caixa = tester.widget<DecoratedBox>(
        find.ancestor(
          of: find.text('Órbita'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).color == Cores.overlay,
          ),
        ),
      );
      expect(((caixa.decoration as BoxDecoration).borderRadius! as BorderRadius).topLeft.x, 12);
    });

    testWidgets('o balão fica 8 dp à direita do item, centrado na altura dele', (tester) async {
      await tester.pumpWidget(
        app(
          SizedBox.square(
            dimension: Medidas.alvoDoIcone,
            child: item(aoToque: () {}),
          ),
        ),
      );

      await passarMouse(tester, find.text('Ó'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      final tile = tester.getRect(find.byType(ItemDaBarra));
      final texto = tester.getRect(find.text('Órbita'));
      expect(texto.left, tile.right + Espacos.rodapeDoDialogo + Espacos.dicaX);
      expect(texto.center.dy, closeTo(tile.center.dy, 0.01));
    });

    testWidgets('item sem balão não abre nada ao passar o mouse', (tester) async {
      await tester.pumpWidget(
        app(
          SizedBox.square(
            dimension: Medidas.alvoDoIcone,
            child: item(aoToque: () {}, balao: null),
          ),
        ),
      );

      await passarMouse(tester, find.text('Ó'));
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);
      expect(find.text('Órbita'), findsNothing);
    });

    testWidgets('passar o mouse clareia o fundo do item ativo, mas não o do inativo', (tester) async {
      await tester.pumpWidget(
        app(
          SizedBox.square(
            dimension: Medidas.alvoDoIcone,
            child: item(aoToque: () {}),
          ),
        ),
      );
      expect(fundo(tester), Cores.overlay);

      await passarMouse(tester, find.text('Ó'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(fundo(tester), Cores.hover);

      await tester.pumpWidget(app(SizedBox.square(dimension: Medidas.alvoDoIcone, child: item())));
      await tester.pump(const Duration(milliseconds: 200));
      expect(fundo(tester), Cores.overlay);
    });

    testWidgets('com o teclado o foco desenha o anel e abre o balão, e sair do foco fecha', (tester) async {
      await tester.pumpWidget(
        app(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: Medidas.alvoDoIcone,
                child: item(aoToque: () {}),
              ),
              SizedBox.square(
                dimension: Medidas.alvoDoIcone,
                child: ItemDaBarra(rotulo: 'Sala', aoToque: () {}, child: const Text('S')),
              ),
            ],
          ),
        ),
      );

      expect(aneisDeFoco(tester), 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('Órbita'), findsOneWidget);
      expect(aneisDeFoco(tester), 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.text('Órbita'), findsNothing);
      expect(aneisDeFoco(tester), 1);
    });

    testWidgets('Enter no item focado chama o callback', (tester) async {
      var toques = 0;
      await tester.pumpWidget(
        app(
          SizedBox.square(
            dimension: Medidas.alvoDoIcone,
            child: item(aoToque: () => toques++),
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(toques, 1);
      await tester.pump(const Duration(milliseconds: 100));
    });
  });
}
