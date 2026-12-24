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

  testWidgets('a peça de antes fica à esquerda do cartão, a 8 dp, na altura do meio dele', (tester) async {
    const antes = SizedBox(key: Key('antes'), width: 34, height: 34);
    await tester.pumpWidget(app(Campo(rotulo: 'Recado', controle: TextEditingController(), antes: antes)));

    final peca = tester.getRect(find.byKey(const Key('antes')));
    final cartao = tester.getRect(find.byType(CartaoDeCampo));
    expect(peca.right + 8, cartao.left);
    expect(peca.center.dy, closeTo(cartao.center.dy, 0.01));
    expect(cartao.right, tester.getRect(find.byType(Campo)).right);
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

  group('várias linhas', () {
    testWidgets('o campo repassa o mínimo e o máximo de linhas e fica mais alto que o de uma linha', (tester) async {
      await tester.pumpWidget(app(Campo(rotulo: 'Sobre', controle: TextEditingController())));
      final umaLinha = tester.getSize(find.byType(CartaoDeCampo)).height;

      await tester.pumpWidget(
        app(Campo(rotulo: 'Sobre', controle: TextEditingController(), linhasMinimas: 3, linhasMaximas: 6)),
      );

      final editavel = tester.widget<EditableText>(find.byType(EditableText));
      expect((editavel.minLines, editavel.maxLines), (3, 6));
      expect(tester.getSize(find.byType(CartaoDeCampo)).height, greaterThan(umaLinha));
    });
  });

  group('contador de caracteres', () {
    Widget comLimite(TextEditingController controle) => app(
      Campo(
        rotulo: 'Nome',
        controle: controle,
        limite: 20,
        rotuloDoContador: (restante) => restante < 0 ? 'Excede em ${-restante}' : 'Restam $restante',
      ),
    );

    testWidgets('fica escondido até 90% do limite, e o campo não muda de lugar quando ele aparece', (tester) async {
      final semantica = tester.ensureSemantics();
      final controle = TextEditingController(text: 'a' * 18);
      await tester.pumpWidget(comLimite(controle));
      final antes = tester.getRect(find.byType(CartaoDeCampo));

      expect(find.bySemanticsLabel(RegExp('Restam|Excede')), findsNothing);

      controle.text = 'a' * 19;
      await tester.pump();

      expect(find.bySemanticsLabel('Restam 1'), findsOneWidget);
      expect(tester.getRect(find.byType(CartaoDeCampo)), antes);
      semantica.dispose();
    });

    testWidgets('mostra o que resta com a cor de apoio e o rótulo do leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(comLimite(TextEditingController(text: 'a' * 20)));

      expect(find.bySemanticsLabel('Restam 0'), findsOneWidget);
      expect(tester.widget<Text>(find.text('0')).style?.color, isNot(Cores.danger));
      semantica.dispose();
    });

    testWidgets('passando do limite o número fica negativo, em vermelho, e o leitor ouve o excesso', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(comLimite(TextEditingController(text: 'a' * 23)));

      expect(find.bySemanticsLabel('Excede em 3'), findsOneWidget);
      expect(tester.widget<Text>(find.text('-3')).style?.color, Cores.danger);
      semantica.dispose();
    });

    testWidgets('acompanha o que se digita sem pedir nada ao dono do campo', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(comLimite(TextEditingController()));
      expect(find.bySemanticsLabel(RegExp('Restam|Excede')), findsNothing);

      await tester.tap(find.byType(EditableText));
      await tester.enterText(find.byType(EditableText), 'a' * 19);
      await tester.pump();

      expect(find.bySemanticsLabel('Restam 1'), findsOneWidget);
      semantica.dispose();
    });
  });
}
