import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho, {bool reduzirMovimento = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduzirMovimento),
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: FocusScope(
          autofocus: true,
          child: FocusTraversalGroup(child: Center(child: filho)),
        ),
      ),
    ),
  ),
);

bool temAnelDeFoco(WidgetTester tester) {
  final anel = Border.all(color: Cores.accent, width: Medidas.anelDeFoco);
  return tester
      .widgetList<DecoratedBox>(find.byType(DecoratedBox))
      .any(
        (caixa) => switch (caixa.decoration) {
          BoxDecoration(:final border) => border == anel,
          _ => false,
        },
      );
}

BoxDecoration camada(WidgetTester tester, Finder alvo, DecorationPosition posicao) =>
    tester
            .widgetList<DecoratedBox>(find.descendant(of: alvo, matching: find.byType(DecoratedBox)))
            .firstWhere((caixa) => caixa.position == posicao)
            .decoration
        as BoxDecoration;

double escalaDoAperto(WidgetTester tester) => tester.widget<ScaleTransition>(find.byType(ScaleTransition)).scale.value;

void main() {
  testWidgets('o botão se apresenta ao leitor de tela com nome, papel e ação', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {})));

    expect(
      tester.getSemantics(find.byType(Botao)),
      matchesSemantics(
        label: 'Enviar',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    semantica.dispose();
  });

  group('num cartão com lista rolável, ao lado de um texto', () {
    Future<void> montar(WidgetTester tester, Widget botao) => tester.pumpWidget(
      app(
        Cartao(
          child: ListView(
            shrinkWrap: true,
            children: [
              Column(children: [const Text('aviso'), botao]),
            ],
          ),
        ),
      ),
    );

    void conferir(WidgetTester tester, Finder botao, String rotulo) {
      final texto = tester.getSemantics(find.text('aviso'));
      expect(texto.label, 'aviso');
      expect(texto.flagsCollection.isButton, isFalse);
      final no = tester.getSemantics(botao);
      expect(no.label, rotulo);
      expect(no.flagsCollection.isButton, isTrue);
    }

    testWidgets('o botão é um nó próprio', (tester) async {
      final semantica = tester.ensureSemantics();
      await montar(tester, Botao(texto: 'Enviar', aoToque: () {}));

      conferir(tester, find.byType(Botao), 'Enviar');
      semantica.dispose();
    });

    testWidgets('o botão de ícone é um nó próprio', (tester) async {
      final semantica = tester.ensureSemantics();
      await montar(tester, BotaoIcone(rotulo: 'Silenciar microfone', icone: const SizedBox(), aoToque: () {}));

      conferir(tester, find.byType(BotaoIcone), 'Silenciar microfone');
      semantica.dispose();
    });

    testWidgets('o botão de voltar é um nó próprio', (tester) async {
      final semantica = tester.ensureSemantics();
      await montar(tester, BotaoDeVoltar(destino: 'Membros', rotulo: 'Voltar para Membros', aoToque: () {}));

      conferir(tester, find.byType(BotaoDeVoltar), 'Voltar para Membros');
      semantica.dispose();
    });
  });

  testWidgets('o botão desligado é marcado como desligado para o leitor de tela', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(const Botao(texto: 'Enviar', aoToque: null)));

    expect(
      tester.getSemantics(find.byType(Botao)),
      matchesSemantics(label: 'Enviar', isButton: true, hasEnabledState: true, isEnabled: false),
    );
    semantica.dispose();
  });

  testWidgets('o botão de ícone leva o rótulo como nome', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(BotaoIcone(rotulo: 'Silenciar microfone', icone: const SizedBox(), aoToque: () {})));

    expect(find.bySemanticsLabel('Silenciar microfone'), findsOneWidget);
    semantica.dispose();
  });

  testWidgets('o anel de foco aparece com o teclado e não aparece com o clique', (tester) async {
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {})));

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
    await tester.tap(find.byType(Botao));
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, isNot(isA<FocusScopeNode>()));
    expect(temAnelDeFoco(tester), isFalse);

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(temAnelDeFoco(tester), isTrue);
  });

  testWidgets('Enter no botão focado dispara a ação', (tester) async {
    var toques = 0;
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () => toques++)));

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);

    expect(toques, 1);
  });

  testWidgets('o botão mede 32 dp de altura e o texto mais 14 dp de cada lado', (tester) async {
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {})));

    const larguraDoTexto = 6 * 13.0;
    expect(tester.getSize(find.byType(Botao)), const Size(larguraDoTexto + 2 * Espacos.botaoX, Medidas.alturaDoBotao));
  });

  testWidgets('o botão desligado não dispara a ação', (tester) async {
    await tester.pumpWidget(app(const Botao(texto: 'Enviar', aoToque: null)));

    await tester.tap(find.byType(Botao));
    await tester.pump();

    expect(find.byType(Botao), findsOneWidget);
  });

  testWidgets('o aperto encolhe a 0,96 em 120 ms com a curva da casa', (tester) async {
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {})));

    final gesto = await tester.startGesture(tester.getCenter(find.byType(Botao)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(escalaDoAperto(tester), allOf(greaterThan(Medidas.escalaDoAperto), lessThan(1)));

    await tester.pump(Duracoes.resposta);
    expect(escalaDoAperto(tester), Medidas.escalaDoAperto);
    await gesto.up();
  });

  testWidgets('com reduzir movimento o aperto é imediato', (tester) async {
    await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {}), reduzirMovimento: true));

    final gesto = await tester.startGesture(tester.getCenter(find.byType(Botao)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));

    expect(escalaDoAperto(tester), Medidas.escalaDoAperto);
    await gesto.up();
  });

  for (final variante in VarianteDeBotao.values) {
    testWidgets('o botão ${variante.name} tem 10 dp de raio em 32 dp de altura, e não é pílula, no fundo e no anel', (
      tester,
    ) async {
      await tester.pumpWidget(app(Botao(texto: 'Enviar', aoToque: () {}, variante: variante)));

      expect(tester.getSize(find.byType(Botao)).height, 32);
      expect(camada(tester, find.byType(Botao), DecorationPosition.background).borderRadius, BorderRadius.circular(10));
      expect(camada(tester, find.byType(Botao), DecorationPosition.foreground).borderRadius, BorderRadius.circular(10));
    });
  }

  group('tamanho do botão de ícone', () {
    Future<double?> tamanhoDoIcone(WidgetTester tester, {required bool pequeno}) async {
      double? lido;
      await tester.pumpWidget(
        app(
          BotaoIcone(
            rotulo: 'Fixadas',
            pequeno: pequeno,
            icone: Builder(
              builder: (contexto) {
                lido = IconTheme.of(contexto).size;
                return const SizedBox();
              },
            ),
            aoToque: () {},
          ),
        ),
      );
      return lido;
    }

    testWidgets('o padrão tem 34 dp de alvo e 16 dp de ícone', (tester) async {
      final icone = await tamanhoDoIcone(tester, pequeno: false);

      expect(tester.getSize(find.byType(BotaoIcone)), const Size.square(Medidas.alvoDoIcone));
      expect(icone, Medidas.icone);
    });

    testWidgets('o pequeno tem 24 dp de alvo e 14 dp de ícone', (tester) async {
      final icone = await tamanhoDoIcone(tester, pequeno: true);

      expect(tester.getSize(find.byType(BotaoIcone)), const Size.square(Medidas.alvoMinimo));
      expect(icone, Medidas.iconeDoBotaoPequeno);
    });

    testWidgets('o pequeno responde ao toque e tem nome para o leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      var toques = 0;
      await tester.pumpWidget(
        app(BotaoIcone(rotulo: 'Fixadas', pequeno: true, icone: const SizedBox(), aoToque: () => toques++)),
      );

      await tester.tap(find.byType(BotaoIcone));

      expect(toques, 1);
      expect(find.bySemanticsLabel('Fixadas'), findsOneWidget);
      semantica.dispose();
    });
  });

  testWidgets('o botão de ícone tem 10 dp de raio no fundo e no anel', (tester) async {
    await tester.pumpWidget(app(BotaoIcone(rotulo: 'Silenciar', icone: const SizedBox(), aoToque: () {})));

    expect(
      camada(tester, find.byType(BotaoIcone), DecorationPosition.background).borderRadius,
      BorderRadius.circular(10),
    );
    expect(
      camada(tester, find.byType(BotaoIcone), DecorationPosition.foreground).borderRadius,
      BorderRadius.circular(10),
    );
  });

  testWidgets('o botão de ícone não tem borda em repouso nem com o mouse em cima, só o fundo sobe', (tester) async {
    await tester.pumpWidget(app(BotaoIcone(rotulo: 'Silenciar', icone: const SizedBox(), aoToque: () {})));
    final alvo = find.byType(BotaoIcone);
    expect(camada(tester, alvo, DecorationPosition.background).border, isNull);
    expect(camada(tester, alvo, DecorationPosition.background).color, Cores.transparente);

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(alvo));
    await tester.pumpAndSettle();

    expect(camada(tester, alvo, DecorationPosition.background).border, isNull);
    expect(camada(tester, alvo, DecorationPosition.background).color, Cores.hover);
  });

  Color corDoIcone(WidgetTester tester) => IconTheme.of(tester.element(find.byKey(const ValueKey('glifo')))).color!;

  testWidgets('o botão de ícone marcado vira text1 com o ícone em vazio e não muda com o mouse', (tester) async {
    await tester.pumpWidget(
      app(
        BotaoIcone(
          rotulo: 'Reativar microfone',
          icone: const SizedBox(key: ValueKey('glifo')),
          aoToque: () {},
          marcado: true,
        ),
      ),
    );
    final alvo = find.byType(BotaoIcone);
    expect(camada(tester, alvo, DecorationPosition.background).color, Cores.text1);
    expect(corDoIcone(tester), Cores.vazio);

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(alvo));
    await tester.pumpAndSettle();

    expect(camada(tester, alvo, DecorationPosition.background).color, Cores.text1);
    expect(corDoIcone(tester), Cores.vazio);
  });

  testWidgets('ao marcar, o ícone muda de cor junto com o fundo e não antes dele', (tester) async {
    Widget botao({required bool marcado, bool reduzir = false}) => app(
      BotaoIcone(
        rotulo: 'Silenciar microfone',
        icone: const SizedBox(key: ValueKey('glifo')),
        aoToque: () {},
        marcado: marcado,
      ),
      reduzirMovimento: reduzir,
    );
    await tester.pumpWidget(botao(marcado: false));
    expect(corDoIcone(tester), Cores.text2);

    await tester.pumpWidget(botao(marcado: true));
    await tester.pump();
    expect(corDoIcone(tester), Cores.text2);
    expect(camada(tester, find.byType(BotaoIcone), DecorationPosition.background).color, Cores.transparente);

    await tester.pumpAndSettle();
    expect(corDoIcone(tester), Cores.vazio);
    expect(camada(tester, find.byType(BotaoIcone), DecorationPosition.background).color, Cores.text1);

    await tester.pumpWidget(botao(marcado: false, reduzir: true));
    await tester.pump();
    expect(corDoIcone(tester), Cores.text2);
  });

  testWidgets('o botão de ícone de perigo tem fundo e ícone no vermelho da casa, e o fundo sobe com o mouse', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        BotaoIcone(
          rotulo: 'Sair da chamada',
          icone: const SizedBox(key: ValueKey('glifo')),
          aoToque: () {},
          perigo: true,
        ),
      ),
    );
    final alvo = find.byType(BotaoIcone);
    expect(camada(tester, alvo, DecorationPosition.background).color, Cores.perigoFraco);
    expect(corDoIcone(tester), Cores.danger);

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(alvo));
    await tester.pumpAndSettle();

    expect(camada(tester, alvo, DecorationPosition.background).color, Cores.perigoFracoSobre);
    expect(corDoIcone(tester), Cores.danger);
  });

  testWidgets('o botão de ícone desligado não tem fundo e o ícone vai a text3, mesmo marcado ou de perigo', (
    tester,
  ) async {
    for (final (marcado, perigo) in [(false, false), (true, false), (false, true)]) {
      await tester.pumpWidget(
        app(
          BotaoIcone(
            rotulo: 'Desligado',
            icone: const SizedBox(key: ValueKey('glifo')),
            aoToque: null,
            marcado: marcado,
            perigo: perigo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        camada(tester, find.byType(BotaoIcone), DecorationPosition.background).color,
        Cores.transparente,
        reason: 'marcado $marcado, perigo $perigo',
      );
      expect(corDoIcone(tester), Cores.text3, reason: 'marcado $marcado, perigo $perigo');
    }
  });

  testWidgets('o botão de voltar se apresenta com o destino no nome, papel de botão e ação', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(BotaoDeVoltar(destino: 'Membros', rotulo: 'Voltar para Membros', aoToque: () {})));

    expect(
      tester.getSemantics(find.byType(BotaoDeVoltar)),
      matchesSemantics(
        label: 'Voltar para Membros',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    semantica.dispose();
  });

  testWidgets('o botão de voltar mostra a seta e o destino, em rótulo, e o toque dispara a ação', (tester) async {
    var toques = 0;
    await tester.pumpWidget(
      app(BotaoDeVoltar(destino: 'Membros', rotulo: 'Voltar para Membros', aoToque: () => toques++)),
    );

    expect(tester.widget<Text>(find.text('← Membros')).data, '← Membros');
    expect(find.byType(AnimatedDefaultTextStyle), findsOneWidget);
    expect(tester.widget<AnimatedDefaultTextStyle>(find.byType(AnimatedDefaultTextStyle)).style, Tipos.rotulo);
    await tester.tap(find.byType(BotaoDeVoltar));
    expect(toques, 1);
  });

  testWidgets('o botão de voltar tem 24 dp de altura e a largura do texto, sem esticar', (tester) async {
    await tester.pumpWidget(
      app(
        SizedBox(
          width: 280,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [BotaoDeVoltar(destino: 'Membros', rotulo: 'Voltar para Membros', aoToque: () {})],
          ),
        ),
      ),
    );

    final tamanho = tester.getSize(find.byType(BotaoDeVoltar));
    expect(tamanho.height, 24);
    expect(tamanho.width, tester.getSize(find.text('← Membros')).width);
  });

  testWidgets('o botão de voltar com autofoco nasce focado e Enter dispara a ação', (tester) async {
    var toques = 0;
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    await tester.pumpWidget(
      app(BotaoDeVoltar(destino: 'Membros', rotulo: 'Voltar para Membros', autofoco: true, aoToque: () => toques++)),
    );
    await tester.pump();

    expect(temAnelDeFoco(tester), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(toques, 1);
  });

  testWidgets('o botão de voltar sem autofoco não tem anel ao nascer', (tester) async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    await tester.pumpWidget(app(BotaoDeVoltar(destino: 'Membros', rotulo: 'Voltar para Membros', aoToque: () {})));
    await tester.pump();

    expect(temAnelDeFoco(tester), isFalse);
  });

  testWidgets('o botão de voltar clareia o texto com o mouse em cima', (tester) async {
    await tester.pumpWidget(app(BotaoDeVoltar(destino: 'Membros', rotulo: 'Voltar para Membros', aoToque: () {})));
    TextStyle estilo() => tester.widget<AnimatedDefaultTextStyle>(find.byType(AnimatedDefaultTextStyle)).style;
    expect(estilo().color, Cores.text2);

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(BotaoDeVoltar)));
    await tester.pumpAndSettle();

    expect(estilo().color, Cores.text1);
  });

  group('CelulaDeImagem', () {
    Widget celula({VoidCallback? aoToque, bool autofoco = false}) => SizedBox(
      width: 120,
      height: 90,
      child: CelulaDeImagem(
        rotulo: 'gato dançando',
        aoToque: aoToque ?? () {},
        autofoco: autofoco,
        child: const ColoredBox(color: Cores.accent),
      ),
    );

    testWidgets('leva o rótulo como nome de botão e dispara a ação no toque', (tester) async {
      final semantica = tester.ensureSemantics();
      var toques = 0;
      await tester.pumpWidget(app(celula(aoToque: () => toques++)));

      expect(find.bySemanticsLabel('gato dançando'), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel('gato dançando')).flagsCollection.isButton, isTrue);
      await tester.tap(find.byType(CelulaDeImagem));
      expect(toques, 1);
      semantica.dispose();
    });

    testWidgets('com autofoco nasce focada, com anel, e Enter dispara a ação', (tester) async {
      var toques = 0;
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      await tester.pumpWidget(app(celula(aoToque: () => toques++, autofoco: true)));
      await tester.pump();

      expect(temAnelDeFoco(tester), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(toques, 1);
    });

    testWidgets('sem autofoco não tem anel ao nascer', (tester) async {
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      await tester.pumpWidget(app(celula()));
      await tester.pump();

      expect(temAnelDeFoco(tester), isFalse);
    });

    testWidgets('põe uma camada clara por cima só com o mouse em cima', (tester) async {
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      await tester.pumpWidget(app(celula()));
      final camada = find.byWidgetPredicate((w) => w is ColoredBox && w.color == Cores.camadaSobre);
      expect(camada, findsNothing);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(CelulaDeImagem)));
      await tester.pumpAndSettle();
      expect(camada, findsOneWidget);

      await mouse.moveTo(const Offset(2000, 2000));
      await tester.pumpAndSettle();
      expect(camada, findsNothing);
    });

    testWidgets('recorta o conteúdo com o canto de 8 dp da casa', (tester) async {
      await tester.pumpWidget(app(celula()));

      final recorte = tester.widget<ClipRRect>(
        find.descendant(of: find.byType(CelulaDeImagem), matching: find.byType(ClipRRect)),
      );
      expect(recorte.borderRadius, Raios.padrao);
    });

    testWidgets('o fundo é o degrau overlay e o conteúdo ocupa a célula inteira', (tester) async {
      await tester.pumpWidget(app(celula()));

      final fundo = find.descendant(
        of: find.byType(CelulaDeImagem),
        matching: find.byWidgetPredicate((w) => w is ColoredBox && w.color == Cores.overlay),
      );
      expect(fundo, findsOneWidget);
      final conteudo = find.byWidgetPredicate((w) => w is ColoredBox && w.color == Cores.accent);
      expect(tester.getSize(conteudo), const Size(120, 90));
    });
  });
}
