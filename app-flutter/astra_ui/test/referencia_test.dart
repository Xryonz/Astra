import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho, {double largura = 320}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: largura, child: filho),
    ),
  ),
);

Widget appComTeclado(Widget filho) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: FocusScope(
          autofocus: true,
          child: FocusTraversalGroup(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 320, child: filho),
            ),
          ),
        ),
      ),
    ),
  ),
);

bool temAnel(WidgetTester tester) {
  final anel = Border.all(color: Cores.accent, width: Medidas.anelDeFoco);
  return tester
      .widgetList<DecoratedBox>(find.byType(DecoratedBox))
      .any((caixa) => caixa.decoration is BoxDecoration && (caixa.decoration as BoxDecoration).border == anel);
}

ReferenciaDaMensagem comPulo(VoidCallback aoIr) => ReferenciaDaMensagem(
  autor: 'Bia',
  resumo: 'bom dia, pessoal',
  rotulo: 'Em resposta a Bia: bom dia, pessoal',
  aoIrParaOriginal: aoIr,
  rotuloDeIrParaOriginal: 'Ir para a mensagem original',
);

const _referencia = ReferenciaDaMensagem(
  autor: 'Bia',
  resumo: 'bom dia, pessoal',
  rotulo: 'Em resposta a Bia: bom dia, pessoal',
);

Widget cartao({ReferenciaDaMensagem? referencia = _referencia, String texto = 'concordo'}) => CartaoDeMensagem(
  rotuloDeEditada: 'editada',
  autor: 'Ana',
  hora: '14:32',
  texto: texto,
  referencia: referencia,
);

Finder miniCartao() => find.byType(MiniCartaoDeReferencia);

void main() {
  group('MiniCartaoDeReferencia', () {
    testWidgets('mostra o autor e o resumo numa linha só', (tester) async {
      await tester.pumpWidget(app(cartao()));

      final linha = tester.widget<RichText>(find.descendant(of: miniCartao(), matching: find.byType(RichText)));
      expect(linha.text.toPlainText(), 'Bia  bom dia, pessoal');
      expect(linha.maxLines, 1);
    });

    testWidgets('o autor vai em text1 de 12 sp e o resumo em apoio, text3 de 11 sp', (tester) async {
      await tester.pumpWidget(app(cartao()));

      final linha = tester.widget<RichText>(find.descendant(of: miniCartao(), matching: find.byType(RichText)));
      final partes = ((linha.text as TextSpan).children!.single as TextSpan).children!.cast<TextSpan>();
      expect(partes[0].style?.color, Cores.text1);
      expect(partes[0].style?.fontSize, 12);
      expect(partes[1].style?.color, Cores.text3);
      expect(partes[1].style?.fontSize, 11);
    });

    testWidgets('é um cartão de 8 dp, sem borda, um degrau acima do cartão da mensagem', (tester) async {
      await tester.pumpWidget(app(cartao()));

      final mini = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.descendant(of: miniCartao(), matching: find.byType(Cartao)),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoracao = mini.decoration as BoxDecoration;
      expect(decoracao.borderRadius, BorderRadius.circular(8));
      expect(decoracao.border, isNull);
      expect(decoracao.color, Cores.raised);
    });

    testWidgets('ocupa a largura inteira do cartão, menos o respiro de 12 dp, e fica 8 dp acima da fala', (
      tester,
    ) async {
      await tester.pumpWidget(app(cartao()));

      final fora = tester.getRect(find.byType(CartaoDeMensagem));
      final mini = tester.getRect(miniCartao());
      final avatar = tester.getRect(find.byType(AvatarDeInicial));
      expect(mini.left - fora.left, 12);
      expect(fora.right - mini.right, 12);
      expect(mini.top - fora.top, 10);
      expect(avatar.top - mini.bottom, 8);
    });

    testWidgets('resumo comprido não quebra a linha: o mini-cartão mantém a mesma altura', (tester) async {
      await tester.pumpWidget(app(cartao()));
      final curto = tester.getSize(miniCartao()).height;

      await tester.pumpWidget(
        app(
          cartao(
            referencia: ReferenciaDaMensagem(autor: 'Bia', resumo: 'muito ' * 80, rotulo: 'Em resposta a Bia'),
          ),
        ),
      );

      expect(tester.getSize(miniCartao()).height, curto);
    });

    testWidgets('sem referência não há mini-cartão e a fala começa no respiro do cartão', (tester) async {
      await tester.pumpWidget(app(cartao(referencia: null)));

      final fora = tester.getRect(find.byType(CartaoDeMensagem));
      expect(miniCartao(), findsNothing);
      expect(tester.getRect(find.byType(AvatarDeInicial)).top - fora.top, 10);
    });

    testWidgets('o leitor de tela lê a referência antes da fala, numa fala só', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app(cartao()));

      expect(
        tester.getSemantics(find.byType(CartaoDeMensagem)).label,
        'Em resposta a Bia: bom dia, pessoal. Ana, 14:32: concordo',
      );
      semantica.dispose();
    });

    testWidgets('sem referência o rótulo do leitor de tela continua só com a fala', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app(cartao(referencia: null)));

      expect(tester.getSemantics(find.byType(CartaoDeMensagem)).label, 'Ana, 14:32: concordo');
      semantica.dispose();
    });
  });

  group('MiniCartaoDeReferencia com pulo para o original', () {
    testWidgets('sem pulo o mini-cartão não é alvo: Tab não o alcança, sem anel e sem cursor de clique', (
      tester,
    ) async {
      await tester.pumpWidget(appComTeclado(cartao()));
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(temAnel(tester), isFalse);
      expect(FocusManager.instance.primaryFocus?.context?.widget, isA<FocusScope>());
    });

    testWidgets('com pulo, o toque chama o pulo uma vez', (tester) async {
      var pulos = 0;
      await tester.pumpWidget(app(cartao(referencia: comPulo(() => pulos++))));

      await tester.tap(miniCartao());

      expect(pulos, 1);
    });

    testWidgets('com pulo, Tab foca o mini-cartão com o anel da casa e Enter chama o pulo', (tester) async {
      var pulos = 0;
      await tester.pumpWidget(appComTeclado(cartao(referencia: comPulo(() => pulos++))));
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(temAnel(tester), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(pulos, 1);
    });

    testWidgets('Enter no mini-cartão não abre o menu do cartão da mensagem', (tester) async {
      final menus = <Offset>[];
      await tester.pumpWidget(
        appComTeclado(
          CartaoDeMensagem(
            rotuloDeEditada: 'editada',
            autor: 'Ana',
            hora: '14:32',
            texto: 'concordo',
            referencia: comPulo(() {}),
            aoAbrirMenu: menus.add,
          ),
        ),
      );
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(menus, isEmpty);
    });

    testWidgets('o mini-cartão tem alvo de pelo menos 24 dp de altura, com pulo ou sem', (tester) async {
      await tester.pumpWidget(app(cartao(referencia: comPulo(() {}))));
      expect(tester.getSize(miniCartao()).height, greaterThanOrEqualTo(Medidas.alvoMinimo));

      await tester.pumpWidget(app(cartao()));
      expect(tester.getSize(miniCartao()).height, greaterThanOrEqualTo(Medidas.alvoMinimo));
    });

    testWidgets('o leitor de tela recebe a ação "Ir para a mensagem original" no cartão e ela chama o pulo', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      var pulos = 0;
      await tester.pumpWidget(app(cartao(referencia: comPulo(() => pulos++))));

      final no = tester.getSemantics(find.byType(CartaoDeMensagem));
      expect(no.getSemanticsData().customSemanticsActionIds, isNotEmpty);
      final acao = CustomSemanticsAction.getAction(no.getSemanticsData().customSemanticsActionIds!.single)!;
      expect(acao.label, 'Ir para a mensagem original');
      tester.semantics.performAction(
        find.semantics.byLabel(RegExp('Ana, 14:32')),
        SemanticsAction.customAction,
        args: CustomSemanticsAction.getIdentifier(acao),
      );

      expect(pulos, 1);
      semantica.dispose();
    });

    testWidgets('sem pulo o cartão não oferece ação nenhuma ao leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app(cartao()));

      expect(tester.getSemantics(find.byType(CartaoDeMensagem)).getSemanticsData().customSemanticsActionIds, isEmpty);
      semantica.dispose();
    });

    test('pulo e rótulo do pulo vêm juntos: um sem o outro é erro', () {
      expect(
        () => ReferenciaDaMensagem(autor: 'Bia', resumo: 'oi', rotulo: 'r', aoIrParaOriginal: () {}),
        throwsAssertionError,
      );
      expect(
        () => ReferenciaDaMensagem(autor: 'Bia', resumo: 'oi', rotulo: 'r', rotuloDeIrParaOriginal: 'Ir'),
        throwsAssertionError,
      );
    });
  });
}
