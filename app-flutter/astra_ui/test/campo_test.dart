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

Color? corDoAnel(WidgetTester tester) {
  final anel = tester
      .widgetList<DecoratedBox>(find.descendant(of: find.byType(Campo), matching: find.byType(DecoratedBox)))
      .firstWhere((caixa) => caixa.position == DecorationPosition.foreground);
  return (anel.decoration as BoxDecoration).border?.top.color;
}

void main() {
  testWidgets('o campo mostra o rótulo e se apresenta ao leitor de tela com o nome', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(Campo(rotulo: 'Mensagem', controle: TextEditingController())));

    expect(find.text('Mensagem'), findsOneWidget);
    expect(find.bySemanticsLabel('Mensagem'), findsWidgets);
    semantica.dispose();
  });

  testWidgets('o campo é um cartão de campo, e o rótulo fica a 6 dp acima dele', (tester) async {
    await tester.pumpWidget(app(Campo(rotulo: 'Mensagem', controle: TextEditingController())));

    final cartao = tester.getRect(find.byType(CartaoDeCampo));
    expect(tester.getRect(find.text('Mensagem')).bottom + 6, cartao.top);
    expect(cartao.width, 300);
  });

  testWidgets('o anel acende no destaque quando o campo está em uso e volta ao apagado ao sair', (tester) async {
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
    expect(corDoAnel(tester), Cores.anelApagado);

    await tester.tap(find.byType(EditableText));
    await tester.pumpAndSettle();
    expect(corDoAnel(tester), Cores.accent);

    outro.requestFocus();
    await tester.pumpAndSettle();
    expect(corDoAnel(tester), Cores.anelApagado);
  });

  testWidgets('tocar no respiro do cartão, longe do texto, dá o foco ao campo', (tester) async {
    await tester.pumpWidget(app(Campo(rotulo: 'Mensagem', controle: TextEditingController())));
    final cartao = tester.getRect(find.byType(CartaoDeCampo));
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isFalse);

    await tester.tapAt(Offset(cartao.center.dx, cartao.top + 3));
    await tester.pump();

    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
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
