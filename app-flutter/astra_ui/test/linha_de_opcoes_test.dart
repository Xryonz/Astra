import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho, {bool semAnimacao = false, double largura = 640}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: semAnimacao),
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: FocusScope(
          autofocus: true,
          child: FocusTraversalGroup(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: largura, child: filho),
            ),
          ),
        ),
      ),
    ),
  ),
);

const opcoes = [
  (valor: 'p', rotulo: 'Pequena'),
  (valor: 'm', rotulo: 'Padrão'),
  (valor: 'g', rotulo: 'Grande'),
  (valor: 'x', rotulo: 'Maior'),
];

Widget linha({required String escolhida, ValueChanged<String>? aoEscolher}) => LinhaDeOpcoes<String>(
  rotulo: 'Tamanho da fonte das mensagens',
  descricao: 'Vale só para as mensagens da conversa',
  opcoes: opcoes,
  escolhida: escolhida,
  aoEscolher: aoEscolher ?? (_) {},
);

Widget viva(List<String> registro, {String inicial = 'm'}) {
  var atual = inicial;
  return StatefulBuilder(
    builder: (context, setState) => linha(
      escolhida: atual,
      aoEscolher: (valor) => setState(() {
        atual = valor;
        registro.add(valor);
      }),
    ),
  );
}

Finder segmento(String rotulo) => find.ancestor(of: find.text(rotulo), matching: find.byType(AnimatedContainer)).first;

Color? corDoSegmento(WidgetTester tester, String rotulo) =>
    switch (tester.widget<AnimatedContainer>(segmento(rotulo)).decoration) {
      BoxDecoration(:final color) => color,
      _ => null,
    };

Color? corPintada(WidgetTester tester, String rotulo) => switch (tester
    .widget<DecoratedBox>(find.descendant(of: segmento(rotulo), matching: find.byType(DecoratedBox)).first)
    .decoration) {
  BoxDecoration(:final color) => color,
  _ => null,
};

Color? corDoTexto(WidgetTester tester, String rotulo) => tester
    .widget<AnimatedDefaultTextStyle>(
      find.ancestor(of: find.text(rotulo), matching: find.byType(AnimatedDefaultTextStyle)).first,
    )
    .style
    .color;

List<Color> coresDosAneis(WidgetTester tester) => [
  for (final caixa in tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)))
    if (caixa.decoration case BoxDecoration(border: Border(top: BorderSide(:final color, width: Medidas.anelDeFoco))))
      color,
];

void telaLarga(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void modoDeDesktop(WidgetTester tester) {
  FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
  addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
}

void main() {
  testWidgets('mostra o rótulo, a descrição e as quatro opções', (tester) async {
    await tester.pumpWidget(app(linha(escolhida: 'm')));

    expect(find.text('Tamanho da fonte das mensagens'), findsOneWidget);
    expect(find.text('Vale só para as mensagens da conversa'), findsOneWidget);
    for (final opcao in opcoes) {
      expect(find.text(opcao.rotulo), findsOneWidget);
    }
  });

  testWidgets('tocar numa opção devolve o valor dela', (tester) async {
    final registro = <String>[];
    await tester.pumpWidget(app(linha(escolhida: 'm', aoEscolher: registro.add)));

    await tester.tap(find.text('Maior'));

    expect(registro, ['x']);
  });

  testWidgets('tocar na opção que já está escolhida não chama de novo', (tester) async {
    final registro = <String>[];
    await tester.pumpWidget(app(linha(escolhida: 'm', aoEscolher: registro.add)));

    await tester.tap(find.text('Padrão'));

    expect(registro, isEmpty);
  });

  testWidgets('a escolha acompanha o que o pai manda', (tester) async {
    await tester.pumpWidget(app(viva([])));
    await tester.tap(find.text('Grande'));
    await tester.pumpAndSettle();

    expect(corDoSegmento(tester, 'Grande'), Cores.accent);
    expect(corDoSegmento(tester, 'Padrão'), Cores.transparente);
  });

  testWidgets('a opção escolhida é destaque com texto invertido; as outras ficam sem fundo em text2', (tester) async {
    await tester.pumpWidget(app(linha(escolhida: 'g')));

    expect(corDoSegmento(tester, 'Grande'), Cores.accent);
    expect(corDoTexto(tester, 'Grande'), Cores.textInv);
    for (final rotulo in ['Pequena', 'Padrão', 'Maior']) {
      expect(corDoSegmento(tester, rotulo), Cores.transparente);
      expect(corDoTexto(tester, rotulo), Cores.text2);
    }
  });

  testWidgets('o cartão das opções é overlay com canto de 11 e encaixe de 3 dp', (tester) async {
    await tester.pumpWidget(app(linha(escolhida: 'm')));

    final cartao = find.ancestor(of: segmento('Padrão'), matching: find.byType(DecoratedBox)).first;
    expect(
      switch (tester.widget<DecoratedBox>(cartao).decoration) {
        BoxDecoration(:final color, :final borderRadius) => (color, borderRadius),
        _ => null,
      },
      (Cores.overlay, Raios.chave),
    );
    expect(tester.getSize(cartao).height, Medidas.alturaDoBotao + 2 * Espacos.encaixeDoSegmento);
    expect(tester.getTopLeft(segmento('Pequena')) - tester.getTopLeft(cartao), const Offset(3, 3));
  });

  testWidgets('cada opção tem 32 dp de altura e 16 dp de cada lado do texto', (tester) async {
    await tester.pumpWidget(app(linha(escolhida: 'm')));

    for (final opcao in opcoes) {
      final tamanho = tester.getSize(segmento(opcao.rotulo));
      expect(tamanho.height, Medidas.alturaDoBotao);
      expect(tamanho.width, tester.getSize(find.text(opcao.rotulo)).width + 32);
    }
  });

  testWidgets('entre uma opção e a seguinte ficam 3 dp', (tester) async {
    await tester.pumpWidget(app(linha(escolhida: 'm')));

    final fim = tester.getTopRight(segmento('Pequena')).dx;
    expect(tester.getTopLeft(segmento('Padrão')).dx - fim, Espacos.encaixeDoSegmento);
  });

  testWidgets('rótulo à esquerda e opções coladas à direita, a 20 dp da borda', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(linha(escolhida: 'm'), largura: 1000));

    expect(tester.getTopLeft(find.text('Tamanho da fonte das mensagens')).dx, Espacos.respiroDoDialogo);
    final cartao = find.ancestor(of: segmento('Maior'), matching: find.byType(DecoratedBox)).first;
    expect(tester.getTopRight(cartao).dx, 1000 - Espacos.respiroDoDialogo);
  });

  testWidgets('a linha tem 58 dp de altura, com o cartão de 38 dp centrado', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(linha(escolhida: 'm'), largura: 1000));

    expect(tester.getSize(find.byType(LinhaDeOpcoes<String>)).height, Medidas.alturaDaLinhaDeConfiguracao);
  });

  testWidgets('em largura estreita as opções descem para baixo do rótulo sem estourar', (tester) async {
    await tester.pumpWidget(app(linha(escolhida: 'm'), largura: 520));

    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(segmento('Pequena')).dy,
      greaterThan(tester.getBottomLeft(find.text('Vale só para as mensagens da conversa')).dy),
    );
  });

  testWidgets('com o mouse em cima a opção ganha hover e perde ao sair; a escolhida não muda', (tester) async {
    modoDeDesktop(tester);
    await tester.pumpWidget(app(linha(escolhida: 'm')));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(700, 500));

    await mouse.moveTo(tester.getCenter(find.text('Grande')));
    await tester.pumpAndSettle();
    expect(corDoSegmento(tester, 'Grande'), Cores.hover);

    await mouse.moveTo(tester.getCenter(find.text('Padrão')));
    await tester.pumpAndSettle();
    expect(corDoSegmento(tester, 'Padrão'), Cores.accent);
    expect(corDoSegmento(tester, 'Grande'), Cores.transparente);
  });

  testWidgets('cada opção pede o cursor de clique', (tester) async {
    await tester.pumpWidget(app(linha(escolhida: 'm')));

    for (final opcao in opcoes) {
      final regioes = tester.widgetList<MouseRegion>(
        find.descendant(
          of: find.ancestor(of: find.text(opcao.rotulo), matching: find.byType(RawRadio<String>)),
          matching: find.byType(MouseRegion),
        ),
      );
      expect(regioes.any((regiao) => regiao.cursor == SystemMouseCursors.click), isTrue, reason: opcao.rotulo);
    }
  });

  testWidgets('Tab entra no grupo pela opção escolhida e mostra o anel nela, invertido', (tester) async {
    modoDeDesktop(tester);
    await tester.pumpWidget(app(linha(escolhida: 'g')));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(coresDosAneis(tester), [Cores.textInv]);
  });

  testWidgets('sem foco não há anel', (tester) async {
    modoDeDesktop(tester);
    await tester.pumpWidget(app(linha(escolhida: 'g')));
    await tester.pump();

    expect(coresDosAneis(tester), isEmpty);
  });

  testWidgets('a seta para a direita escolhe a próxima e a para a esquerda a anterior', (tester) async {
    final registro = <String>[];
    await tester.pumpWidget(app(viva(registro)));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);

    expect(registro, ['g', 'x', 'g']);
  });

  testWidgets('depois da última opção a seta volta para a primeira', (tester) async {
    final registro = <String>[];
    await tester.pumpWidget(app(viva(registro, inicial: 'x')));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);

    expect(registro, ['p']);
  });

  testWidgets('o anel acompanha a escolha pelo teclado', (tester) async {
    modoDeDesktop(tester);
    await tester.pumpWidget(app(viva([])));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();

    final anel = coresDosAneis(tester);
    expect(anel, [Cores.textInv]);
    expect(corDoSegmento(tester, 'Grande'), Cores.accent);
  });

  testWidgets('uma opção focada e não escolhida mostra o anel no destaque', (tester) async {
    modoDeDesktop(tester);
    await tester.pumpWidget(app(linha(escolhida: 'm')));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    final segmentos = tester.widgetList<RawRadio<String>>(find.byType(RawRadio<String>)).toList();
    segmentos[0].focusNode.requestFocus();
    await tester.pump();

    expect(coresDosAneis(tester), [Cores.accent]);
  });

  testWidgets('depois de clicar numa opção as setas continuam dali', (tester) async {
    final registro = <String>[];
    await tester.pumpWidget(app(viva(registro)));

    await tester.tap(find.text('Pequena'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);

    expect(registro, ['p', 'm']);
  });

  testWidgets('a opção escolhida troca de cor em 160 ms', (tester) async {
    await tester.pumpWidget(app(linha(escolhida: 'm')));
    await tester.pumpWidget(app(linha(escolhida: 'g')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(corPintada(tester, 'Grande'), isNot(Cores.accent));
    expect(corPintada(tester, 'Grande'), isNot(Cores.transparente));

    await tester.pump(const Duration(milliseconds: 80));
    expect(corPintada(tester, 'Grande'), Cores.accent);
  });

  testWidgets('sem animações do sistema a troca é imediata', (tester) async {
    await tester.pumpWidget(app(linha(escolhida: 'm'), semAnimacao: true));
    await tester.pumpWidget(app(linha(escolhida: 'g'), semAnimacao: true));
    await tester.pump();

    expect(corPintada(tester, 'Grande'), Cores.accent);
    expect(corPintada(tester, 'Padrão'), Cores.transparente);
  });

  testWidgets('o grupo se anuncia como grupo de rádio com o nome e a descrição da linha', (tester) async {
    final semantica = tester.ensureSemantics();

    await tester.pumpWidget(app(linha(escolhida: 'm')));

    final dados = tester.getSemantics(find.byType(LinhaDeOpcoes<String>)).getSemanticsData();
    expect(dados.label, 'Tamanho da fonte das mensagens');
    expect(dados.hint, 'Vale só para as mensagens da conversa');
    expect(find.byType(RadioGroup<String>), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(RadioGroup<String>)).getSemanticsData().role,
      SemanticsRole.radioGroup,
    );
    semantica.dispose();
  });

  testWidgets('cada opção é um botão de rádio com o nome dela e só a escolhida marcada', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(linha(escolhida: 'g')));

    for (final opcao in opcoes) {
      expect(
        tester.getSemantics(find.byType(RawRadio<String>).at(opcoes.indexOf(opcao))),
        isSemantics(
          label: opcao.rotulo,
          hasCheckedState: true,
          isChecked: opcao.valor == 'g',
          isInMutuallyExclusiveGroup: true,
          isFocusable: true,
          hasTapAction: true,
        ),
      );
    }
    semantica.dispose();
  });

  testWidgets('a ação de toque da semântica escolhe a opção', (tester) async {
    final semantica = tester.ensureSemantics();
    final registro = <String>[];
    await tester.pumpWidget(app(linha(escolhida: 'm', aoEscolher: registro.add)));

    tester.semantics.tap(find.semantics.byLabel('Maior'));

    expect(registro, ['x']);
    semantica.dispose();
  });

  testWidgets('o rótulo e a descrição visíveis não são lidos de novo fora do grupo', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(linha(escolhida: 'm')));

    expect(find.semantics.byLabel('Vale só para as mensagens da conversa'), findsNothing);
    semantica.dispose();
  });

  group('Segmentos', () {
    Widget sozinho(List<String> registro, {String inicial = 'm'}) {
      var atual = inicial;
      return StatefulBuilder(
        builder: (context, setState) => Segmentos<String>(
          opcoes: opcoes,
          escolhida: atual,
          aoEscolher: (valor) => setState(() {
            atual = valor;
            registro.add(valor);
          }),
        ),
      );
    }

    testWidgets('mostra só as opções, sem o rótulo nem a descrição da linha', (tester) async {
      await tester.pumpWidget(app(sozinho([])));

      expect(find.text('Pequena'), findsOneWidget);
      expect(find.text('Maior'), findsOneWidget);
      expect(find.byType(LinhaDeOpcoes<String>), findsNothing);
      expect(find.byType(RadioGroup<String>), findsOneWidget);
    });

    testWidgets('marca a escolhida e passa a marcar a que recebeu o toque', (tester) async {
      final registro = <String>[];
      await tester.pumpWidget(app(sozinho(registro)));
      expect(corDoSegmento(tester, 'Padrão'), Cores.accent);
      expect(corDoSegmento(tester, 'Grande'), Cores.transparente);

      await tester.tap(find.text('Grande'));
      await tester.pumpAndSettle();

      expect(registro, ['g']);
      expect(corDoSegmento(tester, 'Grande'), Cores.accent);
      expect(corDoSegmento(tester, 'Padrão'), Cores.transparente);
    });
  });
}
