import 'dart:async';

import 'package:astra_app/api_do_seletor.dart';
import 'package:astra_app/conversa.dart';
import 'package:astra_app/conversa/erros_da_conversa.dart';
import 'package:astra_app/src/rust/api/figurinhas.dart' show Figurinha;
import 'package:astra_app/src/rust/api/gifs.dart' show Gif, PaginaDeGifs;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart' show BotaoIcone, CelulaDeImagem, Duracoes;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';

const _rotuloDoBotao = 'GIF e figurinhas';

Mensagem fala(String id, String texto, {String autor = 'Ana', String autorId = 'ana'}) => Mensagem(
  id: id,
  autor: autor,
  autorId: autorId,
  conteudo: texto,
  criadaEm: DateTime.now().toUtc().toIso8601String(),
  editada: false,
  fixada: false,
  anexos: [],
);

final dela = fala('2', 'texto dela');
final minha = fala('1', 'texto meu', autor: 'Eu', autorId: 'eu');

Gif gif(String id, {String titulo = 'gato dançando'}) => Gif(
  id: id,
  titulo: titulo,
  miniatura: 'https://giphy.exemplo/$id/pequeno.gif',
  url: 'https://giphy.exemplo/$id/inteiro.gif',
  largura: 480,
  altura: 270,
  tamanho: BigInt.from(1000),
);

Figurinha figurinha(String id, {String nome = 'aceno'}) => Figurinha(
  id: id,
  nome: nome,
  url: '/uploads/$id.png',
  imagem: 'https://astra.exemplo/uploads/$id.png',
  largura: 128,
  altura: 128,
);

class Seletor {
  final gifsEnviados = <String>[];
  final figurinhasEnviadas = <String>[];
  Object? erro;
  Completer<void>? espera;

  Future<Mensagem> _responder(String id, String? respondeA) async {
    if (espera case final pendente?) await pendente.future;
    if (erro case final erro?) throw erro;
    return fala('novo-$id', 'enviada $id', autor: 'Eu', autorId: 'eu');
  }

  EnvioDoSeletor envio({bool comFigurinhas = true}) => EnvioDoSeletor(
    gifsDisponiveis: () async => true,
    listarGifs: ({termo, posicao}) async => PaginaDeGifs(
      gifs: [
        gif('g1'),
        gif('g2', titulo: 'cachorro'),
      ],
    ),
    enviarGif: (gif, respondeA) {
      gifsEnviados.add('${gif.id}|${respondeA ?? ''}');
      return _responder(gif.id, respondeA);
    },
    figurinhas: comFigurinhas
        ? FigurinhasDoSeletor(
            listar: () async => [figurinha('f1')],
            enviar: (figurinha, respondeA) {
              figurinhasEnviadas.add('${figurinha.id}|${respondeA ?? ''}');
              return _responder(figurinha.id, respondeA);
            },
          )
        : null,
  );
}

Widget coluna(
  List<Mensagem> mensagens, {
  EnvioDoSeletor? seletor,
  Future<String> Function(String mensagem, String texto)? editar,
  bool sussurro = false,
  String rascunho = '',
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
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 600,
                height: 600,
                child: ColunaDaConversa(
                  canal: 'c1',
                  nome: 'geral',
                  mensagens: Future.value(PaginaDeMensagens(mensagens: mensagens)),
                  anteriores: (cursor) => throw StateError('pediu "$cursor" sem ninguém esperar'),
                  aoVivo: const Stream.empty(),
                  tentarDeNovo: () {},
                  enviar: (texto, respondeA) => throw StateError('enviou "$texto"'),
                  meuId: 'eu',
                  editar: editar,
                  apagar: (mensagem) => throw StateError('apagou "$mensagem"'),
                  rascunho: rascunho,
                  guardarRascunho: (_) {},
                  sussurro: sussurro,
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

Finder get botaoDoSeletor => find.byWidgetPredicate((w) => w is BotaoIcone && w.rotulo == _rotuloDoBotao);

Finder celula(String rotulo) => find.byWidgetPredicate((w) => w is CelulaDeImagem && w.rotulo == rotulo);

bool botaoLigado(WidgetTester tester) => tester.widget<BotaoIcone>(botaoDoSeletor).aoToque != null;

Future<void> passar(WidgetTester tester, [int vezes = 4]) async {
  for (var i = 0; i < vezes; i++) {
    await tester.pump();
  }
}

Future<void> abrirOSeletor(WidgetTester tester) async {
  await tester.tap(botaoDoSeletor);
  await passar(tester);
}

Future<void> botaoDireito(WidgetTester tester, String texto) async {
  await tester.tapAt(tester.getCenter(find.text(texto)), buttons: kSecondaryButton);
  await tester.pump();
}

Future<void> escolher(WidgetTester tester, String rotulo) async {
  await tester.tap(find.text(rotulo));
  await tester.pump();
  await tester.pump();
  await tester.pump(Duracoes.saidaDoMenu * 2);
}

String escrito(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).controller.text;

void main() {
  setUpAll(prepararDatas);

  group('o botão do seletor na caixa', () {
    testWidgets('sem seletor a caixa não tem o botão', (tester) async {
      await tester.pumpWidget(coluna([minha, dela]));
      await tester.pump();

      expect(botaoDoSeletor, findsNothing);
    });

    testWidgets('com seletor a caixa mostra o botão', (tester) async {
      await tester.pumpWidget(coluna([minha, dela], seletor: Seletor().envio()));
      await tester.pump();

      expect(botaoDoSeletor, findsOneWidget);
      expect(botaoLigado(tester), isTrue);
    });

    testWidgets('editar uma mensagem esconde o botão, e terminar a edição o devolve', (tester) async {
      await tester.pumpWidget(
        coluna([minha, dela], seletor: Seletor().envio(), editar: (mensagem, texto) async => texto),
      );
      await tester.pump();

      await botaoDireito(tester, 'texto meu');
      await escolher(tester, 'Editar');
      await tester.pumpAndSettle();
      expect(botaoDoSeletor, findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(botaoDoSeletor, findsOneWidget);
    });
  });

  group('escolher no seletor', () {
    late Seletor seletor;

    setUp(() => seletor = Seletor());

    Future<void> montar(
      WidgetTester tester, {
      bool comFigurinhas = true,
      bool sussurro = false,
      String rascunho = '',
    }) async {
      await tester.pumpWidget(
        coluna(
          [minha, dela],
          seletor: seletor.envio(comFigurinhas: comFigurinhas),
          sussurro: sussurro,
          rascunho: rascunho,
        ),
      );
      await tester.pump();
    }

    testWidgets('o botão abre o diálogo com os destaques de GIF', (tester) async {
      await montar(tester);

      await abrirOSeletor(tester);

      expect(find.text(_rotuloDoBotao), findsOneWidget);
      expect(celula('gato dançando'), findsOneWidget);
      expect(celula('cachorro'), findsOneWidget);
    });

    testWidgets('escolher um GIF o envia na hora, fecha o diálogo e põe a mensagem na lista', (tester) async {
      await montar(tester);
      await abrirOSeletor(tester);

      await tester.tap(celula('cachorro'));
      await tester.pumpAndSettle();

      expect(seletor.gifsEnviados, ['g2|']);
      expect(find.byType(CelulaDeImagem), findsNothing);
      expect(find.text('enviada g2'), findsOneWidget);
    });

    testWidgets('responder a uma mensagem leva o id dela no envio, fecha a faixa e guarda o texto digitado', (
      tester,
    ) async {
      await montar(tester, rascunho: 'a meio');
      await botaoDireito(tester, 'texto dela');
      await escolher(tester, 'Responder');
      await tester.pumpAndSettle();
      expect(find.text('Respondendo a Ana'), findsOneWidget);

      await abrirOSeletor(tester);
      await tester.tap(celula('gato dançando'));
      await tester.pumpAndSettle();

      expect(seletor.gifsEnviados, ['g1|2']);
      expect(find.text('Respondendo a Ana'), findsNothing);
      expect(escrito(tester), 'a meio');
    });

    testWidgets('a figurinha escolhida no canal é enviada com a resposta pendente', (tester) async {
      await montar(tester);
      await botaoDireito(tester, 'texto dela');
      await escolher(tester, 'Responder');
      await tester.pumpAndSettle();

      await abrirOSeletor(tester);
      await tester.tap(find.text('Figurinhas'));
      await passar(tester);
      await tester.tap(celula('aceno'));
      await tester.pumpAndSettle();

      expect(seletor.figurinhasEnviadas, ['f1|2']);
      expect(seletor.gifsEnviados, isEmpty);
      expect(find.text('enviada f1'), findsOneWidget);
      expect(find.text('Respondendo a Ana'), findsNothing);
    });

    testWidgets('no sussurro, sem figurinhas, o diálogo só tem GIFs', (tester) async {
      await montar(tester, comFigurinhas: false, sussurro: true);

      await abrirOSeletor(tester);

      expect(find.text('Figurinhas'), findsNothing);
      expect(celula('gato dançando'), findsOneWidget);
    });

    testWidgets('Esc fecha o diálogo sem enviar e mantém a resposta pendente', (tester) async {
      await montar(tester);
      await botaoDireito(tester, 'texto dela');
      await escolher(tester, 'Responder');
      await tester.pumpAndSettle();
      await abrirOSeletor(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(CelulaDeImagem), findsNothing);
      expect(seletor.gifsEnviados, isEmpty);
      expect(find.text('Respondendo a Ana'), findsOneWidget);
    });

    testWidgets('falha no envio mostra o erro e mantém a resposta e o texto para tentar de novo', (tester) async {
      seletor.erro = ErroDeAcesso.semConexao;
      await montar(tester, rascunho: 'a meio');
      await botaoDireito(tester, 'texto dela');
      await escolher(tester, 'Responder');
      await tester.pumpAndSettle();

      await abrirOSeletor(tester);
      await tester.tap(celula('gato dançando'));
      await tester.pumpAndSettle();

      expect(find.text(mensagemDaFalhaNoEnvio(textosPt, ErroDeAcesso.semConexao)), findsOneWidget);
      expect(find.text('Respondendo a Ana'), findsOneWidget);
      expect(escrito(tester), 'a meio');
      expect(botaoLigado(tester), isTrue);
    });

    testWidgets('enquanto o GIF segue para o servidor o botão fica desligado, e depois volta', (tester) async {
      seletor.espera = Completer<void>();
      await montar(tester);
      await abrirOSeletor(tester);

      await tester.tap(celula('gato dançando'));
      await passar(tester);
      expect(botaoLigado(tester), isFalse);

      seletor.espera!.complete();
      await tester.pumpAndSettle();

      expect(botaoLigado(tester), isTrue);
      expect(find.text('enviada g1'), findsOneWidget);
    });

    testWidgets('um erro limpo some quando o seletor envia com sucesso depois', (tester) async {
      seletor.erro = ErroDeAcesso.semConexao;
      await montar(tester);
      await abrirOSeletor(tester);
      await tester.tap(celula('gato dançando'));
      await tester.pumpAndSettle();
      expect(find.text(mensagemDaFalhaNoEnvio(textosPt, ErroDeAcesso.semConexao)), findsOneWidget);

      seletor.erro = null;
      await abrirOSeletor(tester);
      await tester.tap(celula('gato dançando'));
      await tester.pumpAndSettle();

      expect(find.text(mensagemDaFalhaNoEnvio(textosPt, ErroDeAcesso.semConexao)), findsNothing);
      expect(find.text('enviada g1'), findsOneWidget);
    });
  });
}
