import 'package:astra_ui/astra_ui.dart';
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
        find.descendant(of: miniCartao(), matching: find.byType(DecoratedBox)).first,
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
}
