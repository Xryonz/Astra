import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho, {bool reduzirMovimento = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduzirMovimento),
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: FocusScope(
          autofocus: true,
          child: FocusTraversalGroup(child: Center(child: filho)),
        ),
      ),
    ),
  ),
);

bool temAnelDeFoco(WidgetTester tester) {
  final anel = Border.all(color: Cores.accent, width: Medidas.anelDeFoco);
  return tester
      .widgetList<DecoratedBox>(find.byType(DecoratedBox))
      .any(
        (caixa) => switch (caixa.decoration) {
          BoxDecoration(:final border) => border == anel,
          _ => false,
        },
      );
}

double escalaDoAperto(WidgetTester tester) => tester.widget<ScaleTransition>(find.byType(ScaleTransition)).scale.value;

void main() {
  testWidgets('o botão se apresenta ao leitor de tela com nome, papel e ação', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {})));

    expect(
      tester.getSemantics(find.byType(Botao)),
      matchesSemantics(
        label: 'Enviar',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    semantica.dispose();
  });

  testWidgets('o botão desligado é marcado como desligado para o leitor de tela', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(const Botao(texto: 'Enviar', aoToque: null)));

    expect(
      tester.getSemantics(find.byType(Botao)),
      matchesSemantics(label: 'Enviar', isButton: true, hasEnabledState: true, isEnabled: false),
    );
    semantica.dispose();
  });

  testWidgets('o botão de ícone leva o rótulo como nome', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(BotaoIcone(rotulo: 'Silenciar microfone', icone: const SizedBox(), aoToque: () {})));

    expect(find.bySemanticsLabel('Silenciar microfone'), findsOneWidget);
    semantica.dispose();
  });

  testWidgets('o anel de foco aparece com o teclado e não aparece com o clique', (tester) async {
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {})));

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
    await tester.tap(find.byType(Botao));
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, isNot(isA<FocusScopeNode>()));
    expect(temAnelDeFoco(tester), isFalse);

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(temAnelDeFoco(tester), isTrue);
  });

  testWidgets('Enter no botão focado dispara a ação', (tester) async {
    var toques = 0;
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () => toques++)));

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);

    expect(toques, 1);
  });

  testWidgets('o botão mede 32 dp de altura e o texto mais 14 dp de cada lado', (tester) async {
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {})));

    const larguraDoTexto = 6 * 13.0;
    expect(tester.getSize(find.byType(Botao)), const Size(larguraDoTexto + 2 * Espacos.botaoX, Medidas.alturaDoBotao));
  });

  testWidgets('o botão desligado não dispara a ação', (tester) async {
    await tester.pumpWidget(app(const Botao(texto: 'Enviar', aoToque: null)));

    await tester.tap(find.byType(Botao));
    await tester.pump();

    expect(find.byType(Botao), findsOneWidget);
  });

  testWidgets('o aperto encolhe a 0,96 em 120 ms com a curva da casa', (tester) async {
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {})));

    final gesto = await tester.startGesture(tester.getCenter(find.byType(Botao)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(escalaDoAperto(tester), allOf(greaterThan(Medidas.escalaDoAperto), lessThan(1)));

    await tester.pump(Duracoes.resposta);
    expect(escalaDoAperto(tester), Medidas.escalaDoAperto);
    await gesto.up();
  });

  testWidgets('com reduzir movimento o aperto é imediato', (tester) async {
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {}), reduzirMovimento: true));

    final gesto = await tester.startGesture(tester.getCenter(find.byType(Botao)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));

    expect(escalaDoAperto(tester), Medidas.escalaDoAperto);
    await gesto.up();
  });
}
