import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho, {bool semAnimacao = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: semAnimacao),
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: FocusScope(
          autofocus: true,
          child: FocusTraversalGroup(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 640, child: filho),
            ),
          ),
        ),
      ),
    ),
  ),
);

LinhaDeChave linha({required bool ligada, ValueChanged<bool>? aoMudar, bool autofoco = false}) => LinhaDeChave(
  rotulo: 'Reduzir movimento',
  descricao: 'Desliga cascatas, pulsos e transições',
  ligada: ligada,
  aoMudar: aoMudar ?? (_) {},
  autofoco: autofoco,
);

final trilho = find.descendant(of: find.byType(LinhaDeChave), matching: find.byType(AnimatedContainer)).first;

final bolinha = find.byWidgetPredicate(
  (widget) => switch (widget) {
    DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle)) => true,
    _ => false,
  },
);

Color? corDaBolinha(WidgetTester tester) => switch (tester.widget<DecoratedBox>(bolinha).decoration) {
  BoxDecoration(:final color) => color,
  _ => null,
};

Color? corDoTrilho(WidgetTester tester) => switch (tester.widget<AnimatedContainer>(trilho).decoration) {
  BoxDecoration(:final color) => color,
  _ => null,
};

int aneisDeFoco(WidgetTester tester) {
  final anel = Border.all(color: Cores.accent, width: Medidas.anelDeFoco);
  return tester
      .widgetList<DecoratedBox>(find.byType(DecoratedBox))
      .where(
        (caixa) => switch (caixa.decoration) {
          BoxDecoration(:final border) => border == anel,
          _ => false,
        },
      )
      .length;
}

void main() {
  testWidgets('mostra o rótulo e a descrição', (tester) async {
    await tester.pumpWidget(app(linha(ligada: false)));

    expect(find.text('Reduzir movimento'), findsOneWidget);
    expect(find.text('Desliga cascatas, pulsos e transições'), findsOneWidget);
  });

  testWidgets('tocar no rótulo liga a chave desligada', (tester) async {
    final chamadas = <bool>[];
    await tester.pumpWidget(app(linha(ligada: false, aoMudar: chamadas.add)));

    await tester.tap(find.text('Reduzir movimento'));

    expect(chamadas, [true]);
  });

  testWidgets('tocar na descrição desliga a chave ligada', (tester) async {
    final chamadas = <bool>[];
    await tester.pumpWidget(app(linha(ligada: true, aoMudar: chamadas.add)));

    await tester.tap(find.text('Desliga cascatas, pulsos e transições'));

    expect(chamadas, [false]);
  });

  testWidgets('a linha inteira é o alvo, inclusive o vão à direita do trilho', (tester) async {
    final chamadas = <bool>[];
    await tester.pumpWidget(app(linha(ligada: false, aoMudar: chamadas.add)));

    await tester.tapAt(tester.getTopRight(find.byType(LinhaDeChave)) + const Offset(-4, 29));

    expect(chamadas, [true]);
  });

  testWidgets('Enter e Espaço no foco alternam', (tester) async {
    final chamadas = <bool>[];
    await tester.pumpWidget(app(linha(ligada: false, aoMudar: chamadas.add)));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);

    expect(chamadas, [true, true]);
  });

  testWidgets('com autofoco a linha nasce com o anel visível no teclado', (tester) async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    await tester.pumpWidget(app(linha(ligada: false, autofoco: true)));
    await tester.pump();

    expect(aneisDeFoco(tester), 1);
  });

  testWidgets('sem autofoco a linha não toma o foco nem mostra anel', (tester) async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    await tester.pumpWidget(app(linha(ligada: false)));
    await tester.pump();

    expect(aneisDeFoco(tester), 0);
  });

  testWidgets('o trilho tem 38 por 22 e a bolinha 16 por 16', (tester) async {
    await tester.pumpWidget(app(linha(ligada: false)));

    expect(tester.getSize(trilho), const Size(38, 22));
    expect(tester.getSize(bolinha), const Size(16, 16));
  });

  testWidgets('o trilho fica no fim da linha, a 20 dp da borda', (tester) async {
    await tester.pumpWidget(app(linha(ligada: false)));

    expect(tester.getTopRight(trilho).dx, 640 - Espacos.respiroDoDialogo);
  });

  testWidgets('desligada, a bolinha fica a 3 dp da esquerda e centrada na altura', (tester) async {
    await tester.pumpWidget(app(linha(ligada: false)));

    final deslocamento = tester.getTopLeft(bolinha) - tester.getTopLeft(trilho);

    expect(deslocamento, const Offset(3, 3));
  });

  testWidgets('ligada, a bolinha fica a 19 dp da esquerda, a 3 dp da direita', (tester) async {
    await tester.pumpWidget(app(linha(ligada: true)));
    await tester.pumpAndSettle();

    final deslocamento = tester.getTopLeft(bolinha) - tester.getTopLeft(trilho);

    expect(deslocamento, const Offset(19, 3));
    expect(tester.getTopRight(trilho).dx - tester.getTopRight(bolinha).dx, 3);
  });

  testWidgets('ligada, o trilho é o destaque e a bolinha é o vazio', (tester) async {
    await tester.pumpWidget(app(linha(ligada: true)));
    await tester.pumpAndSettle();

    expect(corDoTrilho(tester), Cores.accent);
    expect(corDaBolinha(tester), Cores.vazio);
  });

  testWidgets('desligada, o trilho é o overlay e a bolinha é o text3', (tester) async {
    await tester.pumpWidget(app(linha(ligada: false)));

    expect(corDoTrilho(tester), Cores.overlay);
    expect(corDaBolinha(tester), Cores.text3);
  });

  testWidgets('a borda do trilho é o destaque quando ligada e borderMid quando desligada', (tester) async {
    Color? borda() => switch (tester.widget<AnimatedContainer>(trilho).foregroundDecoration) {
      BoxDecoration(border: Border(top: BorderSide(:final color))) => color,
      _ => null,
    };

    await tester.pumpWidget(app(linha(ligada: false)));
    expect(borda(), Cores.borderMid);

    await tester.pumpWidget(app(linha(ligada: true)));
    await tester.pumpAndSettle();
    expect(borda(), Cores.accent);
  });

  testWidgets('a bolinha anda em 160 ms: no meio do caminho ainda não chegou', (tester) async {
    await tester.pumpWidget(app(linha(ligada: false)));
    await tester.pumpWidget(app(linha(ligada: true)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    final meio = tester.getTopLeft(bolinha).dx - tester.getTopLeft(trilho).dx;
    expect(meio, greaterThan(3));
    expect(meio, lessThan(19));

    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getTopLeft(bolinha).dx - tester.getTopLeft(trilho).dx, 19);
  });

  testWidgets('sem animações do sistema a bolinha chega de uma vez', (tester) async {
    await tester.pumpWidget(app(linha(ligada: false), semAnimacao: true));
    await tester.pumpWidget(app(linha(ligada: true), semAnimacao: true));
    await tester.pump();

    expect(tester.getTopLeft(bolinha).dx - tester.getTopLeft(trilho).dx, 19);
    expect(corDoTrilho(tester), Cores.accent);
  });

  testWidgets('a linha tem no mínimo 58 de altura', (tester) async {
    await tester.pumpWidget(app(linha(ligada: false)));

    expect(tester.getSize(find.byType(LinhaDeChave)).height, greaterThanOrEqualTo(Medidas.alturaDaLinhaDeConfiguracao));
  });

  testWidgets('com o mouse em cima a linha ganha o fundo hover e perde ao sair', (tester) async {
    await tester.pumpWidget(app(linha(ligada: false)));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    bool comHover() => tester
        .widgetList<DecoratedBox>(find.descendant(of: find.byType(LinhaDeChave), matching: find.byType(DecoratedBox)))
        .any(
          (caixa) => switch (caixa.decoration) {
            BoxDecoration(:final color) => color == Cores.hover,
            _ => false,
          },
        );

    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('Reduzir movimento')));
    await tester.pump();
    expect(comHover(), isTrue);

    await mouse.moveTo(const Offset(700, 500));
    await tester.pump();
    expect(comHover(), isFalse);
  });

  testWidgets('a semântica diz que é uma chave e o estado dela', (tester) async {
    final semantica = tester.ensureSemantics();

    await tester.pumpWidget(app(linha(ligada: true)));
    expect(
      tester.getSemantics(find.byType(LinhaDeChave)),
      isSemantics(hasToggledState: true, isToggled: true, isFocusable: true, hasTapAction: true),
    );

    await tester.pumpWidget(app(linha(ligada: false)));
    expect(
      tester.getSemantics(find.byType(LinhaDeChave)),
      isSemantics(hasToggledState: true, isToggled: false, isFocusable: true, hasTapAction: true),
    );
    semantica.dispose();
  });

  testWidgets('o nome acessível junta rótulo e descrição numa leitura só', (tester) async {
    final semantica = tester.ensureSemantics();

    await tester.pumpWidget(app(linha(ligada: false)));

    expect(
      tester.getSemantics(find.byType(LinhaDeChave)).getSemanticsData().label,
      'Reduzir movimento\nDesliga cascatas, pulsos e transições',
    );
    semantica.dispose();
  });

  testWidgets('a ação de toque da semântica alterna', (tester) async {
    final semantica = tester.ensureSemantics();
    final chamadas = <bool>[];
    await tester.pumpWidget(app(linha(ligada: false, aoMudar: chamadas.add)));

    tester.semantics.tap(find.semantics.byAction(SemanticsAction.tap));

    expect(chamadas, [true]);
    semantica.dispose();
  });
}
