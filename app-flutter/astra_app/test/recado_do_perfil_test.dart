import 'package:astra_app/api_do_seletor.dart' show EmojisDoSeletor;
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show PerfilEditavel;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';
import 'apoio/toque.dart';
import 'edicao_do_perfil_test.dart'
    show EdicaoDeTeste, abrir, botao, campos, descartar, digitar, ligado, salvar, textoDoCampo;
import 'emoji_test.dart' show botaoDe;

const perfilComRecado = PerfilEditavel(
  nome: 'Ana Souza',
  pronomes: 'ela/dela',
  sobreMim: 'Gosto de café.',
  recado: 'em foco',
  emojiDoRecado: '☕',
);

final emojisDeTeste = EmojisDoSeletor(recentes: () => const [], registrar: (_) async {});

const camposDoRecado = 3;

Future<void> abrirComRecado(WidgetTester tester, EdicaoDeTeste edicao) => abrir(tester, edicao, emojis: emojisDeTeste);

Finder get escolherEmoji => botaoDe(textosPt.configuracoesPerfilEscolherEmojiDoRecado);

Finder get tirarEmoji => botaoDe(textosPt.configuracoesPerfilTirarEmojiDoRecado);

void main() {
  setUpAll(prepararDatas);

  group('recado', () {
    testWidgets('o recado e o emoji que vieram do servidor aparecem no formulário', (tester) async {
      await abrirComRecado(tester, EdicaoDeTeste(carregado: perfilComRecado));

      expect(find.text(textosPt.configuracoesPerfilRecado), findsOneWidget);
      expect(textoDoCampo(tester, camposDoRecado), 'em foco');
      expect(find.text('☕'), findsOneWidget);
      expect(tirarEmoji, findsOneWidget);
    });

    testWidgets('espaços nas pontas do recado e do emoji que vieram do servidor somem', (tester) async {
      const sujo = PerfilEditavel(
        nome: 'Ana Souza',
        pronomes: 'ela/dela',
        sobreMim: 'Gosto de café.',
        recado: '  em foco\n',
        emojiDoRecado: ' ☕ ',
      );
      await abrirComRecado(tester, EdicaoDeTeste(carregado: sujo));

      expect(textoDoCampo(tester, camposDoRecado), 'em foco');
      expect(find.text('☕'), findsOneWidget);
    });

    testWidgets('sem emoji o botão oferece escolher e não há como tirar', (tester) async {
      await abrirComRecado(tester, EdicaoDeTeste());

      expect(escolherEmoji, findsOneWidget);
      expect(tirarEmoji, findsNothing);
      expect(textoDoCampo(tester, camposDoRecado), '');
    });

    testWidgets('sem o seletor de emojis o campo aparece sem o botão de emoji', (tester) async {
      await abrir(tester, EdicaoDeTeste(carregado: perfilComRecado));

      expect(campos, findsNWidgets(5));
      expect(escolherEmoji, findsNothing);
      expect(tirarEmoji, findsNothing);
    });

    testWidgets('digitar o recado liga o Salvar e o envio leva o texto novo', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrirComRecado(tester, edicao);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);

      await digitar(tester, camposDoRecado, '  Voltando amanhã ');
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isTrue);
      await tocarVisivel(tester, salvar);
      await tester.pump();

      expect(edicao.envios.single.novo.recado?.trim(), 'Voltando amanhã');
      expect(edicao.envios.single.original.recado, isNull);
    });

    testWidgets('escolher um emoji no seletor fecha o diálogo, mostra o emoji e liga o Salvar', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrirComRecado(tester, edicao);

      await tocarVisivel(tester, escolherEmoji);
      await tester.pump();
      expect(find.text(textosPt.emojiTitulo), findsOneWidget);

      await tester.tap(botaoDe('😀'));
      await tester.pump();
      await tester.pump();

      expect(find.text(textosPt.emojiTitulo), findsNothing);
      expect(find.text('😀'), findsOneWidget);
      expect(tirarEmoji, findsOneWidget);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isTrue);

      await tocarVisivel(tester, salvar);
      await tester.pump();
      expect(edicao.envios.single.novo.emojiDoRecado, '😀');
    });

    testWidgets('fechar o seletor sem escolher mantém o emoji que estava', (tester) async {
      await abrirComRecado(tester, EdicaoDeTeste(carregado: perfilComRecado));

      await tocarVisivel(tester, escolherEmoji);
      await tester.pump();
      expect(find.text(textosPt.emojiTitulo), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump();

      expect(find.text(textosPt.emojiTitulo), findsNothing);
      expect(find.text('☕'), findsOneWidget);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
    });

    testWidgets('Enter no campo do recado salva', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrirComRecado(tester, edicao);

      await digitar(tester, camposDoRecado, 'Voltando amanhã');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(edicao.envios, hasLength(1));
    });

    testWidgets('tirar o emoji limpa só o emoji, liga o Salvar e o envio leva o emoji vazio', (tester) async {
      final edicao = EdicaoDeTeste(carregado: perfilComRecado);
      await abrirComRecado(tester, edicao);

      await tocarVisivel(tester, tirarEmoji);
      await tester.pump();

      expect(find.text('☕'), findsNothing);
      expect(tirarEmoji, findsNothing);
      expect(textoDoCampo(tester, camposDoRecado), 'em foco');
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isTrue);

      await tocarVisivel(tester, salvar);
      await tester.pump();
      expect(edicao.envios.single.novo.emojiDoRecado, isNull);
      expect(edicao.envios.single.original.emojiDoRecado, '☕');
    });

    testWidgets('descartar devolve o emoji que estava salvo', (tester) async {
      await abrirComRecado(tester, EdicaoDeTeste(carregado: perfilComRecado));

      await tocarVisivel(tester, tirarEmoji);
      await tester.pump();
      expect(find.text('☕'), findsNothing);

      await tocarVisivel(tester, descartar);
      await tester.pump();

      expect(find.text('☕'), findsOneWidget);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
    });

    testWidgets('recado com mais de 100 caracteres desliga o Salvar', (tester) async {
      await abrirComRecado(tester, EdicaoDeTeste());

      await digitar(tester, camposDoRecado, 'a' * 100);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isTrue);

      await digitar(tester, camposDoRecado, 'a' * 101);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
      expect(find.bySemanticsLabel(textosPt.configuracoesPerfilExcede(1)), findsOneWidget);
      expect(botao(textosPt.configuracoesPerfilSalvar), findsOneWidget);
    });
  });
}
