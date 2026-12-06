import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: FocusScope(
      child: Center(child: SizedBox(width: 300, child: filho)),
    ),
  ),
);

Color? corDaBorda(WidgetTester tester) {
  final caixa = tester
      .widgetList<DecoratedBox>(find.byType(DecoratedBox))
      .firstWhere((c) => c.decoration is BoxDecoration && (c.decoration as BoxDecoration).color == Cores.base);
  return (caixa.decoration as BoxDecoration).border?.top.color;
}

void main() {
  testWidgets('o campo mostra o rótulo e se apresenta ao leitor de tela com o nome', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(Campo(rotulo: 'Mensagem', controle: TextEditingController())));

    expect(find.text('Mensagem'), findsOneWidget);
    expect(find.bySemanticsLabel('Mensagem'), findsWidgets);
    semantica.dispose();
  });

  testWidgets('a borda acende no destaque quando o campo está em uso e volta ao repouso ao sair', (tester) async {
    final controle = TextEditingController();
    final outro = FocusNode();
    addTearDown(outro.dispose);
    await tester.pumpWidget(
      app(
        Column(
          children: [
            Campo(rotulo: 'Mensagem', controle: controle),
            Focus(focusNode: outro, child: const SizedBox(height: 10)),
          ],
        ),
      ),
    );
    expect(corDaBorda(tester), Cores.borderDim);

    await tester.tap(find.byType(EditableText));
    await tester.pump();
    expect(corDaBorda(tester), Cores.accent);

    outro.requestFocus();
    await tester.pumpAndSettle();
    expect(corDaBorda(tester), Cores.borderDim);
  });

  testWidgets('o campo de senha oculta o texto e desliga correção e sugestões', (tester) async {
    await tester.pumpWidget(app(Campo(rotulo: 'Senha', controle: TextEditingController(), senha: true)));

    final editavel = tester.widget<EditableText>(find.byType(EditableText));
    expect(editavel.obscureText, isTrue);
    expect(editavel.autocorrect, isFalse);
    expect(editavel.enableSuggestions, isFalse);
  });

  testWidgets('o campo comum mostra o texto e mantém a correção ligada', (tester) async {
    await tester.pumpWidget(app(Campo(rotulo: 'E-mail', controle: TextEditingController())));

    final editavel = tester.widget<EditableText>(find.byType(EditableText));
    expect(editavel.obscureText, isFalse);
    expect(editavel.autocorrect, isTrue);
  });

  testWidgets('Enter chama aoEnviar uma vez', (tester) async {
    var envios = 0;
    await tester.pumpWidget(app(Campo(rotulo: 'Senha', controle: TextEditingController(), aoEnviar: () => envios++)));

    await tester.showKeyboard(find.byType(EditableText));
    await tester.testTextInput.receiveAction(TextInputAction.done);

    expect(envios, 1);
  });

  testWidgets('Enter sem aoEnviar não quebra', (tester) async {
    await tester.pumpWidget(app(Campo(rotulo: 'Senha', controle: TextEditingController())));

    await tester.showKeyboard(find.byType(EditableText));
    await tester.testTextInput.receiveAction(TextInputAction.done);

    expect(tester.takeException(), isNull);
  });

  testWidgets('com autofoco o campo já nasce com o foco', (tester) async {
    await tester.pumpWidget(app(Campo(rotulo: 'E-mail', controle: TextEditingController(), autofoco: true)));
    await tester.pump();

    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
  });

  testWidgets('o texto com acento passa inteiro do campo ao controle e a quem escuta', (tester) async {
    final controle = TextEditingController();
    String? ouvido;
    await tester.pumpWidget(app(Campo(rotulo: 'Mensagem', controle: controle, aoMudar: (valor) => ouvido = valor)));

    await tester.tap(find.byType(EditableText));
    await tester.enterText(find.byType(EditableText), 'ação, coração e órbita ÁÉÍÓÚ ãõç');

    expect(controle.text, 'ação, coração e órbita ÁÉÍÓÚ ãõç');
    expect(ouvido, controle.text);
  });
}
