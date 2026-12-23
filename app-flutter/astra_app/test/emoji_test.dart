import 'dart:async';

import 'package:astra_app/api_do_seletor.dart';
import 'package:astra_app/seletor_de_emoji/busca_de_emoji.dart';
import 'package:astra_app/seletor_de_emoji/catalogo_de_emoji.dart';
import 'package:astra_app/seletor_de_emoji/dialogo_de_emoji.dart';
import 'package:astra_app/seletor_de_emoji/inserir_no_cursor.dart';
import 'package:astra_ui/astra_ui.dart' show BotaoIcone, Campo, Espacos, Medidas;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';

const _tamanhos = {
  CategoriaDeEmoji.rostos: 122,
  CategoriaDeEmoji.pessoas: 134,
  CategoriaDeEmoji.natureza: 199,
  CategoriaDeEmoji.comida: 122,
  CategoriaDeEmoji.atividades: 95,
  CategoriaDeEmoji.viagem: 128,
  CategoriaDeEmoji.objetos: 219,
  CategoriaDeEmoji.simbolos: 266,
};

TextEditingController controleCom(String texto, TextSelection selecao) =>
    TextEditingController.fromValue(TextEditingValue(text: texto, selection: selecao));

Finder botaoDe(String rotulo) => find.byWidgetPredicate((w) => w is BotaoIcone && w.rotulo == rotulo);

bool marcado(WidgetTester tester, String rotulo) => tester.widget<BotaoIcone>(botaoDe(rotulo)).marcado;

void main() {
  setUpAll(prepararDatas);

  group('catálogo', () {
    test('cada categoria tem a quantidade de emojis do catálogo do Kotlin', () {
      expect({for (final categoria in CategoriaDeEmoji.values) categoria: categoria.entradas.length}, _tamanhos);
    });

    test('são 1285 emojis ao todo', () {
      expect(CategoriaDeEmoji.values.expand((categoria) => categoria.entradas), hasLength(1285));
    });

    test('todo emoji vem sem espaço, e todo nome vem preenchido e em minúsculas', () {
      for (final categoria in CategoriaDeEmoji.values) {
        for (final (:emoji, :nome) in categoria.entradas) {
          expect(emoji, isNotEmpty);
          expect(emoji, isNot(contains(RegExp(r'\s'))), reason: emoji);
          expect(nome, isNotEmpty, reason: emoji);
          expect(nome, nome.toLowerCase(), reason: emoji);
        }
      }
    });

    test('a ordem é a do Kotlin: rostos começa pelo sorriso e símbolos termina nas cartas', () {
      expect(CategoriaDeEmoji.rostos.entradas.first, (emoji: '😀', nome: 'grinning face'));
      expect(CategoriaDeEmoji.pessoas.entradas.first, (emoji: '👋', nome: 'waving hand sign'));
      expect(CategoriaDeEmoji.simbolos.entradas.last, (emoji: '🎴', nome: 'flower playing cards'));
    });

    test('emoji composto por junção é lido inteiro', () {
      final urso = CategoriaDeEmoji.natureza.entradas.firstWhere((entrada) => entrada.emoji.runes.contains(0x200D));
      expect(urso.nome, 'bear face');
      expect(urso.emoji.runes.length, greaterThan(2));
    });

    test('cada categoria tem um ícone próprio', () {
      expect({for (final categoria in CategoriaDeEmoji.values) categoria.icone}, hasLength(8));
    });

    test('ler duas vezes devolve a mesma lista', () {
      expect(identical(CategoriaDeEmoji.comida.entradas, CategoriaDeEmoji.comida.entradas), isTrue);
    });
  });

  group('busca', () {
    test('termo vazio ou só de espaços não acha nada', () {
      expect(buscarEmojis(''), isEmpty);
      expect(buscarEmojis('   '), isEmpty);
    });

    test('acha pelo nome em inglês, sem diferenciar maiúsculas e ignorando espaços nas pontas', () {
      expect(buscarEmojis('grinning face').first, '😀');
      expect(buscarEmojis('GRINNING FACE'), buscarEmojis('grinning face'));
      expect(buscarEmojis('  grinning face  '), buscarEmojis('grinning face'));
    });

    test('acha pelo apelido em português, com e sem acento', () {
      expect(buscarEmojis('joinha').first, '👍');
      expect(buscarEmojis('coracao'), contains('❤️'));
      expect(buscarEmojis('coração'), contains('❤️'));
      expect(buscarEmojis('café'), contains('☕'));
    });

    test('acha pelo nome da categoria, com e sem acento em símbolos', () {
      expect(buscarEmojis('natureza'), contains('🐶'));
      expect(buscarEmojis('símbolos'), contains('❤️'));
      expect(buscarEmojis('simbolos'), contains('❤️'));
    });

    test('quem começa por uma palavra do nome vem antes de quem só contém o termo, mesmo vindo depois no catálogo', () {
      final achados = buscarEmojis('ball');
      expect(achados, containsAll(['🏀', '🎾']));
      expect(achados.indexOf('🎾'), lessThan(achados.indexOf('🏀')));
    });

    test('um emoji de duas categorias é achado pelo nome de qualquer uma das duas', () {
      expect(buscarEmojis('rostos'), contains('🙈'));
      expect(buscarEmojis('natureza'), contains('🙈'));
    });

    test('um emoji que está em duas categorias aparece uma vez só', () {
      expect(buscarEmojis('see-no-evil'), ['🙈']);
    });

    test('nenhum resultado se repete, em nenhum termo', () {
      for (final termo in ['a', 'e', 'face', 'heart', 'o']) {
        final achados = buscarEmojis(termo);
        expect(achados.toSet(), hasLength(achados.length), reason: termo);
      }
    });

    test('termo sem correspondência não acha nada', () {
      expect(buscarEmojis('zzzzzz'), isEmpty);
    });

    test('um apelido de emoji fora do catálogo não traz o emoji', () {
      expect(buscarEmojis('triste'), isNot(contains('☹️')));
      expect(buscarEmojis('triste'), contains('😢'));
    });
  });

  group('inserir no cursor', () {
    test('sem cursor definido, entra no fim', () {
      final controle = TextEditingController(text: 'oi');
      controle.inserir('😀');
      expect(controle.text, 'oi😀');
      expect(controle.selection, const TextSelection.collapsed(offset: 4));
    });

    test('com o cursor no meio, entra ali e o cursor passa para depois do emoji', () {
      final controle = controleCom('abcd', const TextSelection.collapsed(offset: 2));
      controle.inserir('😀');
      expect(controle.text, 'ab😀cd');
      expect(controle.selection, const TextSelection.collapsed(offset: 4));
    });

    test('com texto selecionado, troca a seleção pelo emoji', () {
      final controle = controleCom('abcd', const TextSelection(baseOffset: 1, extentOffset: 3));
      controle.inserir('🔥');
      expect(controle.text, 'a🔥d');
      expect(controle.selection, const TextSelection.collapsed(offset: 3));
    });

    test('a seleção feita de trás para frente troca igual', () {
      final controle = controleCom('abcd', const TextSelection(baseOffset: 3, extentOffset: 1));
      controle.inserir('🔥');
      expect(controle.text, 'a🔥d');
    });

    test('no começo e no fim do texto', () {
      final comeco = controleCom('abc', const TextSelection.collapsed(offset: 0))..inserir('🔥');
      final fim = controleCom('abc', const TextSelection.collapsed(offset: 3))..inserir('🔥');
      expect(comeco.text, '🔥abc');
      expect(fim.text, 'abc🔥');
    });

    test('dois emojis seguidos entram um depois do outro', () {
      final controle = controleCom('ab', const TextSelection.collapsed(offset: 1))
        ..inserir('😀')
        ..inserir('🔥');
      expect(controle.text, 'a😀🔥b');
    });

    test('emoji composto conta pelo tamanho inteiro ao mover o cursor', () {
      const familia = '👨‍👩‍👧‍👦';
      final controle = controleCom('ab', const TextSelection.collapsed(offset: 1))..inserir(familia);
      expect(controle.text, 'a${familia}b');
      expect(controle.selection, const TextSelection.collapsed(offset: 1 + familia.length));
    });

    test('o texto em composição é encerrado', () {
      final controle = TextEditingController.fromValue(
        const TextEditingValue(
          text: 'ab',
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange(start: 0, end: 2),
        ),
      )..inserir('😀');
      expect(controle.value.composing, TextRange.empty);
    });
  });

  group('diálogo de emoji', () {
    late BuildContext contexto;
    late List<String> escolhidos;
    late List<String> registrados;
    late List<String> guardados;
    var fechou = false;

    Future<void> abrir(
      WidgetTester tester, {
      List<String> recentes = const [],
      Future<void> Function(String emoji)? registrar,
    }) async {
      await tester.pumpWidget(
        comTextos(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(size: Size(800, 700), disableAnimations: true),
              child: Shortcuts(
                shortcuts: WidgetsApp.defaultShortcuts,
                child: Actions(
                  actions: WidgetsApp.defaultActions,
                  child: Overlay.wrap(
                    child: Builder(
                      builder: (context) {
                        contexto = context;
                        return const SizedBox();
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      escolhidos = [];
      registrados = [];
      guardados = [...recentes];
      fechou = false;
      unawaited(
        abrirEmojis(
          contexto,
          emojis: EmojisDoSeletor(
            recentes: () => List.of(guardados),
            registrar:
                registrar ??
                (emoji) async {
                  registrados.add(emoji);
                  guardados = [emoji, ...guardados.where((guardado) => guardado != emoji)];
                },
          ),
          aoEscolher: escolhidos.add,
        ).then((_) => fechou = true),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
    }

    Future<void> digitar(WidgetTester tester, String texto) async {
      await tester.enterText(find.byType(EditableText), texto);
      await tester.pump();
    }

    testWidgets('sem recentes abre nos rostos, sem a aba de recentes, com o campo focado', (tester) async {
      await abrir(tester);

      expect(find.text('Emojis'), findsOneWidget);
      expect(find.text('Buscar emoji'), findsOneWidget);
      expect(botaoDe('😀'), findsOneWidget);
      expect(botaoDe('🐶'), findsNothing);
      expect(botaoDe('Recentes'), findsNothing);
      expect(marcado(tester, 'Rostos'), isTrue);
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
    });

    testWidgets('com recentes abre neles, na ordem, e a aba de recentes vem marcada e primeiro', (tester) async {
      await abrir(tester, recentes: ['🔥', '🎉']);

      expect(botaoDe('😀'), findsNothing);
      expect(tester.getTopLeft(botaoDe('🔥')).dx, lessThan(tester.getTopLeft(botaoDe('🎉')).dx));
      expect(marcado(tester, 'Recentes'), isTrue);
      expect(marcado(tester, 'Rostos'), isFalse);
      expect(tester.getTopLeft(botaoDe('Recentes')).dx, lessThan(tester.getTopLeft(botaoDe('Rostos')).dx));
    });

    testWidgets('tocar num emoji o entrega e o registra, e o diálogo continua aberto', (tester) async {
      await abrir(tester);

      await tester.tap(botaoDe('😀'));
      await tester.pump();

      expect(escolhidos, ['😀']);
      expect(registrados, ['😀']);
      expect(find.text('Emojis'), findsOneWidget);
      expect(fechou, isFalse);
    });

    testWidgets('escolher vários seguidos entrega todos na ordem', (tester) async {
      await abrir(tester);

      for (final emoji in ['😀', '😂', '😀']) {
        await tester.tap(botaoDe(emoji));
        await tester.pump();
      }

      expect(escolhidos, ['😀', '😂', '😀']);
      expect(registrados, ['😀', '😂', '😀']);
    });

    testWidgets('a falha ao registrar não derruba nada e o emoji já foi entregue', (tester) async {
      await abrir(tester, registrar: (_) => Future.error(StateError('disco cheio')));

      await tester.tap(botaoDe('😀'));
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(escolhidos, ['😀']);
      expect(find.text('Emojis'), findsOneWidget);
    });

    testWidgets('os recentes não se reorganizam enquanto o diálogo está aberto', (tester) async {
      await abrir(tester, recentes: ['🔥', '🎉']);
      final antes = tester.getTopLeft(botaoDe('🔥'));

      await tester.tap(botaoDe('🎉'));
      await tester.pump();

      expect(tester.getTopLeft(botaoDe('🔥')), antes);
    });

    testWidgets('voltar à aba de recentes mostra os mesmos, na mesma ordem, mesmo depois de escolher um', (
      tester,
    ) async {
      await abrir(tester, recentes: ['🔥', '🎉']);
      final antes = tester.getTopLeft(botaoDe('🔥'));

      await tester.tap(botaoDe('🎉'));
      await tester.pump();
      await tester.tap(botaoDe('Natureza'));
      await tester.pump();
      expect(botaoDe('🔥'), findsNothing);
      await tester.tap(botaoDe('Recentes'));
      await tester.pump();

      expect(marcado(tester, 'Recentes'), isTrue);
      expect(marcado(tester, 'Natureza'), isFalse);
      expect(tester.getTopLeft(botaoDe('🔥')), antes);
      expect(tester.getTopLeft(botaoDe('🔥')).dx, lessThan(tester.getTopLeft(botaoDe('🎉')).dx));
    });

    testWidgets('tocar numa aba troca a categoria e marca a aba', (tester) async {
      await abrir(tester);

      await tester.tap(botaoDe('Natureza'));
      await tester.pump();

      expect(botaoDe('🐶'), findsOneWidget);
      expect(botaoDe('😀'), findsNothing);
      expect(marcado(tester, 'Natureza'), isTrue);
      expect(marcado(tester, 'Rostos'), isFalse);
    });

    testWidgets('as oito categorias têm aba com o rótulo em português', (tester) async {
      await abrir(tester);

      for (final rotulo in ['Rostos', 'Pessoas', 'Natureza', 'Comida', 'Atividades', 'Viagem', 'Objetos', 'Símbolos']) {
        expect(botaoDe(rotulo), findsOneWidget, reason: rotulo);
      }
    });

    testWidgets('cada aba, pelo rótulo escrito, mostra o primeiro emoji da sua categoria', (tester) async {
      await abrir(tester);
      const rotulos = {
        CategoriaDeEmoji.rostos: 'Rostos',
        CategoriaDeEmoji.pessoas: 'Pessoas',
        CategoriaDeEmoji.natureza: 'Natureza',
        CategoriaDeEmoji.comida: 'Comida',
        CategoriaDeEmoji.atividades: 'Atividades',
        CategoriaDeEmoji.viagem: 'Viagem',
        CategoriaDeEmoji.objetos: 'Objetos',
        CategoriaDeEmoji.simbolos: 'Símbolos',
      };

      for (final MapEntry(key: categoria, value: rotulo) in rotulos.entries) {
        await tester.tap(botaoDe(rotulo));
        await tester.pump();
        expect(botaoDe(categoria.entradas.first.emoji), findsOneWidget, reason: rotulo);
        expect(marcado(tester, rotulo), isTrue, reason: rotulo);
      }
    });

    testWidgets('o painel usa a largura média do catálogo', (tester) async {
      await abrir(tester);

      expect(
        tester.getSize(find.byType(CorpoDeEmojis)).width,
        Medidas.larguraDoDialogoMedio - 2 * Espacos.respiroDoDialogo,
      );
    });

    testWidgets('digitar uma busca troca as abas pelos achados, e apagar as devolve', (tester) async {
      await abrir(tester);
      await tester.tap(botaoDe('Natureza'));
      await tester.pump();

      await digitar(tester, 'grinning face');
      expect(botaoDe('😀'), findsOneWidget);
      expect(botaoDe('🐶'), findsNothing);
      expect(botaoDe('Rostos'), findsNothing);

      await digitar(tester, '');
      expect(botaoDe('Rostos'), findsOneWidget);
      expect(marcado(tester, 'Natureza'), isTrue);
      expect(botaoDe('🐶'), findsOneWidget);
    });

    testWidgets('buscar em todas as categorias, não só na aberta', (tester) async {
      await abrir(tester);

      await digitar(tester, 'dog face');

      expect(botaoDe('🐶'), findsOneWidget);
    });

    testWidgets('busca sem achados diz que não achou, com o termo, e esconde as abas', (tester) async {
      await abrir(tester);

      await digitar(tester, '  zzzzzz ');

      expect(find.text('Nenhum emoji encontrado para “zzzzzz”.'), findsOneWidget);
      expect(botaoDe('Rostos'), findsNothing);
      expect(find.byType(BotaoIcone), findsNothing);
    });

    testWidgets('o aviso de busca sem achados é uma região viva', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester);

      await digitar(tester, 'zzzzzz');

      expect(
        tester.getSemantics(find.text('Nenhum emoji encontrado para “zzzzzz”.')),
        matchesSemantics(label: 'Nenhum emoji encontrado para “zzzzzz”.', isLiveRegion: true),
      );
      semantica.dispose();
    });

    testWidgets('um termo só de espaços mantém as abas e a categoria', (tester) async {
      await abrir(tester);

      await digitar(tester, '    ');

      expect(botaoDe('Rostos'), findsOneWidget);
      expect(botaoDe('😀'), findsOneWidget);
    });

    testWidgets('a grade tem altura fixa em qualquer estado', (tester) async {
      await abrir(tester);
      final grade = find.byWidgetPredicate((w) => w is SizedBox && w.height == Medidas.alturaDaGradeDoSeletor);

      final rostos = tester.getSize(grade);
      await tester.tap(botaoDe('Natureza'));
      await tester.pump();
      final natureza = tester.getSize(grade);
      await digitar(tester, 'zzzzzz');
      final vazia = tester.getSize(grade);

      expect(rostos.height, Medidas.alturaDaGradeDoSeletor);
      expect(natureza, rostos);
      expect(vazia, rostos);
    });

    testWidgets('cada emoji é um alvo de 34 dp, acima do mínimo de 24, escrito no tamanho do token', (tester) async {
      await abrir(tester);

      final tamanho = tester.getSize(botaoDe('😀'));
      final texto = tester.widget<Text>(find.descendant(of: botaoDe('😀'), matching: find.byType(Text)));

      expect(tamanho, const Size.square(Medidas.alvoDoIcone));
      expect(tamanho.width, greaterThanOrEqualTo(Medidas.alvoMinimo));
      expect(texto.style!.fontSize, Medidas.tamanhoDoEmoji);
      expect(texto.data, '😀');
    });

    testWidgets('a grade põe em cada linha quantos alvos inteiros de 34 dp couberem', (tester) async {
      await abrir(tester);
      final porLinha = (Medidas.larguraDoDialogoMedio - 2 * Espacos.respiroDoDialogo) ~/ Medidas.alvoDoIcone;
      final primeiros = [for (final (:emoji, nome: _) in CategoriaDeEmoji.rostos.entradas.take(porLinha + 1)) emoji];
      final topo = tester.getTopLeft(botaoDe(primeiros.first)).dy;

      final naPrimeiraLinha = primeiros.where((emoji) => tester.getTopLeft(botaoDe(emoji)).dy == topo);

      expect(naPrimeiraLinha, hasLength(porLinha));
      expect(tester.getTopLeft(botaoDe(primeiros.last)).dy, greaterThan(topo));
    });

    testWidgets('as abas se espalham de ponta a ponta do painel', (tester) async {
      await abrir(tester);
      final painel = tester.getRect(find.byType(CorpoDeEmojis));

      expect(tester.getTopLeft(botaoDe('Rostos')).dx, painel.left);
      expect(tester.getTopRight(botaoDe('Símbolos')).dx, painel.right);
    });

    testWidgets('o campo de busca não tem contador', (tester) async {
      await abrir(tester);

      expect(tester.widget<Campo>(find.byType(Campo)).limite, isNull);
    });

    testWidgets('Esc fecha o diálogo', (tester) async {
      await abrir(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump();

      expect(find.text('Emojis'), findsNothing);
      expect(fechou, isTrue);
    });
  });
}
