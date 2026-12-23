import 'dart:ui' as ui;

import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
    CartaoDeMensagem(rotuloDeEditada: 'editada', autor: autor, hora: hora, texto: texto);

class FotoDeTeste extends ImageProvider<FotoDeTeste> {
  const FotoDeTeste(this.imagem);

  final ui.Image imagem;

  @override
  Future<FotoDeTeste> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(FotoDeTeste key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: imagem.clone())));
}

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
    testWidgets('com a foto do autor o círculo mostra a foto parada e a inicial some', (tester) async {
      final imagem = (await tester.runAsync(() => createTestImage(width: 4, height: 3)))!;
      final pedidos = <String>[];

      await tester.pumpWidget(
        ProvedorDeImagens(
          fabrica: (url) {
            pedidos.add(url);
            return FotoDeTeste(imagem);
          },
          child: app(
            const CartaoDeMensagem(
              rotuloDeEditada: 'editada',
              autor: 'Ana',
              hora: '14:32',
              texto: 'oi',
              foto: 'https://cdn.exemplo/ana.webp',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(pedidos, ['https://cdn.exemplo/ana.webp']);
      expect(find.descendant(of: find.byType(AvatarDeInicial), matching: find.byType(RawImage)), findsOneWidget);
      expect(find.descendant(of: find.byType(AvatarDeInicial), matching: find.text('A')), findsNothing);
    });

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

    testWidgets('o cartão da fala tem cantos de 8 dp, um degrau abaixo dos 10 dp do painel', (tester) async {
      await tester.pumpWidget(app(Cartao(raio: Raios.listaDeMensagens, child: cartao())));

      final externo = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(Cartao).first, matching: find.byType(DecoratedBox)).first,
      );
      final interno = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(Cartao).last, matching: find.byType(DecoratedBox)).first,
      );
      expect((externo.decoration as BoxDecoration).borderRadius, BorderRadius.circular(10));
      expect((interno.decoration as BoxDecoration).borderRadius, BorderRadius.circular(8));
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

  group('CartaoDeMensagem editada e com menu', () {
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
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: SizedBox(width: 300, child: filho),
                  ),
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

    testWidgets('editada mostra a palavra ao lado da hora, a 8 dp, em apoio', (tester) async {
      await tester.pumpWidget(
        app(
          const CartaoDeMensagem(rotuloDeEditada: 'editada', autor: 'Ana', hora: '14:32', texto: 'oi', editada: true),
        ),
      );

      final hora = tester.getRect(find.text('14:32'));
      final marca = tester.getRect(find.text('editada'));
      expect(marca.left, hora.right + Espacos.rodapeDoDialogo);
      expect(marca.top, hora.top);
      expect(tester.widget<Text>(find.text('editada')).style, Tipos.apoio);
    });

    testWidgets('sem editada a palavra não aparece', (tester) async {
      await tester.pumpWidget(app(cartao()));

      expect(find.text('editada'), findsNothing);
    });

    testWidgets('o leitor de tela lê que a mensagem foi editada, com hora ou sem', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          const CartaoDeMensagem(rotuloDeEditada: 'editada', autor: 'Ana', hora: '14:32', texto: 'oi', editada: true),
        ),
      );
      expect(find.bySemanticsLabel('Ana, 14:32, editada: oi'), findsOneWidget);

      await tester.pumpWidget(
        app(const CartaoDeMensagem(rotuloDeEditada: 'editada', autor: 'Ana', hora: '', texto: 'oi', editada: true)),
      );
      expect(find.bySemanticsLabel('Ana, editada: oi'), findsOneWidget);
      semantica.dispose();
    });

    group('marca', () {
      const alfinete = IconData(0xe800);
      const marca = MarcaDaMensagem(icone: alfinete, rotulo: 'fixada');

      Widget comMarca({String hora = '14:32', bool editada = false}) => app(
        CartaoDeMensagem(
          rotuloDeEditada: 'editada',
          autor: 'Ana',
          hora: hora,
          texto: 'oi',
          editada: editada,
          marca: marca,
        ),
      );

      testWidgets('o ícone fica a 8 dp da hora, com 12 dp, em text3 e alinhado ao centro dela', (tester) async {
        await tester.pumpWidget(comMarca());

        final hora = tester.getRect(find.text('14:32'));
        final icone = tester.getRect(find.byType(Icon));
        expect(icone.left, hora.right + Espacos.rodapeDoDialogo);
        expect(icone.size, const Size.square(Medidas.iconeNaMensagem));
        expect(icone.center.dy, hora.center.dy);
        final desenhado = tester.widget<Icon>(find.byType(Icon));
        expect(desenhado.icon, alfinete);
        expect(desenhado.color, Cores.text3);
      });

      testWidgets('sem marca não há ícone', (tester) async {
        await tester.pumpWidget(app(cartao()));

        expect(find.byType(Icon), findsNothing);
      });

      testWidgets('com editada, a marca vem antes da palavra', (tester) async {
        await tester.pumpWidget(comMarca(editada: true));

        final icone = tester.getRect(find.byType(Icon));
        final editada = tester.getRect(find.text('editada'));
        expect(editada.left, icone.right + Espacos.rodapeDoDialogo);
      });

      testWidgets('o leitor de tela lê a marca depois da hora e antes de editada', (tester) async {
        final semantica = tester.ensureSemantics();
        await tester.pumpWidget(comMarca());
        expect(find.bySemanticsLabel('Ana, 14:32, fixada: oi'), findsOneWidget);

        await tester.pumpWidget(comMarca(hora: ''));
        expect(find.bySemanticsLabel('Ana, fixada: oi'), findsOneWidget);

        await tester.pumpWidget(comMarca(editada: true));
        expect(find.bySemanticsLabel('Ana, 14:32, fixada, editada: oi'), findsOneWidget);
        semantica.dispose();
      });
    });

    testWidgets('botão direito entrega a posição do toque, e o esquerdo não abre nada', (tester) async {
      final posicoes = <Offset>[];
      await tester.pumpWidget(
        appComTeclado(
          CartaoDeMensagem(
            rotuloDeEditada: 'editada',
            autor: 'Ana',
            hora: '14:32',
            texto: 'oi',
            aoAbrirMenu: posicoes.add,
          ),
        ),
      );
      final alvo = tester.getCenter(find.text('oi'));

      await tester.tapAt(alvo);
      expect(posicoes, isEmpty);
      await tester.tapAt(alvo, buttons: kSecondaryButton);

      expect(posicoes, [alvo]);
    });

    testWidgets('sem aoAbrirMenu o botão direito não faz nada e o cartão não entra no Tab', (tester) async {
      await tester.pumpWidget(appComTeclado(cartao()));
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;

      await tester.tapAt(tester.getCenter(find.text('oi, tudo bem?')), buttons: kSecondaryButton);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(temAnel(tester), isFalse);
    });

    testWidgets('Tab foca o cartão com anel, e Enter abre o menu no canto de baixo à esquerda', (tester) async {
      final posicoes = <Offset>[];
      await tester.pumpWidget(
        appComTeclado(
          CartaoDeMensagem(
            rotuloDeEditada: 'editada',
            autor: 'Ana',
            hora: '14:32',
            texto: 'oi',
            aoAbrirMenu: posicoes.add,
          ),
        ),
      );
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      expect(temAnel(tester), isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(temAnel(tester), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      final cartaoInteiro = tester.getRect(find.byType(CartaoDeMensagem));
      expect(posicoes, [cartaoInteiro.bottomLeft]);
    });

    testWidgets('o anel de foco acompanha os cantos de 8 dp do cartão', (tester) async {
      await tester.pumpWidget(
        appComTeclado(
          CartaoDeMensagem(rotuloDeEditada: 'editada', autor: 'Ana', hora: '14:32', texto: 'oi', aoAbrirMenu: (_) {}),
        ),
      );
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      final anel = Border.all(color: Cores.accent, width: Medidas.anelDeFoco);
      final decoracao = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((caixa) => caixa.decoration)
          .whereType<BoxDecoration>()
          .singleWhere((decoracao) => decoracao.border == anel);
      expect(decoracao.borderRadius, BorderRadius.circular(8));
    });

    testWidgets('o anel não aparece quando o cartão ganha foco pelo toque', (tester) async {
      await tester.pumpWidget(
        appComTeclado(
          CartaoDeMensagem(rotuloDeEditada: 'editada', autor: 'Ana', hora: '14:32', texto: 'oi', aoAbrirMenu: (_) {}),
        ),
      );
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(temAnel(tester), isFalse);
    });

    testWidgets('com menu o leitor de tela o anuncia como focável e com ação de toque; sem menu, não', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(
        appComTeclado(
          CartaoDeMensagem(rotuloDeEditada: 'editada', autor: 'Ana', hora: '14:32', texto: 'oi', aoAbrirMenu: (_) {}),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Ana, 14:32: oi')),
        matchesSemantics(label: 'Ana, 14:32: oi', isFocusable: true, hasTapAction: true, hasFocusAction: true),
      );

      await tester.pumpWidget(appComTeclado(cartao()));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Ana, 14:32: oi, tudo bem?')),
        matchesSemantics(label: 'Ana, 14:32: oi, tudo bem?'),
      );
      semantica.dispose();
    });

    testWidgets('com o foco do teclado no cartão o leitor de tela o anuncia como focado', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(
        appComTeclado(
          CartaoDeMensagem(rotuloDeEditada: 'editada', autor: 'Ana', hora: '14:32', texto: 'oi', aoAbrirMenu: (_) {}),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.pump();

      expect(
        tester.getSemantics(find.bySemanticsLabel('Ana, 14:32: oi')),
        matchesSemantics(
          label: 'Ana, 14:32: oi',
          isFocusable: true,
          isFocused: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      semantica.dispose();
    });

    testWidgets('a ação de toque do leitor de tela abre o menu', (tester) async {
      final semantica = tester.ensureSemantics();
      final posicoes = <Offset>[];
      await tester.pumpWidget(
        appComTeclado(
          CartaoDeMensagem(
            rotuloDeEditada: 'editada',
            autor: 'Ana',
            hora: '14:32',
            texto: 'oi',
            aoAbrirMenu: posicoes.add,
          ),
        ),
      );

      tester.semantics.tap(find.semantics.byLabel('Ana, 14:32: oi'));
      await tester.pump();

      expect(posicoes.length, 1);
      semantica.dispose();
    });
  });

  group('CartaoDeMensagem destacada', () {
    Widget painel({required bool destacada, bool semMovimento = false}) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: semMovimento),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            child: Cartao(
              child: CartaoDeMensagem(
                rotuloDeEditada: 'editada',
                autor: 'Ana',
                hora: '14:32',
                texto: 'oi',
                destacada: destacada,
              ),
            ),
          ),
        ),
      ),
    );

    Finder cartaoDaMensagem() => find.byType(Cartao).last;

    testWidgets('sem destaque o cartão fica no degrau do aninhamento, um acima do painel', (tester) async {
      await tester.pumpWidget(painel(destacada: false));

      expect(fundoDe(tester, cartaoDaMensagem()), Cores.raised);
    });

    testWidgets('destacado, o cartão sobe um degrau, sem cor nova', (tester) async {
      await tester.pumpWidget(painel(destacada: false));
      await tester.pumpWidget(painel(destacada: true));
      await tester.pump(Duracoes.estado);

      expect(fundoDe(tester, cartaoDaMensagem()), Cores.overlay);
    });

    testWidgets('o degrau sobe em 160 ms: aos 80 ainda está entre os dois, aos 160 chegou', (tester) async {
      await tester.pumpWidget(painel(destacada: false));
      await tester.pumpWidget(painel(destacada: true));

      await tester.pump(const Duration(milliseconds: 80));
      final meio = fundoDe(tester, cartaoDaMensagem());
      expect(meio, isNot(Cores.raised));
      expect(meio, isNot(Cores.overlay));

      await tester.pump(const Duration(milliseconds: 80));
      expect(fundoDe(tester, cartaoDaMensagem()), Cores.overlay);
    });

    testWidgets('ao perder o destaque o cartão volta ao degrau de antes, também em 160 ms', (tester) async {
      await tester.pumpWidget(painel(destacada: true));
      await tester.pumpWidget(painel(destacada: false));

      await tester.pump(const Duration(milliseconds: 80));
      expect(fundoDe(tester, cartaoDaMensagem()), isNot(Cores.overlay));

      await tester.pump(const Duration(milliseconds: 80));
      expect(fundoDe(tester, cartaoDaMensagem()), Cores.raised);
    });

    testWidgets('com movimento reduzido o degrau aparece e some na hora', (tester) async {
      await tester.pumpWidget(painel(destacada: false, semMovimento: true));
      await tester.pumpWidget(painel(destacada: true, semMovimento: true));
      await tester.pump();
      expect(fundoDe(tester, cartaoDaMensagem()), Cores.overlay);

      await tester.pumpWidget(painel(destacada: false, semMovimento: true));
      await tester.pump();
      expect(fundoDe(tester, cartaoDaMensagem()), Cores.raised);
    });

    testWidgets('nascer já destacado não anima: o primeiro quadro já está no degrau de cima', (tester) async {
      await tester.pumpWidget(painel(destacada: true));

      expect(fundoDe(tester, cartaoDaMensagem()), Cores.overlay);
    });

    testWidgets('o destaque só muda a cor: tamanho e lugar do cartão ficam iguais', (tester) async {
      await tester.pumpWidget(painel(destacada: false));
      final antes = tester.getRect(find.byType(CartaoDeMensagem));

      await tester.pumpWidget(painel(destacada: true));
      await tester.pump(Duracoes.estado);

      expect(tester.getRect(find.byType(CartaoDeMensagem)), antes);
    });
  });

  group('EntradaDaMensagem', () {
    Widget entrada({bool Function()? consumirEntrada, bool reduzir = false}) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: reduzir),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            child: EntradaDaMensagem(consumirEntrada: consumirEntrada ?? () => true, child: cartao()),
          ),
        ),
      ),
    );

    final camada = find.descendant(of: find.byType(EntradaDaMensagem), matching: find.byType(Opacity));

    double opacidade(WidgetTester tester) => tester.widget<Opacity>(camada).opacity;

    double topoDoCartao(WidgetTester tester) => tester.getTopLeft(find.byType(CartaoDeMensagem)).dy;

    testWidgets('sem entrada a consumir o cartão está inteiro e no lugar já no primeiro quadro', (tester) async {
      await tester.pumpWidget(entrada(consumirEntrada: () => false));

      expect(camada, findsNothing);
      expect(topoDoCartao(tester), 0);
    });

    testWidgets('com entrada a consumir começa invisível e 8 dp abaixo do lugar', (tester) async {
      await tester.pumpWidget(entrada());

      expect(opacidade(tester), 0);
      expect(topoDoCartao(tester), 8);
    });

    testWidgets('em 160 ms chega inteiro e no lugar', (tester) async {
      await tester.pumpWidget(entrada());

      await tester.pump(Duracoes.entradaDaMensagem);

      expect(opacidade(tester), 1);
      expect(topoDoCartao(tester), 0);
    });

    testWidgets('a entrada dura 160 ms: aos 150 ainda se move e aos 160 terminou', (tester) async {
      await tester.pumpWidget(entrada());

      await tester.pump(const Duration(milliseconds: 150));
      expect(opacidade(tester), lessThan(1));
      expect(topoDoCartao(tester), greaterThan(0));

      await tester.pump(const Duration(milliseconds: 10));
      expect(opacidade(tester), 1);
      expect(topoDoCartao(tester), 0);
    });

    testWidgets('a curva é de desaceleração: na metade do tempo já passou de 60% do caminho', (tester) async {
      await tester.pumpWidget(entrada());

      await tester.pump(const Duration(milliseconds: 80));

      expect(opacidade(tester), allOf(greaterThan(0.6), lessThan(1)));
      expect(topoDoCartao(tester), allOf(greaterThan(0), lessThan(3.2)));
    });

    testWidgets('com movimento reduzido aparece de uma vez, inteiro e no lugar', (tester) async {
      await tester.pumpWidget(entrada(reduzir: true));

      expect(camada, findsNothing);
      expect(topoDoCartao(tester), 0);
    });

    testWidgets('o leitor de tela já enxerga a mensagem no primeiro quadro, ainda invisível', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(entrada());

      expect(find.bySemanticsLabel('Ana, 14:32: oi, tudo bem?'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('consome a entrada uma vez, ao montar, e reconstruir não consome de novo', (tester) async {
      var consumos = 0;
      bool consumir() => ++consumos > 0;
      await tester.pumpWidget(entrada(consumirEntrada: consumir));
      await tester.pumpWidget(entrada(consumirEntrada: consumir));
      await tester.pump(Duracoes.entradaDaMensagem);

      expect(consumos, 1);
    });

    testWidgets('com movimento reduzido também consome, para a entrada não ficar esperando uma tela que não vem', (
      tester,
    ) async {
      var consumos = 0;
      await tester.pumpWidget(entrada(reduzir: true, consumirEntrada: () => ++consumos > 0));

      expect(consumos, 1);
    });

    testWidgets('reconstruir com outra resposta no meio da entrada não corta nem reinicia o movimento', (tester) async {
      await tester.pumpWidget(entrada());
      await tester.pump(const Duration(milliseconds: 80));
      final antes = opacidade(tester);

      await tester.pumpWidget(entrada(consumirEntrada: () => false));

      expect(opacidade(tester), antes);
      await tester.pump(const Duration(milliseconds: 80));
      expect(opacidade(tester), 1);
    });
  });
}
