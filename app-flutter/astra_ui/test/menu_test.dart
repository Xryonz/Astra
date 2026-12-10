import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const alvo = Key('alvo');
const tela = Size(400, 300);

Widget app({FocusNode? anterior}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(size: tela),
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

      final retangulo = tester.getRect(painel);
      expect(retangulo.right, tela.width - Espacos.rodapeDoDialogo);
      expect(retangulo.bottom, tela.height - Espacos.rodapeDoDialogo);
    });

    testWidgets('o painel é overlay com borda border-dim e cantos de 10 dp', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      final caixa = tester.widget<DecoratedBox>(find.descendant(of: painel, matching: find.byType(DecoratedBox)).first);
      final forma = caixa.decoration as BoxDecoration;
      expect(forma.color, Cores.overlay);
      expect(forma.borderRadius, Raios.painel);
      expect(forma.border, Border.all(color: Cores.borderDim, width: Medidas.bordaFina));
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
            aoEscolher: () => menuAbertoNaAcao.add(find.text('Editar').evaluate().isNotEmpty),
          ),
        ],
      );

      await tester.tap(find.text('Editar'));
      expect(menuAbertoNaAcao, isEmpty);
      await tester.pump();

      expect(menuAbertoNaAcao, [false]);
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
      await tester.pump();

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
      await tester.pump();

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
      await tester.pump();
      expect(corDoTexto(tester, 'Editar'), Cores.text1);
      expect(corFundoDe(tester, 'Editar'), Cores.hover);

      await mouse.moveTo(tester.getCenter(find.text('Apagar')));
      await tester.pump();
      expect(corFundoDe(tester, 'Apagar'), Cores.perigoFracoSobre);
    });

    testWidgets('cada item é um botão com o rótulo para o leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app());

      await abrir(tester);
      await tester.pump();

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

    testWidgets('cada item tem pelo menos 24 dp de altura', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      final item = find.ancestor(of: find.text('Editar'), matching: find.byType(GestureDetector)).first;
      expect(tester.getSize(item).height, greaterThanOrEqualTo(24));
    });
  });
}

Color? corFundoDe(WidgetTester tester, String texto) {
  final caixa = tester.widget<DecoratedBox>(
    find.ancestor(of: find.text(texto), matching: find.byType(DecoratedBox)).first,
  );
  return (caixa.decoration as BoxDecoration).color;
}
