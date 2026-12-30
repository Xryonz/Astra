import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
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
              child: SizedBox(
                width: largura,
                child: NivelDeSuperficie(nivel: 1, child: filho),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

const titulos = (neutro: 'Neutros', quente: 'Quentes', frio: 'Frios');

Widget grade({
  String destaque = 'neutral-white',
  String fundo = 'neutral-black',
  ValueChanged<TemaPredefinido>? aoEscolher,
}) => GradeDeTemas(destaque: destaque, fundo: fundo, titulos: titulos, aoEscolher: aoEscolher ?? (_) {});

Widget viva(List<String> registro) {
  var destaque = 'neutral-white';
  var fundo = 'neutral-black';
  return StatefulBuilder(
    builder: (context, setState) => grade(
      destaque: destaque,
      fundo: fundo,
      aoEscolher: (tema) => setState(() {
        destaque = tema.destaque;
        fundo = tema.fundo;
        registro.add(tema.id);
      }),
    ),
  );
}

Finder cartao(String nome) => find.ancestor(of: find.text(nome), matching: find.byType(RawRadio<String>)).first;

TemaPredefinido predefinido(String id) => temasPredefinidos.firstWhere((tema) => tema.id == id);

Color? corDoCartao(WidgetTester tester, String nome) {
  for (final caixa in tester.widgetList<DecoratedBox>(
    find.descendant(of: cartao(nome), matching: find.byType(DecoratedBox)),
  )) {
    if (caixa.position == DecorationPosition.background && caixa.decoration is BoxDecoration) {
      final decoracao = caixa.decoration as BoxDecoration;
      if (decoracao.borderRadius == Raios.padrao) return decoracao.color;
    }
  }
  return null;
}

List<Color> coresDasBordas(WidgetTester tester, String nome, double largura) => [
  for (final caixa in tester.widgetList<DecoratedBox>(
    find.descendant(of: cartao(nome), matching: find.byType(DecoratedBox)),
  ))
    if (caixa.decoration case BoxDecoration(border: Border(top: BorderSide(:final color, :final width)))
        when width == largura)
      color,
];

List<Color> coresDosAneis(WidgetTester tester) => [
  for (final caixa in tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)))
    if (caixa.decoration case BoxDecoration(border: Border(top: BorderSide(:final color, width: Medidas.anelDeFoco))))
      color,
];

List<Color> coresPintadas(WidgetTester tester, String nome) => [
  for (final caixa in tester.widgetList<DecoratedBox>(
    find.descendant(of: cartao(nome), matching: find.byType(DecoratedBox)),
  ))
    if (caixa.decoration case BoxDecoration(:final color?)) color,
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
  testWidgets('mostra os três títulos e, em cada um dos 16 cartões, o nome e a frase do tema', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade()));

    for (final titulo in ['Neutros', 'Quentes', 'Frios']) {
      expect(find.text(titulo), findsOneWidget);
    }
    expect(find.byType(RawRadio<String>), findsNWidgets(16));
    for (final tema in temasPredefinidos) {
      expect(find.text(tema.nome), findsOneWidget, reason: tema.id);
      expect(find.text(tema.frase), findsOneWidget, reason: tema.id);
    }
  });

  testWidgets('os grupos vêm em ordem e cada tema fica no grupo da sua família', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade()));

    final neutros = tester.getTopLeft(find.text('Neutros')).dy;
    final quentes = tester.getTopLeft(find.text('Quentes')).dy;
    final frios = tester.getTopLeft(find.text('Frios')).dy;
    expect(neutros, lessThan(quentes));
    expect(quentes, lessThan(frios));
    for (final tema in temasPredefinidos) {
      final topo = tester.getTopLeft(find.text(tema.nome)).dy;
      final (inicio, fim) = switch (tema.familia) {
        FamiliaDeTema.neutro => (neutros, quentes),
        FamiliaDeTema.quente => (quentes, frios),
        FamiliaDeTema.frio => (frios, double.infinity),
      };
      expect(topo, allOf(greaterThan(inicio), lessThan(fim)), reason: tema.id);
    }
  });

  testWidgets('em cada grupo os cartões se dispõem em duas colunas de mesma largura, com 12 dp entre elas', (
    tester,
  ) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade()));

    final primeiro = tester.getRect(cartao('Preto e branco'));
    final segundo = tester.getRect(cartao('Obsidiana'));
    final terceiro = tester.getRect(cartao('AMOLED'));
    expect(segundo.top, primeiro.top);
    expect(segundo.width, primeiro.width);
    expect(segundo.left - primeiro.right, Espacos.cartaoX);
    expect(segundo.right, 640);
    expect(terceiro.left, primeiro.left);
    expect(terceiro.top, greaterThan(primeiro.bottom));
    expect(terceiro.top - primeiro.bottom, Espacos.cartaoX);
  });

  testWidgets('um grupo de número ímpar deixa o último cartão sozinho na linha, na largura de uma coluna', (
    tester,
  ) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade()));

    final ultimo = tester.getRect(cartao('Véspera'));
    expect(ultimo.left, tester.getRect(cartao('Preto e branco')).left);
    expect(ultimo.width, tester.getRect(cartao('Preto e branco')).width);
  });

  testWidgets('o cartão tem a amostra do tema: o fundo mais fundo, o painel e o ponto do destaque', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade()));

    for (final tema in temasPredefinidos) {
      final derivado = Tema.derivar(destaque: tema.destaque, fundo: tema.fundo);
      final cores = coresPintadas(tester, tema.nome);
      expect(cores, containsAll([derivado.vazio, derivado.raised, derivado.accent]), reason: tema.id);
    }
  });

  testWidgets('só o cartão do tema atual tem a borda de 1 dp no destaque; os outros ficam sem borda', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade(destaque: 'gold', fundo: 'void')));

    expect(coresDasBordas(tester, 'Solar', Medidas.bordaFina), [Cores.accent]);
    for (final tema in temasPredefinidos.where((tema) => tema.id != 'solar')) {
      expect(coresDasBordas(tester, tema.nome, Medidas.bordaFina), isEmpty, reason: tema.id);
    }
  });

  testWidgets('o cartão do tema atual sobe um degrau na rampa de superfícies', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade(destaque: 'gold', fundo: 'void')));

    expect(corDoCartao(tester, 'Solar'), Cores.overlay);
    expect(corDoCartao(tester, 'Obsidiana'), Cores.raised);
  });

  testWidgets('um par que não é nenhum dos 16 não marca cartão nenhum', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade(destaque: 'gold', fundo: 'navy')));

    for (final tema in temasPredefinidos) {
      expect(coresDasBordas(tester, tema.nome, Medidas.bordaFina), isEmpty, reason: tema.id);
    }
  });

  testWidgets('tocar num cartão devolve o tema inteiro', (tester) async {
    telaLarga(tester);
    final registro = <TemaPredefinido>[];
    await tester.pumpWidget(app(grade(aoEscolher: registro.add)));

    await tester.tap(find.text('Terracota'));

    expect(registro, [predefinido('terracota')]);
  });

  testWidgets('tocar no cartão que já está escolhido não chama de novo', (tester) async {
    telaLarga(tester);
    final registro = <TemaPredefinido>[];
    await tester.pumpWidget(app(grade(aoEscolher: registro.add)));

    await tester.tap(find.text('Preto e branco'));

    expect(registro, isEmpty);
  });

  testWidgets('a troca é na hora: o cartão novo muda no quadro seguinte e nada na grade é animado', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(viva([])));

    await tester.tap(find.text('Solar'));
    await tester.pump();

    expect(coresDasBordas(tester, 'Solar', Medidas.bordaFina), [Cores.accent]);
    expect(coresDasBordas(tester, 'Preto e branco', Medidas.bordaFina), isEmpty);
    expect(corDoCartao(tester, 'Solar'), Cores.overlay);
    expect(
      find.descendant(of: find.byType(GradeDeTemas), matching: find.byType(ImplicitlyAnimatedWidget)),
      findsNothing,
    );
    expect(find.descendant(of: find.byType(GradeDeTemas), matching: find.byType(AnimatedWidget)), findsNothing);
  });

  testWidgets('cada cartão pede o cursor de clique', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade()));

    for (final tema in temasPredefinidos) {
      final regioes = tester.widgetList<MouseRegion>(
        find.descendant(of: cartao(tema.nome), matching: find.byType(MouseRegion)),
      );
      expect(regioes.any((regiao) => regiao.cursor == SystemMouseCursors.click), isTrue, reason: tema.id);
    }
  });

  testWidgets('com o mouse em cima o cartão sobe de degrau sem ganhar borda', (tester) async {
    telaLarga(tester);
    modoDeDesktop(tester);
    await tester.pumpWidget(app(grade()));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(1100, 700));

    await mouse.moveTo(tester.getCenter(find.text('Solar')));
    await tester.pump();

    expect(corDoCartao(tester, 'Solar'), Cores.overlay);
    expect(coresDasBordas(tester, 'Solar', Medidas.bordaFina), isEmpty);

    await mouse.moveTo(const Offset(1100, 700));
    await tester.pump();
    expect(corDoCartao(tester, 'Solar'), Cores.raised);
  });

  testWidgets('cada cartão tem pelo menos 24 dp de altura e de largura', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade()));

    for (final tema in temasPredefinidos) {
      final tamanho = tester.getSize(cartao(tema.nome));
      expect(tamanho.height, greaterThanOrEqualTo(Medidas.alvoMinimo), reason: tema.id);
      expect(tamanho.width, greaterThanOrEqualTo(Medidas.alvoMinimo), reason: tema.id);
    }
  });

  testWidgets('em largura estreita os cartões continuam inteiros, sem estourar', (tester) async {
    telaLarga(tester);
    await tester.pumpWidget(app(grade(), largura: 360));

    expect(tester.takeException(), isNull);
    expect(tester.getRect(cartao('Obsidiana')).right, 360);
  });

  testWidgets('Tab entra na grade pelo cartão escolhido e mostra o anel de foco nele, no destaque', (tester) async {
    telaLarga(tester);
    modoDeDesktop(tester);
    await tester.pumpWidget(app(grade()));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(coresDosAneis(tester), [Cores.accent]);
    expect(coresDasBordas(tester, 'Preto e branco', Medidas.anelDeFoco), [Cores.accent]);
  });

  testWidgets('sem foco não há anel', (tester) async {
    telaLarga(tester);
    modoDeDesktop(tester);
    await tester.pumpWidget(app(grade()));
    await tester.pump();

    expect(coresDosAneis(tester), isEmpty);
  });

  testWidgets('o anel de foco fica fora do cartão e não troca a borda da escolha', (tester) async {
    telaLarga(tester);
    modoDeDesktop(tester);
    await tester.pumpWidget(app(grade()));
    final antes = tester.getRect(cartao('Preto e branco'));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(tester.getRect(cartao('Preto e branco')), antes);
    expect(coresDasBordas(tester, 'Preto e branco', Medidas.bordaFina), [Cores.accent]);
  });

  testWidgets('as setas andam pelos cartões na ordem da grade e escolhem a cada passo', (tester) async {
    telaLarga(tester);
    final registro = <String>[];
    await tester.pumpWidget(app(viva(registro)));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);

    expect(registro, ['obsidian', 'amoled', 'obsidian']);
  });

  testWidgets('depois de clicar num cartão as setas continuam dali', (tester) async {
    telaLarga(tester);
    final registro = <String>[];
    await tester.pumpWidget(app(viva(registro)));

    await tester.tap(find.text('Solar'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);

    expect(registro, ['solar', 'eclipse']);
  });

  testWidgets('o grupo é um grupo de rádio e cada cartão, um botão de rádio com nome e frase', (tester) async {
    telaLarga(tester);
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(grade(destaque: 'gold', fundo: 'void')));

    expect(find.byType(RadioGroup<String>), findsOneWidget);
    for (final tema in temasPredefinidos) {
      expect(
        tester.getSemantics(cartao(tema.nome)),
        isSemantics(
          label: '${tema.nome}\n${tema.frase}',
          hasCheckedState: true,
          isChecked: tema.id == 'solar',
          isInMutuallyExclusiveGroup: true,
          isFocusable: true,
          hasTapAction: true,
        ),
        reason: tema.id,
      );
    }
    semantica.dispose();
  });

  testWidgets('os títulos dos grupos são cabeçalhos para o leitor de tela', (tester) async {
    telaLarga(tester);
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(grade()));

    for (final titulo in ['Neutros', 'Quentes', 'Frios']) {
      expect(tester.getSemantics(find.text(titulo)), isSemantics(label: titulo, isHeader: true));
    }
    semantica.dispose();
  });

  testWidgets('a ação de toque da semântica escolhe o tema', (tester) async {
    telaLarga(tester);
    final semantica = tester.ensureSemantics();
    final registro = <TemaPredefinido>[];
    await tester.pumpWidget(app(grade(aoEscolher: registro.add)));

    tester.semantics.tap(find.semantics.byLabel('Eclipse\nCarmim sobre vinho'));

    expect(registro, [predefinido('eclipse')]);
    semantica.dispose();
  });
}
