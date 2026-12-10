import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const alvo = Key('alvo');
const tela = Size(400, 300);

Widget app({FocusNode? anterior, bool reduzir = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(size: tela, disableAnimations: reduzir),
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: Overlay.wrap(
          child: Focus(
            focusNode: anterior,
            autofocus: true,
            child: const SizedBox.expand(key: alvo),
          ),
        ),
      ),
    ),
  ),
);

Future<void> abrir(
  WidgetTester tester, {
  Offset posicao = const Offset(50, 60),
  List<ItemDeMenu> itens = const [],
}) async {
  abrirMenuDeContexto(
    tester.element(find.byKey(alvo)),
    posicao: posicao,
    itens: itens.isEmpty
        ? [
            ItemDeMenu(rotulo: 'Editar', aoEscolher: () {}),
            ItemDeMenu(rotulo: 'Apagar', aoEscolher: () {}, perigo: true),
          ]
        : itens,
  );
  await tester.pump();
}

Finder get painel => find.byType(IntrinsicWidth);

Color? corDoTexto(WidgetTester tester, String texto) => tester.widget<Text>(find.text(texto)).style?.color;

void main() {
  group('abrirMenuDeContexto', () {
    testWidgets('abre na posição pedida com os rótulos dos itens', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      expect(tester.getTopLeft(painel), const Offset(50, 60));
      expect(find.text('Editar'), findsOneWidget);
      expect(find.text('Apagar'), findsOneWidget);
    });

    testWidgets('perto da borda da janela o menu é empurrado para dentro, a 8 dp dela', (tester) async {
      tester.view.physicalSize = tela;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app());

      await abrir(tester, posicao: const Offset(395, 295));
      await tester.pump(Duracoes.entradaDoMenu);

      final retangulo = tester.getRect(painel);
      expect(retangulo.right, tela.width - Espacos.rodapeDoDialogo);
      expect(retangulo.bottom, tela.height - Espacos.rodapeDoDialogo);
    });

    testWidgets('o painel é overlay, sem borda, com cantos de 16 dp e a sombra do menu', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      final caixa = tester.widget<DecoratedBox>(find.descendant(of: painel, matching: find.byType(DecoratedBox)).first);
      final forma = caixa.decoration as BoxDecoration;
      expect(forma.color, Cores.overlay);
      expect(forma.borderRadius, Raios.painelDeMenu);
      expect(forma.border, isNull);
      expect(forma.boxShadow, Sombras.menu);
    });

    testWidgets('os itens têm pelo menos 168 dp de largura', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      expect(tester.getSize(painel).width, Medidas.larguraMinimaDoMenu + 2 * Espacos.respiroDoMenu);
    });

    testWidgets('o primeiro item abre com foco, e Enter o escolhe', (tester) async {
      final escolhidos = <String>[];
      await tester.pumpWidget(app());
      await abrir(
        tester,
        itens: [
          ItemDeMenu(rotulo: 'Editar', aoEscolher: () => escolhidos.add('Editar')),
          ItemDeMenu(rotulo: 'Apagar', aoEscolher: () => escolhidos.add('Apagar')),
        ],
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(escolhidos, ['Editar']);
    });

    testWidgets('seta para baixo vai ao item seguinte e seta para cima volta', (tester) async {
      final escolhidos = <String>[];
      await tester.pumpWidget(app());
      await abrir(
        tester,
        itens: [
          ItemDeMenu(rotulo: 'Editar', aoEscolher: () => escolhidos.add('Editar')),
          ItemDeMenu(rotulo: 'Apagar', aoEscolher: () => escolhidos.add('Apagar')),
        ],
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(escolhidos, ['Apagar']);
    });

    testWidgets('seta para cima no primeiro item não escapa do menu', (tester) async {
      final escolhidos = <String>[];
      await tester.pumpWidget(app());
      await abrir(
        tester,
        itens: [
          ItemDeMenu(rotulo: 'Editar', aoEscolher: () => escolhidos.add('Editar')),
          ItemDeMenu(rotulo: 'Apagar', aoEscolher: () => escolhidos.add('Apagar')),
        ],
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(escolhidos.length, 1);
    });

    testWidgets('tocar num item fecha o menu primeiro e só depois chama a ação', (tester) async {
      final menuAbertoNaAcao = <bool>[];
      await tester.pumpWidget(app());
      await abrir(
        tester,
        itens: [
          ItemDeMenu(
            rotulo: 'Editar',
            aoEscolher: () => menuAbertoNaAcao.add(find.byType(ModalBarrier).evaluate().isNotEmpty),
          ),
        ],
      );

      await tester.tap(find.text('Editar'));
      expect(menuAbertoNaAcao, isEmpty);
      await tester.pump();

      expect(menuAbertoNaAcao, [false]);
      await tester.pumpAndSettle();
      expect(find.text('Editar'), findsNothing);
    });

    testWidgets('Esc fecha o menu sem chamar nenhuma ação', (tester) async {
      var chamadas = 0;
      await tester.pumpWidget(app());
      await abrir(
        tester,
        itens: [ItemDeMenu(rotulo: 'Editar', aoEscolher: () => chamadas++)],
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('Editar'), findsNothing);
      expect(chamadas, 0);
    });

    testWidgets('tocar fora do menu fecha sem chamar nenhuma ação', (tester) async {
      var chamadas = 0;
      await tester.pumpWidget(app());
      await abrir(
        tester,
        itens: [ItemDeMenu(rotulo: 'Editar', aoEscolher: () => chamadas++)],
      );

      await tester.tapAt(const Offset(380, 280));
      await tester.pumpAndSettle();

      expect(find.text('Editar'), findsNothing);
      expect(chamadas, 0);
    });

    testWidgets('ao fechar o foco volta para quem o tinha antes de o menu abrir', (tester) async {
      final anterior = FocusNode();
      addTearDown(anterior.dispose);
      await tester.pumpWidget(app(anterior: anterior));
      expect(anterior.hasPrimaryFocus, isTrue);

      await abrir(tester);
      expect(anterior.hasPrimaryFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(anterior.hasPrimaryFocus, isTrue);
    });

    testWidgets('Tab não escapa do menu enquanto ele está aberto', (tester) async {
      final anterior = FocusNode();
      addTearDown(anterior.dispose);
      await tester.pumpWidget(app(anterior: anterior));
      await abrir(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);

      expect(anterior.hasPrimaryFocus, isFalse);
    });

    testWidgets('item de perigo usa o vermelho e os demais o texto secundário', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      expect(corDoTexto(tester, 'Apagar'), Cores.danger);
      expect(corDoTexto(tester, 'Editar'), isNot(Cores.danger));
    });

    testWidgets('passar o mouse acende o item, e o de perigo acende com o fundo do perigo', (tester) async {
      await tester.pumpWidget(app());
      await abrir(tester);
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      await mouse.moveTo(tester.getCenter(find.text('Editar')));
      await tester.pumpAndSettle();
      expect(corDoTexto(tester, 'Editar'), Cores.text1);
      expect(corFundoDe(tester, 'Editar'), Cores.camadaSobre);

      await mouse.moveTo(tester.getCenter(find.text('Apagar')));
      await tester.pumpAndSettle();
      expect(corFundoDe(tester, 'Apagar'), Cores.perigoFraco);
    });

    testWidgets('em repouso só os cantos que encostam no painel são de 12 dp; com o mouse o item todo vai a 12 dp', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await abrir(tester);
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      expect(
        formaDe(tester, 'Editar'),
        const BorderRadius.vertical(top: Raios.itemDeMenuArredondado, bottom: Raios.itemDeMenu),
      );
      expect(
        formaDe(tester, 'Apagar'),
        const BorderRadius.vertical(top: Raios.itemDeMenu, bottom: Raios.itemDeMenuArredondado),
      );

      await mouse.moveTo(tester.getCenter(find.text('Editar')));
      await tester.pumpAndSettle();
      expect(formaDe(tester, 'Editar'), const BorderRadius.all(Raios.itemDeMenuArredondado));
    });

    testWidgets('o hover do item leva 120 ms: no meio do caminho a cor ainda não chegou', (tester) async {
      await tester.pumpWidget(app());
      await abrir(tester);
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      await mouse.moveTo(tester.getCenter(find.text('Editar')));
      await tester.pump();
      await tester.pump(Duracoes.resposta ~/ 2);

      expect(corFundoDe(tester, 'Editar'), isNot(Cores.camadaSobre));
      await tester.pump(Duracoes.resposta);
      expect(corFundoDe(tester, 'Editar'), Cores.camadaSobre);
    });

    testWidgets('cada item é um botão com o rótulo para o leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app());

      await abrir(tester);
      await tester.pump(Duracoes.entradaDoMenu);

      expect(
        tester.getSemantics(find.bySemanticsLabel('Editar')),
        matchesSemantics(
          label: 'Editar',
          isButton: true,
          hasTapAction: true,
          isFocusable: true,
          isFocused: true,
          hasFocusAction: true,
        ),
      );
      semantica.dispose();
    });

    testWidgets('entra em 130 ms: opacidade de 0 a 1 e escala de 0,96 a 1, a partir do canto de cima', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);
      expect(opacidadeDoMenu(tester), 0);
      expect(tester.getTopLeft(painel), const Offset(50, 60));
      await tester.pump(Duracoes.entradaDoMenu ~/ 2);
      expect(opacidadeDoMenu(tester), inExclusiveRange(0, 1));
      expect(tester.getTopLeft(painel), const Offset(50, 60));
      await tester.pump(Duracoes.entradaDoMenu);

      expect(opacidadeDoMenu(tester), 1);
      expect(tester.getSize(painel).width, Medidas.larguraMinimaDoMenu + 2 * Espacos.respiroDoMenu);
    });

    testWidgets('sai em 90 ms só com opacidade, e a barreira e o foco saem na hora', (tester) async {
      final anterior = FocusNode();
      addTearDown(anterior.dispose);
      await tester.pumpWidget(app(anterior: anterior));
      await abrir(tester);
      await tester.pump(Duracoes.entradaDoMenu);
      final tamanho = tester.getSize(painel);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(find.byType(ModalBarrier), findsNothing);
      expect(anterior.hasPrimaryFocus, isTrue);
      expect(find.text('Editar'), findsOneWidget);
      await tester.pump(Duracoes.saidaDoMenu ~/ 2);
      expect(opacidadeDoMenu(tester), inExclusiveRange(0, 1));
      expect(tester.getSize(painel), tamanho);
      await tester.pump(Duracoes.saidaDoMenu);

      expect(find.text('Editar'), findsNothing);
    });

    testWidgets('com o menu saindo, tocar de novo não escolhe nem repete a ação', (tester) async {
      var chamadas = 0;
      await tester.pumpWidget(app());
      await abrir(
        tester,
        itens: [ItemDeMenu(rotulo: 'Editar', aoEscolher: () => chamadas++)],
      );
      await tester.pump(Duracoes.entradaDoMenu);

      await tester.tap(find.text('Editar'));
      await tester.pump();
      await tester.tap(find.text('Editar'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(chamadas, 1);
    });

    testWidgets('com movimento reduzido o menu aparece e some na hora', (tester) async {
      await tester.pumpWidget(app(reduzir: true));

      await abrir(tester);
      expect(find.byType(Opacity), findsNothing);
      expect(tester.getTopLeft(painel), const Offset(50, 60));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(find.text('Editar'), findsNothing);
    });

    testWidgets('cada item tem pelo menos 24 dp de altura', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      final item = find.ancestor(of: find.text('Editar'), matching: find.byType(GestureDetector)).first;
      expect(tester.getSize(item).height, greaterThanOrEqualTo(24));
    });
  });
}

double opacidadeDoMenu(WidgetTester tester) => tester.widget<Opacity>(find.byType(Opacity)).opacity;

BorderRadius formaDe(WidgetTester tester, String texto) {
  final caixa = tester.widget<AnimatedContainer>(
    find.ancestor(of: find.text(texto), matching: find.byType(AnimatedContainer)),
  );
  return (caixa.decoration! as BoxDecoration).borderRadius! as BorderRadius;
}

Color? corFundoDe(WidgetTester tester, String texto) {
  final caixa = tester.widget<DecoratedBox>(
    find.ancestor(of: find.text(texto), matching: find.byType(DecoratedBox)).first,
  );
  return (caixa.decoration as BoxDecoration).color;
}
