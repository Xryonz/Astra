import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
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

final dois = Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    ItemDeLista(aoToque: () {}, child: const Text('Órbita')),
    ItemDeLista(aoToque: () {}, child: const Text('Sala')),
  ],
);

bool itemComFoco(WidgetTester tester, String texto) {
  final item = tester.element(find.ancestor(of: find.text(texto), matching: find.byType(ItemDeLista)));
  var dentro = false;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((ancestral) {
    dentro = ancestral == item;
    return !dentro;
  });
  return dentro;
}

void main() {
  testWidgets('sem teclado nenhum item tem anel', (tester) async {
    await tester.pumpWidget(app(dois));

    expect(aneisDeFoco(tester), 0);
  });

  testWidgets('Tab leva o foco item a item e desenha o anel só no focado', (tester) async {
    await tester.pumpWidget(app(dois));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(itemComFoco(tester, 'Órbita'), isTrue);
    expect(itemComFoco(tester, 'Sala'), isFalse);
    expect(aneisDeFoco(tester), 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(itemComFoco(tester, 'Órbita'), isFalse);
    expect(itemComFoco(tester, 'Sala'), isTrue);
    expect(aneisDeFoco(tester), 1);
  });

  testWidgets('clicar no item dá foco a ele, para o teclado seguir dali, mas não desenha o anel', (tester) async {
    await tester.pumpWidget(app(dois));

    await tester.tap(find.text('Sala'));
    await tester.pump();

    expect(itemComFoco(tester, 'Sala'), isTrue);
    expect(aneisDeFoco(tester), 0);
  });

  testWidgets('o leitor de tela enxerga o item como focável e sabe quando ele está focado', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(ItemDeLista(aoToque: () {}, child: const Text('Órbita'))));

    expect(
      tester.getSemantics(find.byType(ItemDeLista)),
      matchesSemantics(
        label: 'Órbita',
        isButton: true,
        hasSelectedState: true,
        hasTapAction: true,
        isFocusable: true,
        isFocused: false,
        hasFocusAction: true,
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(
      tester.getSemantics(find.byType(ItemDeLista)),
      matchesSemantics(
        label: 'Órbita',
        isButton: true,
        hasSelectedState: true,
        hasTapAction: true,
        isFocusable: true,
        isFocused: true,
        hasFocusAction: true,
      ),
    );
    semantica.dispose();
  });

  testWidgets('o item sem ação é só texto para o leitor de tela: sem papel de botão e sem foco', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(const ItemDeLista(child: Text('Sala'))));

    expect(tester.getSemantics(find.byType(ItemDeLista)), matchesSemantics(label: 'Sala'));
    semantica.dispose();
  });

  testWidgets('tocar no item com ação chama aoToque uma vez e dá foco a ele', (tester) async {
    var toques = 0;
    await tester.pumpWidget(
      app(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ItemDeLista(aoToque: () => toques++, child: const Text('Órbita')),
            const ItemDeLista(child: Text('Sala')),
          ],
        ),
      ),
    );

    await tester.tap(find.text('Órbita'));
    await tester.pump();

    expect(toques, 1);
    expect(itemComFoco(tester, 'Órbita'), isTrue);
  });

  testWidgets('Enter e espaço no item focado chamam aoToque', (tester) async {
    var toques = 0;
    await tester.pumpWidget(app(ItemDeLista(aoToque: () => toques++, child: const Text('Órbita'))));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);

    expect(toques, 2);
  });

  testWidgets('o item sem ação fica fora do Tab e o clique nele não toma o foco de ninguém', (tester) async {
    await tester.pumpWidget(
      app(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ItemDeLista(child: Text('Sala')),
            ItemDeLista(aoToque: () {}, child: const Text('Órbita')),
            const ItemDeLista(child: Text('Mesa')),
          ],
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(itemComFoco(tester, 'Órbita'), isTrue);
    expect(itemComFoco(tester, 'Sala'), isFalse);
    expect(itemComFoco(tester, 'Mesa'), isFalse);

    await tester.tap(find.text('Sala'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(itemComFoco(tester, 'Órbita'), isTrue);
    expect(itemComFoco(tester, 'Sala'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('o fundo vira hover com o mouse em cima só quando o item tem ação', (tester) async {
    await tester.pumpWidget(
      app(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ItemDeLista(aoToque: () {}, child: const Text('Órbita')),
            const ItemDeLista(child: Text('Sala')),
          ],
        ),
      ),
    );
    Color? fundoDe(String texto) =>
        (tester
                    .widgetList<DecoratedBox>(
                      find.descendant(
                        of: find.ancestor(of: find.text(texto), matching: find.byType(Cartao)),
                        matching: find.byType(DecoratedBox),
                      ),
                    )
                    .first
                    .decoration
                as BoxDecoration)
            .color;

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    expect(fundoDe('Órbita'), Cores.base);

    await mouse.moveTo(tester.getCenter(find.text('Órbita')));
    await tester.pump();
    expect(fundoDe('Órbita'), Cores.hover);

    await mouse.moveTo(tester.getCenter(find.text('Sala')));
    await tester.pump();
    expect(fundoDe('Órbita'), Cores.base);
    expect(fundoDe('Sala'), Cores.base);
    await mouse.removePointer();
  });

  testWidgets('o item tem 12 dp de raio no fundo e no anel de foco', (tester) async {
    await tester.pumpWidget(app(ItemDeLista(aoToque: () {}, child: const Text('Órbita'))));

    final caixas = tester.widgetList<DecoratedBox>(
      find.descendant(of: find.byType(ItemDeLista), matching: find.byType(DecoratedBox)),
    );
    final fundo = caixas.firstWhere((caixa) => caixa.position == DecorationPosition.background).decoration;
    final anel = caixas.firstWhere((caixa) => caixa.position == DecorationPosition.foreground).decoration;
    expect((fundo as BoxDecoration).borderRadius, BorderRadius.circular(12));
    expect((anel as BoxDecoration).borderRadius, BorderRadius.circular(12));
  });

  testWidgets('item selecionado ganha borda e o leitor de tela o anuncia como botão selecionado', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(ItemDeLista(aoToque: () {}, selecionado: true, child: const Text('Órbita'))));

    final bordas = tester
        .widgetList<DecoratedBox>(find.descendant(of: find.byType(Cartao), matching: find.byType(DecoratedBox)))
        .map((caixa) => (caixa.decoration as BoxDecoration).border)
        .toList();
    expect(bordas, contains(Border.all(color: Cores.borderDim)));
    expect(
      tester.getSemantics(find.byType(ItemDeLista)),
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

  testWidgets('o item compacto tem 5 dp de respiro vertical, o comum 10 dp, e os dois 12 dp dos lados', (tester) async {
    const comum = Key('comum');
    const compacto = Key('compacto');
    await tester.pumpWidget(
      app(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ItemDeLista(child: SizedBox(key: comum, width: 40, height: 20)),
            ItemDeLista(compacto: true, child: SizedBox(key: compacto, width: 40, height: 20)),
          ],
        ),
      ),
    );

    final itens = find.byType(ItemDeLista);
    expect(tester.getSize(itens.first), const Size(64, 40));
    expect(tester.getSize(itens.last), const Size(64, 30));
    expect(tester.getTopLeft(find.byKey(comum)) - tester.getTopLeft(itens.first), const Offset(12, 10));
    expect(tester.getTopLeft(find.byKey(compacto)) - tester.getTopLeft(itens.last), const Offset(12, 5));
  });

  testWidgets('com autofoco o item nasce focado, com o anel visível no teclado e Enter dispara a ação', (tester) async {
    var toques = 0;
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    await tester.pumpWidget(app(ItemDeLista(autofoco: true, aoToque: () => toques++, child: const Text('Beto'))));
    await tester.pump();

    expect(aneisDeFoco(tester), 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(toques, 1);
  });

  testWidgets('sem autofoco o item não toma o foco ao nascer', (tester) async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    await tester.pumpWidget(app(ItemDeLista(aoToque: () {}, child: const Text('Beto'))));
    await tester.pump();

    expect(aneisDeFoco(tester), 0);
  });
}
