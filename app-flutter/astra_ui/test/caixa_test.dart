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
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 400, child: filho),
          ),
        ),
      ),
    ),
  ),
);

Future<void> abrir(
  WidgetTester tester,
  TextEditingController controle, {
  VoidCallback? aoEnviar,
  bool desligada = false,
}) async {
  await tester.pumpWidget(
    app(
      CaixaDeMensagem(dica: 'Escreva em #geral…', controle: controle, aoEnviar: desligada ? null : (aoEnviar ?? () {})),
    ),
  );
  await tester.tap(find.byType(EditableText));
  await tester.pump();
}

Botao botaoEnviar(WidgetTester tester) => tester.widget<Botao>(find.widgetWithText(Botao, 'Enviar'));

Color? corDaBorda(WidgetTester tester) {
  final caixa = tester
      .widgetList<DecoratedBox>(find.byType(DecoratedBox))
      .firstWhere((c) => c.decoration is BoxDecoration && (c.decoration as BoxDecoration).color == Cores.base);
  return (caixa.decoration as BoxDecoration).border?.top.color;
}

void main() {
  group('Enter e Shift+Enter', () {
    testWidgets('Enter envia uma vez e não quebra a linha', (tester) async {
      final controle = TextEditingController(text: 'olá');
      var envios = 0;
      await abrir(tester, controle, aoEnviar: () => envios++);

      final tratada = await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(tratada, isTrue);
      expect(envios, 1);
      expect(controle.text, 'olá');
    });

    testWidgets('o Enter do teclado numérico também envia', (tester) async {
      var envios = 0;
      await abrir(tester, TextEditingController(text: 'olá'), aoEnviar: () => envios++);

      await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);

      expect(envios, 1);
    });

    testWidgets('Enter segurado envia só na primeira vez', (tester) async {
      var envios = 0;
      await abrir(tester, TextEditingController(text: 'olá'), aoEnviar: () => envios++);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);

      expect(envios, 1);
    });

    testWidgets('Shift+Enter não envia e deixa a tecla seguir para o campo', (tester) async {
      var envios = 0;
      await abrir(tester, TextEditingController(text: 'olá'), aoEnviar: () => envios++);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      final tratada = await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

      expect(tratada, isFalse);
      expect(envios, 0);
    });

    testWidgets('Enter durante a composição do teclado de entrada confirma a composição e não envia', (tester) async {
      final controle = TextEditingController();
      var envios = 0;
      await abrir(tester, controle, aoEnviar: () => envios++);
      controle.value = const TextEditingValue(
        text: 'にほん',
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 0, end: 3),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(envios, 0);
    });

    testWidgets('outras teclas seguem para o campo', (tester) async {
      var envios = 0;
      await abrir(tester, TextEditingController(text: 'olá'), aoEnviar: () => envios++);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);

      expect(envios, 0);
    });
  });

  group('quando pode enviar', () {
    testWidgets('texto vazio ou só de espaços não envia, nem pelo Enter nem pelo botão', (tester) async {
      final controle = TextEditingController();
      var envios = 0;
      await abrir(tester, controle, aoEnviar: () => envios++);
      expect(botaoEnviar(tester).aoToque, isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      controle.text = '   \n  ';
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(envios, 0);
      expect(botaoEnviar(tester).aoToque, isNull);
    });

    testWidgets('o botão acende quando há texto e envia ao toque', (tester) async {
      final controle = TextEditingController();
      var envios = 0;
      await abrir(tester, controle, aoEnviar: () => envios++);

      controle.text = 'olá';
      await tester.pump();
      expect(botaoEnviar(tester).aoToque, isNotNull);
      await tester.tap(find.text('Enviar'));
      await tester.pump();

      expect(envios, 1);
    });

    testWidgets('depois de enviar pelo botão o foco volta para o campo', (tester) async {
      await abrir(tester, TextEditingController(text: 'olá'));
      await tester.tap(find.text('Enviar'));
      await tester.pump();

      expect(tester.state<EditableTextState>(find.byType(EditableText)).widget.focusNode.hasFocus, isTrue);
    });

    testWidgets('com a caixa desligada o botão apaga, o campo só lê e o Enter não envia', (tester) async {
      var envios = 0;
      await abrir(tester, TextEditingController(text: 'olá'), aoEnviar: () => envios++, desligada: true);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(botaoEnviar(tester).aoToque, isNull);
      expect(tester.widget<EditableText>(find.byType(EditableText)).readOnly, isTrue);
      expect(envios, 0);
    });

    testWidgets('com a caixa ligada o campo aceita escrita', (tester) async {
      await abrir(tester, TextEditingController());

      expect(tester.widget<EditableText>(find.byType(EditableText)).readOnly, isFalse);
    });
  });

  group('limite de 4000 unidades', () {
    testWidgets('abaixo de 3600 não há contador', (tester) async {
      await abrir(tester, TextEditingController(text: 'a' * 3600));

      expect(find.text('400'), findsNothing);
    });

    testWidgets('acima de 3600 o contador mostra quantas faltam', (tester) async {
      await abrir(tester, TextEditingController(text: 'a' * 3601));

      expect(find.text('399'), findsOneWidget);
    });

    testWidgets('no limite exato o contador mostra zero e ainda envia', (tester) async {
      var envios = 0;
      await abrir(tester, TextEditingController(text: 'a' * 4000), aoEnviar: () => envios++);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(find.text('0'), findsOneWidget);
      expect(envios, 1);
    });

    testWidgets('passando do limite o contador fica negativo no vermelho e nada envia', (tester) async {
      var envios = 0;
      await abrir(tester, TextEditingController(text: 'a' * 4001), aoEnviar: () => envios++);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(tester.widget<Text>(find.text('-1')).style?.color, Cores.danger);
      expect(botaoEnviar(tester).aoToque, isNull);
      expect(envios, 0);
    });

    testWidgets('o contador conta unidades UTF-16, como o servidor: um emoji vale duas', (tester) async {
      await abrir(tester, TextEditingController(text: '😀' * 1801));

      expect(find.text('398'), findsOneWidget);
    });

    testWidgets('o leitor de tela lê o contador por extenso, também quando excede', (tester) async {
      final semantica = tester.ensureSemantics();
      final controle = TextEditingController(text: 'a' * 3990);
      await abrir(tester, controle);
      expect(find.bySemanticsLabel('Restam 10 caracteres'), findsOneWidget);

      controle.text = 'a' * 4003;
      await tester.pump();

      expect(find.bySemanticsLabel('Excede o limite em 3 caracteres'), findsOneWidget);
      semantica.dispose();
    });
  });

  group('aparência', () {
    testWidgets('a dica aparece com o campo vazio e some ao escrever', (tester) async {
      final controle = TextEditingController();
      await abrir(tester, controle);
      expect(find.text('Escreva em #geral…'), findsOneWidget);

      controle.text = 'o';
      await tester.pump();

      expect(find.text('Escreva em #geral…'), findsNothing);
    });

    testWidgets('uma dica comprida fica numa linha só e não engorda a caixa', (tester) async {
      await tester.pumpWidget(
        app(
          CaixaDeMensagem(
            dica:
                'Escreva em #um canal com um nome que não cabe em quatrocentos pontos de largura nem em dois mil ${'x' * 200}',
            controle: TextEditingController(),
            aoEnviar: () {},
          ),
        ),
      );

      expect(tester.getSize(find.byType(CaixaDeMensagem)).height, lessThan(50));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a dica é o nome do campo para o leitor de tela e não é lida duas vezes', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester, TextEditingController());

      expect(find.bySemanticsLabel('Escreva em #geral…'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('a borda acende no destaque com o campo em uso', (tester) async {
      await tester.pumpWidget(app(CaixaDeMensagem(dica: 'x', controle: TextEditingController(), aoEnviar: () {})));
      expect(corDaBorda(tester), Cores.borderDim);

      await tester.tap(find.byType(EditableText));
      await tester.pump();

      expect(corDaBorda(tester), Cores.accent);
    });

    testWidgets('a borda volta ao repouso quando o foco sai, mesmo sem o texto mudar', (tester) async {
      final outro = FocusNode();
      addTearDown(outro.dispose);
      final controle = TextEditingController(text: 'olá');
      await tester.pumpWidget(
        app(
          Column(
            children: [
              CaixaDeMensagem(dica: 'x', controle: controle, aoEnviar: () {}),
              Focus(focusNode: outro, child: const SizedBox(height: 10)),
            ],
          ),
        ),
      );
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      expect(corDaBorda(tester), Cores.accent);

      outro.requestFocus();
      await tester.pumpAndSettle();

      expect(corDaBorda(tester), Cores.borderDim);
    });

    testWidgets('o botão fica a 8 dp da caixa e o contador a 8 dp do botão', (tester) async {
      await abrir(tester, TextEditingController(text: 'a' * 3700));

      final campo = tester.getRect(find.byType(EditableText));
      final botao = tester.getRect(find.byType(Botao));
      final contador = tester.getRect(find.text('300'));
      expect(botao.left - (campo.right + Espacos.campoX), Espacos.rodapeDoDialogo);
      expect(botao.top - contador.bottom, Espacos.rodapeDoDialogo);
    });

    testWidgets('o campo cresce até oito linhas e passa a rolar', (tester) async {
      final controle = TextEditingController();
      await abrir(tester, controle);
      final umaLinha = tester.getSize(find.byType(EditableText)).height;

      controle.text = List.filled(8, 'a').join('\n');
      await tester.pump();
      final oitoLinhas = tester.getSize(find.byType(EditableText)).height;
      controle.text = List.filled(20, 'a').join('\n');
      await tester.pump();

      expect(oitoLinhas, closeTo(umaLinha * 8, 0.01));
      expect(tester.getSize(find.byType(EditableText)).height, oitoLinhas);
    });

    testWidgets('o botão fica na base da caixa quando ela cresce', (tester) async {
      final controle = TextEditingController(text: List.filled(5, 'a').join('\n'));
      await abrir(tester, controle);

      final campo = tester.getRect(find.byType(EditableText));
      final botao = tester.getRect(find.byType(Botao));

      expect(botao.bottom, greaterThan(campo.bottom - 1));
      expect(botao.top, greaterThan(campo.top));
    });
  });
}
