import 'dart:async';

import 'package:astra_app/api_do_seletor.dart';
import 'package:astra_app/conversa.dart';
import 'package:astra_app/src/rust/api/gifs.dart' show PaginaDeGifs;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_ui/astra_ui.dart' show BotaoIcone, Espacos, Medidas;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';

Mensagem fala(String id, String texto, {String autorId = 'ana'}) => Mensagem(
  id: id,
  autor: autorId == 'eu' ? 'Eu' : 'Ana',
  autorId: autorId,
  conteudo: texto,
  criadaEm: DateTime.now().toUtc().toIso8601String(),
  editada: false,
  fixada: false,
  anexos: [],
);

final minha = fala('1', 'texto meu', autorId: 'eu');

class Emojis {
  final registrados = <String>[];

  EnvioDoSeletor envio({bool comEmojis = true}) => EnvioDoSeletor(
    gifsDisponiveis: () async => false,
    listarGifs: ({termo, posicao}) async => const PaginaDeGifs(gifs: []),
    enviarGif: (gif, respondeA) => throw StateError('enviou o GIF "${gif.id}"'),
    emojis: comEmojis
        ? EmojisDoSeletor(
            recentes: () => const [],
            registrar: (emoji) async {
              registrados.add(emoji);
            },
          )
        : null,
  );
}

Widget coluna({
  EnvioDoSeletor? seletor,
  Future<Mensagem> Function(String texto, String? respondeA)? enviar,
  Future<String> Function(String mensagem, String texto)? editar,
  String rascunho = '',
  bool mostrar = true,
}) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: const MediaQueryData(size: Size(800, 700), disableAnimations: true),
      child: Shortcuts(
        shortcuts: WidgetsApp.defaultShortcuts,
        child: Actions(
          actions: WidgetsApp.defaultActions,
          child: Overlay.wrap(
            child: !mostrar
                ? const SizedBox()
                : Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: 600,
                      height: 600,
                      child: ColunaDaConversa(
                        canal: 'c1',
                        nome: 'geral',
                        mensagens: Future.value(PaginaDeMensagens(mensagens: [minha])),
                        anteriores: (cursor) => throw StateError('pediu "$cursor" sem ninguém esperar'),
                        aoVivo: const Stream.empty(),
                        tentarDeNovo: () {},
                        enviar: enviar ?? (texto, respondeA) => throw StateError('enviou "$texto"'),
                        meuId: 'eu',
                        editar: editar,
                        apagar: (mensagem) => throw StateError('apagou "$mensagem"'),
                        rascunho: rascunho,
                        guardarRascunho: (_) {},
                        seletor: seletor,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    ),
  ),
);

Finder botao(String rotulo) => find.byWidgetPredicate((w) => w is BotaoIcone && w.rotulo == rotulo);

Finder get botaoDeEmoji => botao('Emojis');

Finder get botaoDeGif => botao('GIF e figurinhas');

Finder get cartaoDeCampo => find.byType(EditableText);

TextEditingController get controleDoCampo => (cartaoDeCampo.evaluate().first.widget as EditableText).controller;

Future<void> passar(WidgetTester tester, [int vezes = 4]) async {
  for (var i = 0; i < vezes; i++) {
    await tester.pump();
  }
}

Future<void> abrirEmojis(WidgetTester tester) async {
  await tester.tap(botaoDeEmoji);
  await passar(tester);
}

Future<void> escolher(WidgetTester tester, String emoji) async {
  await tester.tap(botao(emoji));
  await tester.pump();
}

void main() {
  setUpAll(prepararDatas);

  group('o botão de emoji na caixa', () {
    testWidgets('sem o seletor ou sem emojis a caixa não tem o botão', (tester) async {
      await tester.pumpWidget(coluna());
      await tester.pump();
      expect(botaoDeEmoji, findsNothing);

      await tester.pumpWidget(coluna(seletor: Emojis().envio(comEmojis: false)));
      await tester.pump();
      expect(botaoDeEmoji, findsNothing);
    });

    testWidgets('com emojis a caixa mostra o botão ligado, à esquerda do botão de GIF', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio()));
      await tester.pump();

      expect(botaoDeEmoji, findsOneWidget);
      expect(tester.widget<BotaoIcone>(botaoDeEmoji).aoToque, isNotNull);
      expect(tester.getTopLeft(botaoDeEmoji).dx, lessThan(tester.getTopLeft(botaoDeGif).dx));
      expect(tester.getTopLeft(botaoDeEmoji).dy, tester.getTopLeft(botaoDeGif).dy);
      expect(
        tester.getTopLeft(botaoDeGif).dx - tester.getTopLeft(botaoDeEmoji).dx,
        Medidas.alvoDoIcone + Espacos.rodapeDoDialogo,
      );
    });

    testWidgets('sem emojis o botão de GIF continua sozinho', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio(comEmojis: false)));
      await tester.pump();

      expect(botaoDeGif, findsOneWidget);
    });

    testWidgets('tocar abre o diálogo de emoji', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio()));
      await tester.pump();

      await abrirEmojis(tester);

      expect(find.text('Buscar emoji'), findsOneWidget);
      expect(botao('😀'), findsOneWidget);
    });

    testWidgets('editar uma mensagem esconde o botão de GIF, mas o de emoji fica', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio(), editar: (mensagem, texto) async => texto));
      await tester.pump();

      await tester.tapAt(tester.getCenter(find.text('texto meu')), buttons: kSecondaryButton);
      await tester.pump();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();

      expect(botaoDeGif, findsNothing);
      expect(botaoDeEmoji, findsOneWidget);
      expect(tester.widget<BotaoIcone>(botaoDeEmoji).aoToque, isNotNull);
    });

    testWidgets('enquanto o envio segue, o botão de emoji fica desligado', (tester) async {
      final pendente = Completer<Mensagem>();
      await tester.pumpWidget(coluna(seletor: Emojis().envio(), enviar: (texto, respondeA) => pendente.future));
      await tester.pump();
      controleDoCampo.text = 'olá';
      await tester.pump();

      await tester.tap(find.text('Enviar'));
      await passar(tester);

      expect(tester.widget<BotaoIcone>(botaoDeEmoji).aoToque, isNull);
      expect(tester.widget<BotaoIcone>(botaoDeGif).aoToque, isNull);
      pendente.complete(fala('9', 'olá', autorId: 'eu'));
      await passar(tester);
      expect(tester.widget<BotaoIcone>(botaoDeEmoji).aoToque, isNotNull);
    });
  });

  group('escolher um emoji', () {
    testWidgets('com o campo vazio, escreve o emoji e deixa o diálogo aberto', (tester) async {
      final emojis = Emojis();
      await tester.pumpWidget(coluna(seletor: emojis.envio()));
      await tester.pump();
      await abrirEmojis(tester);

      await escolher(tester, '😀');

      expect(controleDoCampo.text, '😀');
      expect(find.text('Buscar emoji'), findsOneWidget);
      expect(emojis.registrados, ['😀']);
    });

    testWidgets('escolhe vários em seguida e todos ficam no campo, em ordem', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio()));
      await tester.pump();
      await abrirEmojis(tester);

      for (final emoji in ['😀', '😂', '😀']) {
        await escolher(tester, emoji);
      }

      expect(controleDoCampo.text, '😀😂😀');
    });

    testWidgets('entra onde está o cursor, no meio do texto já escrito', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio()));
      await tester.pump();
      controleDoCampo.value = const TextEditingValue(text: 'olá mundo', selection: TextSelection.collapsed(offset: 3));
      await tester.pump();
      await abrirEmojis(tester);

      await escolher(tester, '😀');

      expect(controleDoCampo.text, 'olá😀 mundo');
    });

    testWidgets('troca o trecho selecionado', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio()));
      await tester.pump();
      controleDoCampo.value = const TextEditingValue(
        text: 'olá mundo',
        selection: TextSelection(baseOffset: 4, extentOffset: 9),
      );
      await tester.pump();
      await abrirEmojis(tester);

      await escolher(tester, '😎');

      expect(controleDoCampo.text, 'olá 😎');
    });

    testWidgets('fechar com Esc mantém o que foi escrito e nada é enviado', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio()));
      await tester.pump();
      await abrirEmojis(tester);
      await escolher(tester, '😀');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await passar(tester);

      expect(find.text('Buscar emoji'), findsNothing);
      expect(controleDoCampo.text, '😀');
    });

    testWidgets('fechar o diálogo devolve o foco ao campo de mensagem', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio()));
      await tester.pump();
      await abrirEmojis(tester);
      await escolher(tester, '😀');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await passar(tester);

      expect((cartaoDeCampo.evaluate().single.widget as EditableText).focusNode.hasFocus, isTrue);
    });

    testWidgets('fechar o diálogo depois de a conversa sair da tela não mexe no que já foi descartado', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio()));
      await tester.pump();
      await abrirEmojis(tester);
      await tester.pumpWidget(coluna(seletor: Emojis().envio(), mostrar: false));
      await tester.pump();
      expect(find.text('Buscar emoji'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await passar(tester);

      expect(find.text('Buscar emoji'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('o rascunho que veio de antes recebe o emoji no fim', (tester) async {
      await tester.pumpWidget(coluna(seletor: Emojis().envio(), rascunho: 'bom dia '));
      await tester.pump();
      await abrirEmojis(tester);

      await escolher(tester, '😎');

      expect(controleDoCampo.text, 'bom dia 😎');
    });
  });
}
