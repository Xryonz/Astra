import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const grande = Size(1000, 700);

Widget app({
  int selecionada = 0,
  ValueChanged<int>? aoEscolher,
  VoidCallback? aoFechar,
  bool reduzir = false,
  Size area = grande,
  Widget filho = const Text('conteúdo da aba'),
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(size: area, disableAnimations: reduzir),
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: PainelDeAbas(
          titulo: 'Configurações',
          rotuloDeFechar: 'Fechar configurações',
          abas: const ['Conta', 'Sobre'],
          selecionada: selecionada,
          aoEscolher: aoEscolher ?? (_) {},
          aoFechar: aoFechar ?? () {},
          child: filho,
        ),
      ),
    ),
  ),
);

Future<void> abrir(WidgetTester tester, Widget arvore) async {
  await tester.pumpWidget(arvore);
  await tester.pump(Duracoes.entradaDoDialogo * 2);
}

Finder get painel => find.byType(Cartao).first;

Finder get itensDeAba => find.byType(ItemDeLista);

void main() {
  testWidgets('mostra o título, as duas abas, o título da aba escolhida e o conteúdo', (tester) async {
    await abrir(tester, app());

    expect(find.text('Configurações'), findsOneWidget);
    expect(find.text('Conta'), findsNWidgets(2));
    expect(find.text('Sobre'), findsOneWidget);
    expect(find.text('conteúdo da aba'), findsOneWidget);
  });

  testWidgets('o título da página acompanha a aba escolhida', (tester) async {
    await abrir(tester, app(selecionada: 1));

    expect(find.text('Sobre'), findsNWidgets(2));
    expect(find.text('Conta'), findsOneWidget);
  });

  testWidgets('só a aba escolhida vem marcada como selecionada', (tester) async {
    await abrir(tester, app(selecionada: 1));

    final marcadas = tester.widgetList<ItemDeLista>(itensDeAba).map((item) => item.selecionado).toList();
    expect(marcadas, [false, true]);
  });

  testWidgets('tocar numa aba avisa o índice dela', (tester) async {
    final escolhidas = <int>[];
    await abrir(tester, app(aoEscolher: escolhidas.add));

    await tester.tap(itensDeAba.at(1));

    expect(escolhidas, [1]);
  });

  testWidgets('o foco do teclado começa na aba escolhida e Enter a ativa', (tester) async {
    final escolhidas = <int>[];
    await abrir(tester, app(selecionada: 1, aoEscolher: escolhidas.add));

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);

    expect(escolhidas, [1]);
  });

  testWidgets('Esc fecha só depois da saída, e uma vez', (tester) async {
    var fechou = 0;
    await abrir(tester, app(aoFechar: () => fechou++));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(fechou, 0);
    await tester.pump(Duracoes.saidaDoDialogo * 2);

    expect(fechou, 1);
  });

  testWidgets('com movimento reduzido o Esc fecha na hora', (tester) async {
    var fechou = 0;
    await tester.pumpWidget(app(reduzir: true, aoFechar: () => fechou++));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);

    expect(fechou, 1);
  });

  testWidgets('clicar no véu fecha e clicar dentro do painel não', (tester) async {
    var fechou = 0;
    await abrir(tester, app(aoFechar: () => fechou++));

    await tester.tap(find.text('conteúdo da aba'));
    await tester.pump(Duracoes.saidaDoDialogo * 2);
    expect(fechou, 0);

    await tester.tapAt(const Offset(4, 4));
    await tester.pump();
    await tester.pump(Duracoes.saidaDoDialogo * 2);

    expect(fechou, 1);
  });

  testWidgets('o véu se anuncia ao leitor de tela com o rótulo de fechar', (tester) async {
    final semantica = tester.ensureSemantics();
    await abrir(tester, app());

    expect(find.semantics.byLabel('Fechar configurações'), findsOneWidget);
    semantica.dispose();
  });

  testWidgets('durante a saída o painel some da árvore de semântica', (tester) async {
    final semantica = tester.ensureSemantics();
    await abrir(tester, app());

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    expect(find.semantics.byLabel('Fechar configurações'), findsNothing);
    await tester.pump(Duracoes.saidaDoDialogo * 2);
    semantica.dispose();
  });

  testWidgets('em janela grande é um cartão de 900 por 640, no meio da janela nos dois eixos', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await abrir(tester, app(area: const Size(1600, 900)));

    final retangulo = tester.getRect(painel);

    expect(retangulo.size, const Size(900, 640));
    expect(retangulo.center, const Offset(800, 450));
  });

  testWidgets('numa janela de 1280 por 720 sobram 40 de cima e de baixo e 190 dos lados', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await abrir(tester, app(area: const Size(1280, 720)));

    final retangulo = tester.getRect(painel);

    expect(retangulo, const Rect.fromLTWH(190, 40, 900, 640));
  });

  testWidgets('a largura do cartão é exatamente a das abas mais o conteúdo e o respiro dos dois lados', (tester) async {
    expect(
      Medidas.larguraMaximaDoPainelDeAbas,
      Medidas.larguraDasAbas + 2 * Espacos.respiroDoDialogo + Medidas.larguraDoConteudoDeConfiguracao,
    );
    expect(Medidas.alturaMaximaDoPainelDeAbas, 640);
  });

  testWidgets('conteúdo alto não estica o cartão: ele continua com 640 e rola por dentro', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await abrir(tester, app(area: const Size(1600, 1000), filho: const SizedBox(height: 3000)));

    expect(tester.getRect(painel).height, Medidas.alturaMaximaDoPainelDeAbas);
    expect(tester.takeException(), isNull);
  });

  testWidgets('em janela estreita e baixa o cartão encolhe até a margem dos quatro lados e fica no meio', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await abrir(tester, app(area: const Size(800, 600)));

    final retangulo = tester.getRect(painel);

    expect(retangulo.left, Espacos.margemDaJanela);
    expect(retangulo.right, 800 - Espacos.margemDaJanela);
    expect(retangulo.top, Espacos.margemDaJanela);
    expect(retangulo.bottom, 600 - Espacos.margemDaJanela);
  });

  testWidgets('numa janela mais alta que larga o cartão fica no meio e a altura vence a margem só até 640', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await abrir(tester, app(area: const Size(700, 1000)));

    final retangulo = tester.getRect(painel);

    expect(retangulo.width, 700 - 2 * Espacos.margemDaJanela);
    expect(retangulo.height, Medidas.alturaMaximaDoPainelDeAbas);
    expect(retangulo.center, const Offset(350, 500));
  });

  testWidgets('a coluna de abas tem 220 de largura e o conteúdo fica a 640 no máximo', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await abrir(
      tester,
      app(
        area: const Size(1600, 900),
        filho: const SizedBox(key: Key('largo'), height: 10),
      ),
    );

    expect(tester.getRect(find.byType(SingleChildScrollView).first).width, Medidas.larguraDasAbas);
    expect(tester.getSize(find.byKey(const Key('largo'))).width, Medidas.larguraDoConteudoDeConfiguracao);
  });

  testWidgets('conteúdo mais alto que a janela rola sem estourar', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await abrir(tester, app(area: const Size(800, 600), filho: const SizedBox(height: 3000)));

    final pagina = find.byType(SingleChildScrollView).last;
    await tester.drag(pagina, const Offset(0, -400));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(
      tester.state<ScrollableState>(find.descendant(of: pagina, matching: find.byType(Scrollable))).position.pixels,
      greaterThan(300),
    );
  });
}
