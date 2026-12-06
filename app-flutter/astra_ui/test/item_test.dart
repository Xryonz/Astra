import 'package:astra_ui/astra_ui.dart';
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

const dois = Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    ItemDeLista(child: Text('Órbita')),
    ItemDeLista(child: Text('Sala')),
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
    await tester.pumpWidget(app(const ItemDeLista(child: Text('Órbita'))));

    expect(
      tester.getSemantics(find.byType(ItemDeLista)),
      matchesSemantics(label: 'Órbita', isFocusable: true, isFocused: false, hasFocusAction: true),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(
      tester.getSemantics(find.byType(ItemDeLista)),
      matchesSemantics(label: 'Órbita', isFocusable: true, isFocused: true, hasFocusAction: true),
    );
    semantica.dispose();
  });
}
