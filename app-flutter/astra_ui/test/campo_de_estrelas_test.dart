import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _discosParados = 98;

Widget campo({bool reduzir = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduzir),
    child: const SizedBox(width: 800, height: 600, child: CampoDeEstrelas(cor: Cores.text1)),
  ),
);

RenderObject pintura(WidgetTester tester) => tester.renderObject(find.byType(CustomPaint).last);

double opacidadeDoCartao(WidgetTester tester) =>
    ((tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)).first.decoration) as BoxDecoration).color!.a;

void main() {
  group('CampoDeEstrelas', () {
    testWidgets('com movimento reduzido desenha o céu parado, sem meteoros e sem relógio', (tester) async {
      await tester.pumpWidget(campo(reduzir: true));

      expect(tester.hasRunningAnimations, isFalse);
      expect(pintura(tester), paintsExactlyCountTimes(#drawCircle, _discosParados));
      expect(pintura(tester), paintsExactlyCountTimes(#drawLine, 0));
    });

    testWidgets('com movimento o relógio roda e um meteoro cruza o céu no primeiro segundo', (tester) async {
      await tester.pumpWidget(campo());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(tester.hasRunningAnimations, isTrue);
      expect(pintura(tester), paintsExactlyCountTimes(#drawLine, 1));
      expect(pintura(tester), paintsExactlyCountTimes(#drawCircle, _discosParados + 1));
    });

    testWidgets('religar o movimento reduzido para o relógio', (tester) async {
      await tester.pumpWidget(campo());
      await tester.pump();
      await tester.pumpWidget(campo(reduzir: true));

      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('não entra na árvore de acessibilidade nem recebe toque', (tester) async {
      await tester.pumpWidget(campo(reduzir: true));

      expect(
        find.descendant(of: find.byType(CampoDeEstrelas), matching: find.byType(ExcludeSemantics)),
        findsOneWidget,
      );
      expect(find.descendant(of: find.byType(CampoDeEstrelas), matching: find.byType(IgnorePointer)), findsWidgets);
    });
  });

  group('Cartao sobre o fundo', () {
    Widget cartao({required bool fundoDesenhado, required bool sobreOFundo}) => FundoDaJanela(
      desenhado: fundoDesenhado,
      child: Cartao(sobreOFundo: sobreOFundo, child: const SizedBox()),
    );

    testWidgets('fica translúcido só quando a janela desenha um fundo e o cartão pede', (tester) async {
      await tester.pumpWidget(cartao(fundoDesenhado: true, sobreOFundo: true));
      expect(opacidadeDoCartao(tester), closeTo(Opacidades.painelSobreOFundo, 0.01));

      await tester.pumpWidget(cartao(fundoDesenhado: false, sobreOFundo: true));
      expect(opacidadeDoCartao(tester), 1);

      await tester.pumpWidget(cartao(fundoDesenhado: true, sobreOFundo: false));
      expect(opacidadeDoCartao(tester), 1);
    });
  });
}
