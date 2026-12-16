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

  testWidgets('ocupa a janela menos a margem, centrado e com no máximo 1180 de largura', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await abrir(tester, app(area: const Size(1600, 900)));

    final retangulo = tester.getRect(painel);

    expect(retangulo.width, Medidas.larguraMaximaDoPainelDeAbas);
    expect(retangulo.center.dx, 800);
    expect(retangulo.top, Espacos.margemDaJanela);
    expect(retangulo.bottom, 900 - Espacos.margemDaJanela);
  });

  testWidgets('em janela estreita o painel respeita a margem dos dois lados', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await abrir(tester, app(area: const Size(800, 600)));

    final retangulo = tester.getRect(painel);

    expect(retangulo.left, Espacos.margemDaJanela);
    expect(retangulo.right, 800 - Espacos.margemDaJanela);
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
