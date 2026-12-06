import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho, {double largura = 300}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: largura, child: filho),
    ),
  ),
);

Widget cartao({String autor = 'Ana', String hora = '14:32', String texto = 'oi, tudo bem?'}) =>
    CartaoDeMensagem(autor: autor, hora: hora, texto: texto);

Color? fundoDe(WidgetTester tester, Finder alvo) {
  final caixa = tester.widget<DecoratedBox>(
    find.descendant(of: alvo, matching: find.byType(DecoratedBox)).first,
  );
  return (caixa.decoration as BoxDecoration).color;
}

void main() {
  group('inicialDoNome', () {
    test('põe em maiúscula a primeira letra depois dos espaços', () {
      expect(inicialDoNome('  ana'), 'A');
    });

    test('mantém um emoji inteiro, sem partir o caractere', () {
      expect(inicialDoNome('✨ Brilho'), '✨');
      expect(inicialDoNome('🌙 Lua'), '🌙');
    });

    test('nome vazio ou só de espaços dá texto vazio', () {
      expect(inicialDoNome(''), '');
      expect(inicialDoNome('   '), '');
    });
  });

  group('CartaoDeMensagem', () {
    testWidgets('mostra autor, hora e texto, e a inicial do autor no círculo', (tester) async {
      await tester.pumpWidget(app(cartao()));

      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('14:32'), findsOneWidget);
      expect(find.text('oi, tudo bem?'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('o leitor de tela lê autor, hora e texto numa fala só, sem repetir a inicial', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app(cartao()));

      expect(find.bySemanticsLabel('Ana, 14:32: oi, tudo bem?'), findsOneWidget);
      expect(find.bySemanticsLabel('A'), findsNothing);
      expect(find.bySemanticsLabel('Ana'), findsNothing);
      semantica.dispose();
    });

    testWidgets('sem hora a etiqueta não deixa vírgula solta e a hora não ocupa lugar', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app(cartao(hora: '')));

      expect(find.bySemanticsLabel('Ana: oi, tudo bem?'), findsOneWidget);
      expect(find.text(''), findsNothing);
      semantica.dispose();
    });

    testWidgets('autor comprido fica numa linha só e a hora continua dentro do cartão', (tester) async {
      await tester.pumpWidget(app(cartao(autor: 'Pessoa com um nome extremamente comprido'), largura: 200));

      final paragrafo = tester.renderObject<RenderParagraph>(find.text('Pessoa com um nome extremamente comprido'));
      expect(paragrafo.didExceedMaxLines, isTrue);
      final cartaoInteiro = tester.getRect(find.byType(CartaoDeMensagem));
      expect(tester.getRect(find.text('14:32')).right, lessThanOrEqualTo(cartaoInteiro.right));
      expect(tester.takeException(), isNull);
    });

    testWidgets('texto comprido quebra em várias linhas dentro do cartão e o cartão cresce com ele', (tester) async {
      await tester.pumpWidget(
        app(cartao(texto: 'uma frase bem comprida que não cabe numa linha só nesta largura'), largura: 240),
      );

      final cartaoInteiro = tester.getRect(find.byType(CartaoDeMensagem));
      final texto = tester.getRect(find.textContaining('uma frase'));
      expect(texto.right, lessThanOrEqualTo(cartaoInteiro.right));
      expect(texto.height, greaterThan(20));
      expect(cartaoInteiro.bottom, greaterThan(texto.bottom));
    });

    testWidgets('palavra comprida sem espaço quebra no meio em vez de estourar a largura', (tester) async {
      await tester.pumpWidget(app(cartao(texto: 'a' * 120), largura: 240));

      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(Text).last).right,
        lessThanOrEqualTo(tester.getRect(find.byType(CartaoDeMensagem)).right),
      );
    });

    testWidgets('dentro de um cartão, o cartão da fala sobe um degrau e o círculo sobe mais um', (tester) async {
      await tester.pumpWidget(app(Cartao(child: cartao())));

      final externo = find.byType(Cartao).first;
      final interno = find.byType(Cartao).last;
      expect(fundoDe(tester, externo), Cores.base);
      expect(fundoDe(tester, interno), Cores.raised);

      final circulo = find.ancestor(of: find.text('A'), matching: find.byType(DecoratedBox)).first;
      final decoracao = tester.widget<DecoratedBox>(circulo).decoration as BoxDecoration;
      expect(decoracao.color, Cores.overlay);
      expect(decoracao.shape, BoxShape.circle);
      expect(tester.getSize(circulo), const Size.square(Medidas.alvoDoIcone));
    });

    testWidgets('com texto de várias linhas o círculo fica no topo e a 8 dp do texto', (tester) async {
      await tester.pumpWidget(
        app(cartao(texto: 'uma frase bem comprida que não cabe numa linha só nesta largura'), largura: 240),
      );

      final circulo = tester.getRect(find.ancestor(of: find.text('A'), matching: find.byType(SizedBox)).first);
      expect(circulo.top, tester.getRect(find.byType(CartaoDeMensagem)).top + Espacos.cartaoY);
      expect(tester.getRect(find.text('Ana')).left, circulo.right + Espacos.rodapeDoDialogo);
    });

    testWidgets('autor e hora ficam na mesma linha e o texto vem embaixo', (tester) async {
      await tester.pumpWidget(app(cartao()));

      final autor = tester.getRect(find.text('Ana'));
      final hora = tester.getRect(find.text('14:32'));
      final texto = tester.getRect(find.text('oi, tudo bem?'));
      expect(hora.left, autor.right + Espacos.rodapeDoDialogo);
      expect(texto.top, greaterThanOrEqualTo(autor.bottom));
      expect(texto.left, autor.left);
    });
  });
}
