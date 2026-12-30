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
          child: FocusTraversalGroup(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 480, child: filho),
            ),
          ),
        ),
      ),
    ),
  ),
);

Widget viva(List<String> registro) {
  var atual = '';
  return StatefulBuilder(
    builder: (context, setState) => ListaDeEscolha<String>(
      rotulo: 'Saída',
      descricao: 'Quem você ouve',
      opcoes: const [(valor: '', rotulo: 'Padrão do sistema'), (valor: 'Caixa', rotulo: 'Caixa')],
      escolhida: atual,
      aoEscolher: (valor) => setState(() {
        atual = valor;
        registro.add(valor);
      }),
    ),
  );
}

void main() {
  testWidgets('o toque numa linha escolhe o valor dela e o teclado volta com a seta', (tester) async {
    final registro = <String>[];
    await tester.pumpWidget(app(viva(registro)));

    await tester.tap(find.text('Caixa'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();

    expect(registro, ['Caixa', '']);
  });

  testWidgets('cada linha é lida como opção de grupo, marcada só a escolhida', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(viva([])));

    expect(
      tester.getSemantics(find.text('Padrão do sistema')),
      matchesSemantics(
        label: 'Padrão do sistema',
        isInMutuallyExclusiveGroup: true,
        hasCheckedState: true,
        isChecked: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantica.dispose();
  });
}
