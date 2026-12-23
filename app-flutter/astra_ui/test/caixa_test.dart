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

String contadorDeTeste(int restante) =>
    restante < 0 ? 'Excede o limite em ${-restante} caracteres' : 'Restam $restante caracteres';

CaixaDeMensagem caixaDeMensagem({
  required String dica,
  required TextEditingController controle,
  required VoidCallback? aoEnviar,
  bool autofoco = false,
  VoidCallback? aoCancelar,
  String? rotuloDaFaixa,
  String? rotuloDoBotao,
  Listenable? pedidoDeFoco,
}) => CaixaDeMensagem(
  dica: dica,
  controle: controle,
  aoEnviar: aoEnviar,
  rotuloDoBotao: rotuloDoBotao ?? (aoCancelar == null ? 'Enviar' : 'Salvar'),
  rotuloDaFaixa: rotuloDaFaixa ?? (aoCancelar == null ? null : 'Editando mensagem'),
  rotuloDeCancelar: 'Cancelar',
  rotuloDoContador: contadorDeTeste,
  autofoco: autofoco,
  aoCancelar: aoCancelar,
  pedidoDeFoco: pedidoDeFoco,
);

class Pedidos extends ValueNotifier<int> {
  Pedidos() : super(0);

  bool get ouvido => hasListeners;

  void pedir() => value++;
}

Future<void> abrir(
  WidgetTester tester,
  TextEditingController controle, {
  VoidCallback? aoEnviar,
  bool desligada = false,
}) async {
  await tester.pumpWidget(
    app(
      caixaDeMensagem(dica: 'Escreva em #geral…', controle: controle, aoEnviar: desligada ? null : (aoEnviar ?? () {})),
    ),
  );
  await tester.tap(find.byType(EditableText));
  await tester.pump();
}

Botao botaoEnviar(WidgetTester tester) => tester.widget<Botao>(find.widgetWithText(Botao, 'Enviar'));

DecoratedBox anelDoCampo(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(find.ancestor(of: find.byType(EditableText), matching: find.byType(DecoratedBox)))
    .firstWhere((caixa) => caixa.position == DecorationPosition.foreground);

DecoratedBox fundoDoCampo(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(find.ancestor(of: find.byType(EditableText), matching: find.byType(DecoratedBox)))
    .firstWhere((caixa) => caixa.position == DecorationPosition.background);

Color? corDoAnel(WidgetTester tester) => (anelDoCampo(tester).decoration as BoxDecoration).border?.top.color;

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
          caixaDeMensagem(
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

    testWidgets('o campo é um cartão de 10 dp, sem borda em repouso, com um anel de 2 dp por cima', (tester) async {
      await tester.pumpWidget(app(caixaDeMensagem(dica: 'x', controle: TextEditingController(), aoEnviar: () {})));

      final fundo = fundoDoCampo(tester).decoration as BoxDecoration;
      final anel = anelDoCampo(tester).decoration as BoxDecoration;
      expect(fundo.borderRadius, BorderRadius.circular(10));
      expect(fundo.border, isNull);
      expect(fundo.color, Cores.base);
      expect(anel.borderRadius, BorderRadius.circular(10));
      expect(anel.border!.top.width, 2);
      expect(corDoAnel(tester), Cores.anelApagado);
    });

    testWidgets('o anel acende no destaque em 120 ms, com a curva de saída suave', (tester) async {
      await tester.pumpWidget(app(caixaDeMensagem(dica: 'x', controle: TextEditingController(), aoEnviar: () {})));

      await tester.tap(find.byType(EditableText));
      await tester.pump();
      await tester.pump(Duracoes.resposta ~/ 2);

      expect(corDoAnel(tester)!.a, allOf(greaterThan(0.6), lessThan(1)));
      await tester.pump(Duracoes.resposta * 2);
      expect(corDoAnel(tester), Cores.accent);
    });

    testWidgets('com movimento reduzido o anel muda de uma vez', (tester) async {
      await tester.pumpWidget(
        app(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: caixaDeMensagem(dica: 'x', controle: TextEditingController(), aoEnviar: () {}),
          ),
        ),
      );

      await tester.tap(find.byType(EditableText));
      await tester.pump();

      expect(corDoAnel(tester), Cores.accent);
    });

    testWidgets('o anel volta ao repouso quando o foco sai, mesmo sem o texto mudar', (tester) async {
      final outro = FocusNode();
      addTearDown(outro.dispose);
      final controle = TextEditingController(text: 'olá');
      await tester.pumpWidget(
        app(
          Column(
            children: [
              caixaDeMensagem(dica: 'x', controle: controle, aoEnviar: () {}),
              Focus(focusNode: outro, child: const SizedBox(height: 10)),
            ],
          ),
        ),
      );
      await tester.tap(find.byType(EditableText));
      await tester.pumpAndSettle();
      expect(corDoAnel(tester), Cores.accent);

      outro.requestFocus();
      await tester.pumpAndSettle();

      expect(corDoAnel(tester), Cores.anelApagado);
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

  group('pedido de foco', () {
    late FocusNode outro;

    setUp(() => outro = FocusNode());
    tearDown(() => outro.dispose());

    Widget comOutroFoco(Widget caixa) => app(
      Column(
        children: [
          Focus(focusNode: outro, autofocus: true, child: const SizedBox(height: 10)),
          caixa,
        ],
      ),
    );

    Widget caixaCom(Listenable? pedido) =>
        caixaDeMensagem(dica: 'Escreva…', controle: TextEditingController(), aoEnviar: () {}, pedidoDeFoco: pedido);

    FocusNode foco(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).focusNode;

    testWidgets('quando o pedido avisa, a caixa toma o foco que estava em outro lugar', (tester) async {
      final pedidos = Pedidos();
      addTearDown(pedidos.dispose);
      await tester.pumpWidget(comOutroFoco(caixaCom(pedidos)));
      await tester.pump();
      expect(outro.hasPrimaryFocus, isTrue);

      pedidos.pedir();
      await tester.pump();

      expect(foco(tester).hasPrimaryFocus, isTrue);
      expect(outro.hasPrimaryFocus, isFalse);
    });

    testWidgets('sem aviso a caixa não toma o foco', (tester) async {
      final pedidos = Pedidos();
      addTearDown(pedidos.dispose);
      await tester.pumpWidget(comOutroFoco(caixaCom(pedidos)));
      await tester.pump();

      expect(foco(tester).hasFocus, isFalse);
      expect(outro.hasPrimaryFocus, isTrue);
    });

    testWidgets('sem pedido nenhum a caixa funciona como antes', (tester) async {
      await tester.pumpWidget(comOutroFoco(caixaCom(null)));
      await tester.pump();

      expect(foco(tester).hasFocus, isFalse);
    });

    testWidgets('trocar de pedido passa a ouvir o novo e esquece o antigo', (tester) async {
      final antigo = Pedidos();
      final novo = Pedidos();
      addTearDown(antigo.dispose);
      addTearDown(novo.dispose);
      await tester.pumpWidget(comOutroFoco(caixaCom(antigo)));
      await tester.pump();
      await tester.pumpWidget(comOutroFoco(caixaCom(novo)));
      await tester.pump();
      expect((antigo.ouvido, novo.ouvido), (false, true));

      antigo.pedir();
      await tester.pump();
      expect(foco(tester).hasFocus, isFalse);

      novo.pedir();
      await tester.pump();
      expect(foco(tester).hasPrimaryFocus, isTrue);
    });

    testWidgets('sair da tela faz a caixa parar de ouvir', (tester) async {
      final pedidos = Pedidos();
      addTearDown(pedidos.dispose);
      await tester.pumpWidget(comOutroFoco(caixaCom(pedidos)));
      await tester.pump();
      expect(pedidos.ouvido, isTrue);

      await tester.pumpWidget(app(const SizedBox()));

      expect(pedidos.ouvido, isFalse);
    });
  });

  group('foco automático e modo de edição', () {
    Widget caixa(
      TextEditingController controle, {
      bool autofoco = false,
      VoidCallback? aoCancelar,
      VoidCallback? aoEnviar,
    }) => app(
      caixaDeMensagem(
        dica: 'Escreva em #geral…',
        controle: controle,
        aoEnviar: aoEnviar ?? () {},
        autofoco: autofoco,
        aoCancelar: aoCancelar,
      ),
    );

    FocusNode foco(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).focusNode;

    testWidgets('tocar no respiro do cartão, longe do texto, dá o foco à caixa', (tester) async {
      await tester.pumpWidget(caixa(TextEditingController()));
      expect(foco(tester).hasFocus, isFalse);
      final cartao = tester.getRect(find.byType(CartaoDeCampo));

      await tester.tapAt(Offset(cartao.center.dx, cartao.top + 3));
      await tester.pump();

      expect(foco(tester).hasFocus, isTrue);
    });

    testWidgets('com autofoco a caixa já nasce com o foco, mesmo havendo outro foco na tela', (tester) async {
      final outro = FocusNode();
      addTearDown(outro.dispose);
      await tester.pumpWidget(
        app(
          Column(
            children: [
              Focus(focusNode: outro, autofocus: true, child: const SizedBox(height: 10)),
              caixaDeMensagem(dica: 'Escreva…', controle: TextEditingController(), aoEnviar: () {}, autofoco: true),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(foco(tester).hasPrimaryFocus, isTrue);
      expect(outro.hasPrimaryFocus, isFalse);
    });

    testWidgets('sem autofoco a caixa não toma o foco', (tester) async {
      await tester.pumpWidget(caixa(TextEditingController()));
      await tester.pump();

      expect(foco(tester).hasFocus, isFalse);
    });

    testWidgets('sem aoCancelar não há faixa, o botão é Enviar e Esc passa adiante', (tester) async {
      var escVistoPorFora = 0;
      await tester.pumpWidget(
        app(
          Focus(
            onKeyEvent: (no, evento) {
              if (evento is KeyDownEvent && evento.logicalKey == LogicalKeyboardKey.escape) escVistoPorFora++;
              return KeyEventResult.handled;
            },
            child: caixaDeMensagem(
              dica: 'Escreva…',
              controle: TextEditingController(text: 'olá'),
              aoEnviar: () {},
              autofoco: true,
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);

      expect(find.text('Editando mensagem'), findsNothing);
      expect(find.widgetWithText(Botao, 'Enviar'), findsOneWidget);
      expect(find.widgetWithText(Botao, 'Cancelar'), findsNothing);
      expect(escVistoPorFora, 1);
    });

    testWidgets('com aoCancelar aparece a faixa Editando mensagem, o botão vira Salvar e há Cancelar', (tester) async {
      await tester.pumpWidget(caixa(TextEditingController(text: 'olá'), aoCancelar: () {}));

      expect(find.text('Editando mensagem'), findsOneWidget);
      expect(find.widgetWithText(Botao, 'Salvar'), findsOneWidget);
      expect(find.widgetWithText(Botao, 'Enviar'), findsNothing);
      expect(find.widgetWithText(Botao, 'Cancelar'), findsOneWidget);
    });

    testWidgets('a faixa fica 8 dp acima da caixa, em rótulo, e Cancelar fica à direita dela', (tester) async {
      await tester.pumpWidget(caixa(TextEditingController(text: 'olá'), aoCancelar: () {}));

      final faixa = tester.getRect(find.text('Editando mensagem'));
      final cancelar = tester.getRect(find.widgetWithText(Botao, 'Cancelar'));
      final campo = tester.getRect(find.byType(EditableText));
      expect(tester.widget<Text>(find.text('Editando mensagem')).style, Tipos.rotulo);
      expect(cancelar.left, greaterThanOrEqualTo(faixa.right));
      expect(cancelar.right, 396);
      expect(campo.top - cancelar.bottom, greaterThanOrEqualTo(Espacos.rodapeDoDialogo));
    });

    testWidgets('o leitor de tela anuncia a faixa como região viva', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(caixa(TextEditingController(text: 'olá'), aoCancelar: () {}));

      expect(
        tester.getSemantics(find.text('Editando mensagem')),
        matchesSemantics(label: 'Editando mensagem', isLiveRegion: true),
      );
      semantica.dispose();
    });

    testWidgets('Esc cancela uma vez só e a tecla é consumida', (tester) async {
      var cancelamentos = 0;
      await tester.pumpWidget(
        caixa(TextEditingController(text: 'olá'), autofoco: true, aoCancelar: () => cancelamentos++),
      );
      await tester.pump();

      final tratada = await tester.sendKeyEvent(LogicalKeyboardKey.escape);

      expect(tratada, isTrue);
      expect(cancelamentos, 1);
    });

    testWidgets('tocar em Cancelar chama aoCancelar', (tester) async {
      var cancelamentos = 0;
      await tester.pumpWidget(caixa(TextEditingController(text: 'olá'), aoCancelar: () => cancelamentos++));

      await tester.tap(find.widgetWithText(Botao, 'Cancelar'));

      expect(cancelamentos, 1);
    });

    testWidgets('Enter e o botão Salvar chamam aoEnviar durante a edição', (tester) async {
      var envios = 0;
      await tester.pumpWidget(
        caixa(
          TextEditingController(text: 'olá'),
          autofoco: true,
          aoCancelar: () {},
          aoEnviar: () => envios++,
        ),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.tap(find.widgetWithText(Botao, 'Salvar'));

      expect(envios, 2);
    });

    testWidgets('ao entrar no modo de edição o foco vai para a caixa, e ao sair também', (tester) async {
      final controle = TextEditingController(text: 'olá');
      final outro = FocusNode();
      addTearDown(outro.dispose);
      Widget cena({VoidCallback? aoCancelar}) => app(
        Column(
          children: [
            Focus(focusNode: outro, child: const SizedBox(height: 10)),
            caixaDeMensagem(dica: 'Escreva…', controle: controle, aoEnviar: () {}, aoCancelar: aoCancelar),
          ],
        ),
      );
      await tester.pumpWidget(cena());
      outro.requestFocus();
      await tester.pump();
      expect(outro.hasPrimaryFocus, isTrue);

      await tester.pumpWidget(cena(aoCancelar: () {}));
      await tester.pump();
      expect(foco(tester).hasPrimaryFocus, isTrue);

      outro.requestFocus();
      await tester.pump();
      await tester.pumpWidget(cena());
      await tester.pump();
      expect(foco(tester).hasPrimaryFocus, isTrue);
    });

    testWidgets('re-renderizar sem mudar o modo não rouba o foco de quem o tem', (tester) async {
      final controle = TextEditingController(text: 'olá');
      final outro = FocusNode();
      addTearDown(outro.dispose);
      Widget cena() => app(
        Column(
          children: [
            Focus(focusNode: outro, child: const SizedBox(height: 10)),
            caixaDeMensagem(dica: 'Escreva…', controle: controle, aoEnviar: () {}, aoCancelar: () {}),
          ],
        ),
      );
      await tester.pumpWidget(cena());
      outro.requestFocus();
      await tester.pump();

      await tester.pumpWidget(cena());
      await tester.pump();

      expect(outro.hasPrimaryFocus, isTrue);
    });
  });

  group('faixa de edição, forma e movimento', () {
    Widget cena(TextEditingController controle, {VoidCallback? aoCancelar, bool reduzir = false}) {
      final caixa = caixaDeMensagem(dica: 'Escreva…', controle: controle, aoEnviar: () {}, aoCancelar: aoCancelar);
      return app(reduzir ? MediaQuery(data: const MediaQueryData(disableAnimations: true), child: caixa) : caixa);
    }

    double topoDaCaixa(WidgetTester tester) => tester.getTopLeft(find.byType(EditableText)).dy;

    Finder cartaoDaFaixa() => find.ancestor(of: find.text('Editando mensagem'), matching: find.byType(Cartao));

    Finder opacidadeDaFaixa() => find.ancestor(of: find.text('Editando mensagem'), matching: find.byType(Opacity));

    testWidgets('a faixa é um cartão de 10 dp, sem borda, um degrau acima do fundo', (tester) async {
      await tester.pumpWidget(cena(TextEditingController(text: 'olá'), aoCancelar: () {}));

      final cartao = tester.widget<DecoratedBox>(
        find.ancestor(of: find.text('Editando mensagem'), matching: find.byType(DecoratedBox)).first,
      );
      final decoracao = cartao.decoration as BoxDecoration;
      expect(decoracao.borderRadius, BorderRadius.circular(10));
      expect(decoracao.border, isNull);
      expect(decoracao.color, Cores.base);
    });

    testWidgets('a faixa tem 40 dp de altura, com Cancelar a 4 dp da borda, e fica 8 dp acima da caixa', (
      tester,
    ) async {
      await tester.pumpWidget(cena(TextEditingController(text: 'olá'), aoCancelar: () {}));

      final faixa = tester.getRect(cartaoDaFaixa());
      final cancelar = tester.getRect(find.widgetWithText(Botao, 'Cancelar'));
      final texto = tester.getRect(find.text('Editando mensagem'));
      expect(faixa.height, 40);
      expect(faixa.right - cancelar.right, 4);
      expect(faixa.bottom - cancelar.bottom, 4);
      expect(texto.left - faixa.left, 12);
      expect(topoDaCaixa(tester), 58);
    });

    testWidgets('na entrada a faixa cresce em altura e opacidade em 160 ms, sem pular a lista de uma vez', (
      tester,
    ) async {
      final controle = TextEditingController(text: 'olá');
      await tester.pumpWidget(cena(controle));
      final semFaixa = topoDaCaixa(tester);
      expect(find.text('Editando mensagem'), findsNothing);

      await tester.pumpWidget(cena(controle, aoCancelar: () {}));
      expect(topoDaCaixa(tester), semFaixa);
      await tester.pump(Duracoes.entradaDaFaixa ~/ 2);

      final metade = topoDaCaixa(tester);
      expect(metade, greaterThan(semFaixa + 24));
      expect(metade, lessThan(semFaixa + 48));
      expect(tester.widget<Opacity>(opacidadeDaFaixa()).opacity, allOf(greaterThan(0), lessThan(1)));
      expect(
        find.ancestor(of: find.text('Editando mensagem'), matching: find.byType(ClipRect)),
        findsOneWidget,
      );
      expect(metade - tester.getRect(cartaoDaFaixa()).bottom, 18);
      await tester.pump(Duracoes.entradaDaFaixa ~/ 4);
      expect(topoDaCaixa(tester), lessThan(semFaixa + 48));
      await tester.pump(Duracoes.entradaDaFaixa * 2);
      expect(topoDaCaixa(tester), semFaixa + 48);
      expect(tester.widget<Opacity>(opacidadeDaFaixa()).opacity, 1);
    });

    testWidgets('na saída a faixa some em 90 ms e Cancelar já não responde enquanto ela sai', (tester) async {
      var cancelamentos = 0;
      final controle = TextEditingController(text: 'olá');
      await tester.pumpWidget(cena(controle, aoCancelar: () => cancelamentos++));
      await tester.pumpWidget(cena(controle));
      await tester.pump(Duracoes.saidaDaFaixa ~/ 2);

      expect(find.text('Editando mensagem'), findsOneWidget);
      await tester.tap(find.widgetWithText(Botao, 'Cancelar'), warnIfMissed: false);
      expect(cancelamentos, 0);
      await tester.pump(Duracoes.saidaDaFaixa * 2);
      expect(find.text('Editando mensagem'), findsNothing);
      expect(topoDaCaixa(tester), 10);
    });

    testWidgets('a saída termina logo depois de 90 ms, mais rápida que a entrada', (tester) async {
      final controle = TextEditingController(text: 'olá');
      await tester.pumpWidget(cena(controle, aoCancelar: () {}));
      await tester.pumpWidget(cena(controle));
      await tester.pump(const Duration(milliseconds: 91));

      expect(find.text('Editando mensagem'), findsNothing);
    });

    testWidgets('terminar a edição no meio da entrada parte da altura em que a faixa estava', (tester) async {
      final controle = TextEditingController(text: 'olá');
      await tester.pumpWidget(cena(controle));
      await tester.pumpWidget(cena(controle, aoCancelar: () {}));
      await tester.pump(Duracoes.entradaDaFaixa ~/ 2);
      final noMeio = topoDaCaixa(tester);

      await tester.pumpWidget(cena(controle));

      expect(topoDaCaixa(tester), noMeio);
    });

    testWidgets('o leitor de tela deixa de ver a faixa assim que a edição termina', (tester) async {
      final semantica = tester.ensureSemantics();
      final controle = TextEditingController(text: 'olá');
      await tester.pumpWidget(cena(controle, aoCancelar: () {}));
      expect(find.semantics.byLabel('Editando mensagem'), findsOneWidget);

      await tester.pumpWidget(cena(controle));

      expect(find.text('Editando mensagem'), findsOneWidget);
      expect(find.semantics.byLabel('Editando mensagem'), findsNothing);
      semantica.dispose();
    });

    testWidgets('com movimento reduzido a faixa aparece inteira e some na hora', (tester) async {
      final controle = TextEditingController(text: 'olá');
      await tester.pumpWidget(cena(controle, reduzir: true));
      await tester.pumpWidget(cena(controle, aoCancelar: () {}, reduzir: true));

      expect(find.text('Editando mensagem'), findsOneWidget);
      expect(topoDaCaixa(tester), 58);

      await tester.pumpWidget(cena(controle, reduzir: true));

      expect(find.text('Editando mensagem'), findsNothing);
      expect(topoDaCaixa(tester), 10);
    });
  });

  group('faixa com o rótulo recebido', () {
    Widget cena(
      TextEditingController controle, {
      String? rotuloDaFaixa,
      String rotuloDoBotao = 'Enviar',
      VoidCallback? aoCancelar,
    }) => app(
      caixaDeMensagem(
        dica: 'Escreva…',
        controle: controle,
        aoEnviar: () {},
        aoCancelar: aoCancelar,
        rotuloDaFaixa: rotuloDaFaixa,
        rotuloDoBotao: rotuloDoBotao,
      ),
    );

    testWidgets('mostra o rótulo recebido e o botão segue o rótulo do botão, sem depender de aoCancelar', (
      tester,
    ) async {
      await tester.pumpWidget(
        cena(
          TextEditingController(text: 'olá'),
          rotuloDaFaixa: 'Respondendo a Ana',
          aoCancelar: () {},
        ),
      );

      expect(find.text('Respondendo a Ana'), findsOneWidget);
      expect(find.text('Editando mensagem'), findsNothing);
      expect(find.widgetWithText(Botao, 'Enviar'), findsOneWidget);
      expect(find.widgetWithText(Botao, 'Salvar'), findsNothing);
    });

    testWidgets('sem rótulo não há faixa, mesmo com aoCancelar', (tester) async {
      await tester.pumpWidget(
        app(
          CaixaDeMensagem(
            dica: 'Escreva…',
            controle: TextEditingController(text: 'olá'),
            aoEnviar: () {},
            rotuloDoBotao: 'Enviar',
            rotuloDeCancelar: 'Cancelar',
            rotuloDoContador: contadorDeTeste,
            aoCancelar: () {},
          ),
        ),
      );

      expect(find.widgetWithText(Botao, 'Cancelar'), findsNothing);
    });

    testWidgets('na saída a faixa guarda o rótulo que mostrava, sem trocar por outro', (tester) async {
      final controle = TextEditingController(text: 'olá');
      await tester.pumpWidget(cena(controle, rotuloDaFaixa: 'Respondendo a Ana', aoCancelar: () {}));
      await tester.pumpWidget(cena(controle));
      await tester.pump(Duracoes.saidaDaFaixa ~/ 2);

      expect(find.text('Respondendo a Ana'), findsOneWidget);
      await tester.pump(Duracoes.saidaDaFaixa * 2);
      expect(find.text('Respondendo a Ana'), findsNothing);
    });

    testWidgets('trocar o rótulo com a faixa aberta troca o texto sem fechar a faixa', (tester) async {
      final controle = TextEditingController(text: 'olá');
      await tester.pumpWidget(cena(controle, rotuloDaFaixa: 'Respondendo a Ana', aoCancelar: () {}));
      await tester.pumpWidget(cena(controle, rotuloDaFaixa: 'Editando mensagem', aoCancelar: () {}));
      await tester.pump(Duracoes.entradaDaFaixa * 2);

      expect(find.text('Editando mensagem'), findsOneWidget);
      expect(find.text('Respondendo a Ana'), findsNothing);
    });

    testWidgets('rótulo comprido fica numa linha só e a faixa mantém os 40 dp', (tester) async {
      await tester.pumpWidget(
        cena(
          TextEditingController(text: 'olá'),
          rotuloDaFaixa: 'Respondendo a ${'Fulano de Tal ' * 12}',
          aoCancelar: () {},
        ),
      );
      await tester.pump(Duracoes.entradaDaFaixa * 2);

      final faixa = find.ancestor(of: find.byType(Botao).first, matching: find.byType(Cartao)).first;
      expect(tester.getRect(faixa).height, 40);
    });
  });
}
