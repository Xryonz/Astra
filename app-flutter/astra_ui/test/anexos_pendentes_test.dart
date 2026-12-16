import 'package:astra_ui/astra_ui.dart';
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
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 400, child: filho),
          ),
        ),
      ),
    ),
  ),
);

const anexos = [
  AnexoPendente(nome: 'foto.png', detalhe: '1,2 MB'),
  AnexoPendente(nome: 'relatório.pdf'),
];

void main() {
  testWidgets('mostra o nome e o detalhe de cada anexo e um botão de remover por anexo', (tester) async {
    await tester.pumpWidget(
      app(AnexosPendentes(anexos: anexos, rotuloDeRemover: 'Remover', aoRemover: (_) {})),
    );
    expect(find.text('foto.png'), findsOneWidget);
    expect(find.text('1,2 MB'), findsOneWidget);
    expect(find.text('relatório.pdf'), findsOneWidget);
    expect(find.text('Remover'), findsNWidgets(2));
  });

  testWidgets('remover chama aoRemover com o índice do anexo tocado', (tester) async {
    final removidos = <int>[];
    await tester.pumpWidget(
      app(AnexosPendentes(anexos: anexos, rotuloDeRemover: 'Remover', aoRemover: removidos.add)),
    );
    await tester.tap(find.text('Remover').last);
    expect(removidos, [1]);
  });

  testWidgets('sem aoRemover os botões ficam desligados', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(const AnexosPendentes(anexos: anexos, rotuloDeRemover: 'Remover', aoRemover: null)));
    final botoes = find.widgetWithText(Botao, 'Remover');
    expect(botoes, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      expect(
        tester.getSemantics(botoes.at(i)),
        matchesSemantics(label: 'Remover', isButton: true, hasEnabledState: true, isEnabled: false),
      );
    }
    semantica.dispose();
  });

  testWidgets('nome comprido é cortado em uma linha', (tester) async {
    await tester.pumpWidget(
      app(
        AnexosPendentes(
          anexos: [AnexoPendente(nome: 'a' * 300, detalhe: '9 MB')],
          rotuloDeRemover: 'Remover',
          aoRemover: (_) {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.text('a' * 300)).width, lessThanOrEqualTo(Medidas.nomeDeArquivoMaximo));
  });
}
