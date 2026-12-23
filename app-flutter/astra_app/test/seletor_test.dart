import 'dart:async';

import 'package:astra_app/api_do_seletor.dart';
import 'package:astra_app/falha.dart' show Falha;
import 'package:astra_app/seletor/controle_de_gifs.dart';
import 'package:astra_app/seletor/dialogo_do_seletor.dart';
import 'package:astra_app/seletor/grade_do_seletor.dart' show GradeDoSeletor;
import 'package:astra_app/src/rust/api/figurinhas.dart' show Figurinha;
import 'package:astra_app/src/rust/api/gifs.dart' show Gif, PaginaDeGifs;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart' show Botao, CelulaDeImagem, Espacos, Medidas, ProvedorDeImagens, Segmentos;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/imagens_de_teste.dart';
import 'apoio/textos_de_teste.dart';

const _espera = Duration(milliseconds: 300);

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

PaginaDeGifs pagina(List<Gif> gifs, {String? proxima}) => PaginaDeGifs(gifs: gifs, proxima: proxima);

Mensagem enviada(String id) => Mensagem(
  id: id,
  autor: 'Eu',
  autorId: 'eu',
  conteudo: '',
  criadaEm: '2026-12-23T10:00:00Z',
  editada: false,
  fixada: false,
  anexos: [],
);

class Gifs {
  final consultas = <String>[];
  Future<PaginaDeGifs> Function(String? termo, String? posicao) resposta = (_, _) async => pagina([]);

  Future<PaginaDeGifs> listar({String? termo, String? posicao}) {
    consultas.add('${termo ?? ''}|${posicao ?? ''}');
    return resposta(termo, posicao);
  }
}

class Envios {
  final gifs = <String>[];
  final figurinhas = <String>[];
  Object? erro;
}

EnvioDoSeletor envioDe(
  Gifs gifs, {
  Envios? envios,
  Future<bool> Function()? disponivel,
  Future<List<Figurinha>> Function()? figurinhas,
}) {
  final registro = envios ?? Envios();
  return EnvioDoSeletor(
    gifsDisponiveis: disponivel ?? () async => true,
    listarGifs: gifs.listar,
    enviarGif: (gif, respondeA) async {
      registro.gifs.add('${gif.id}|${respondeA ?? ''}');
      if (registro.erro case final erro?) throw erro;
      return enviada('m-${gif.id}');
    },
    figurinhas: figurinhas == null
        ? null
        : FigurinhasDoSeletor(
            listar: figurinhas,
            enviar: (figurinha, respondeA) async {
              registro.figurinhas.add('${figurinha.id}|${respondeA ?? ''}');
              if (registro.erro case final erro?) throw erro;
              return enviada('m-${figurinha.id}');
            },
          ),
  );
}

void main() {
  group('controle dos GIFs', () {
    late Gifs gifs;

    setUp(() => gifs = Gifs());

    testWidgets('nasce carregando e já pede os destaques, sem esperar a pausa', (tester) async {
      final pendente = Completer<PaginaDeGifs>();
      gifs.resposta = (_, _) => pendente.future;
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);

      expect(controle.etapa, EtapaDosGifs.carregando);
      expect(gifs.consultas, ['|']);
    });

    testWidgets('com a resposta vira prontos e guarda se há mais páginas', (tester) async {
      gifs.resposta = (_, _) async => pagina([gif('a'), gif('b')], proxima: '24');
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();

      expect(controle.etapa, EtapaDosGifs.prontos);
      expect(controle.gifs.map((g) => g.id), ['a', 'b']);
      expect(controle.temMais, isTrue);
    });

    testWidgets('página vazia vira vazios e esquece a próxima posição', (tester) async {
      gifs.resposta = (_, _) async => pagina([], proxima: '24');
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();

      expect(controle.etapa, EtapaDosGifs.vazios);
      expect(controle.temMais, isFalse);
    });

    testWidgets('sem proxima não há mais páginas', (tester) async {
      gifs.resposta = (_, _) async => pagina([gif('a')]);
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();

      expect(controle.temMais, isFalse);
    });

    testWidgets('falha guarda o erro e esvazia a lista', (tester) async {
      gifs.resposta = (_, _) => Future.error(ErroDeAcesso.semConexao);
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();

      expect(controle.etapa, EtapaDosGifs.falha);
      expect(controle.erro, ErroDeAcesso.semConexao);
      expect(controle.gifs, isEmpty);
      expect(controle.temMais, isFalse);
    });

    testWidgets('falha na primeira chamada feita de forma síncrona também vira falha', (tester) async {
      gifs.resposta = (_, _) => throw StateError('quebrou');
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();

      expect(controle.etapa, EtapaDosGifs.falha);
    });

    testWidgets('digitar espera a pausa e busca só o último termo, aparado', (tester) async {
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      gifs.consultas.clear();

      controle
        ..mudar('ga')
        ..mudar('  gato ');
      await tester.pump(_espera - const Duration(milliseconds: 1));
      expect(gifs.consultas, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(gifs.consultas, ['gato|']);
    });

    testWidgets('voltar a um texto vazio pede os destaques de novo, sem termo', (tester) async {
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      controle.mudar('gato');
      await tester.pump(_espera);
      gifs.consultas.clear();

      controle.mudar('   ');
      await tester.pump(_espera);

      expect(gifs.consultas, ['|']);
    });

    testWidgets('mudar para o mesmo termo, só com espaços, não busca de novo', (tester) async {
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      controle.mudar('gato');
      await tester.pump(_espera);
      gifs.consultas.clear();

      controle.mudar(' gato ');
      await tester.pump(_espera * 2);

      expect(gifs.consultas, isEmpty);
      expect(controle.etapa, isNot(EtapaDosGifs.carregando));
    });

    testWidgets('termo acima de 100 caracteres é ignorado e o de 100 busca', (tester) async {
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      gifs.consultas.clear();

      controle.mudar('a' * (termoMaximoDosGifs + 1));
      await tester.pump(_espera);
      expect(gifs.consultas, isEmpty);

      controle.mudar('a' * termoMaximoDosGifs);
      await tester.pump(_espera);
      expect(gifs.consultas, ['${'a' * termoMaximoDosGifs}|']);
    });

    testWidgets('resposta de uma busca antiga não passa por cima da nova', (tester) async {
      final antiga = Completer<PaginaDeGifs>();
      final nova = Completer<PaginaDeGifs>();
      gifs.resposta = (termo, _) => switch (termo) {
        'velho' => antiga.future,
        'novo' => nova.future,
        _ => Future.value(pagina([])),
      };
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();

      controle.mudar('velho');
      await tester.pump(_espera);
      controle.mudar('novo');
      await tester.pump(_espera);
      nova.complete(pagina([gif('n')]));
      await tester.pump();
      antiga.complete(pagina([gif('v')]));
      await tester.pump();

      expect(controle.gifs.map((g) => g.id), ['n']);
      expect(controle.termo, 'novo');
    });

    testWidgets('recarregar depois de uma falha pede de novo na hora', (tester) async {
      gifs.resposta = (_, _) => Future.error(ErroDeAcesso.servidor);
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      gifs.resposta = (_, _) async => pagina([gif('a')]);

      controle.recarregar();
      expect(controle.etapa, EtapaDosGifs.carregando);
      await tester.pump();

      expect(controle.etapa, EtapaDosGifs.prontos);
    });

    testWidgets('mais pede a posição guardada com o termo atual e acrescenta sem repetir', (tester) async {
      gifs.resposta = (termo, posicao) async =>
          posicao == null ? pagina([gif('a'), gif('b')], proxima: '2') : pagina([gif('b'), gif('c')], proxima: '4');
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      controle.mudar('gato');
      await tester.pump(_espera);
      await tester.pump();
      gifs.consultas.clear();

      await controle.mais();

      expect(gifs.consultas, ['gato|2']);
      expect(controle.gifs.map((g) => g.id), ['a', 'b', 'c']);
      expect(controle.temMais, isTrue);
      expect(controle.buscandoMais, isFalse);
    });

    testWidgets('mais com página vazia encerra a lista', (tester) async {
      gifs.resposta = (_, posicao) async =>
          posicao == null ? pagina([gif('a')], proxima: '1') : pagina([], proxima: '2');
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();

      await controle.mais();

      expect(controle.temMais, isFalse);
      expect(controle.gifs.map((g) => g.id), ['a']);
    });

    testWidgets('mais marca que está buscando e ignora o segundo pedido', (tester) async {
      final pendente = Completer<PaginaDeGifs>();
      gifs.resposta = (_, posicao) =>
          posicao == null ? Future.value(pagina([gif('a')], proxima: '1')) : pendente.future;
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      gifs.consultas.clear();

      final primeiro = controle.mais();
      await controle.mais();
      expect(controle.buscandoMais, isTrue);
      expect(gifs.consultas, ['|1']);

      pendente.complete(pagina([gif('b')]));
      await primeiro;
      expect(controle.buscandoMais, isFalse);
    });

    testWidgets('mais sem próxima página ou fora do estado pronto não pede nada', (tester) async {
      gifs.resposta = (_, _) async => pagina([gif('a')]);
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      gifs.consultas.clear();

      await controle.mais();

      expect(gifs.consultas, isEmpty);
    });

    testWidgets('mais que falha mantém a lista, marca a falha e tenta de novo', (tester) async {
      var falhar = true;
      gifs.resposta = (_, posicao) async {
        if (posicao == null) return pagina([gif('a')], proxima: '1');
        if (falhar) throw ErroDeAcesso.semConexao;
        return pagina([gif('b')]);
      };
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();

      await controle.mais();
      expect(controle.falhouMais, isTrue);
      expect(controle.erro, ErroDeAcesso.semConexao);
      expect(controle.gifs.map((g) => g.id), ['a']);
      expect(controle.temMais, isTrue);
      expect(controle.buscandoMais, isFalse);
      expect(controle.etapa, EtapaDosGifs.prontos);

      falhar = false;
      await controle.mais();
      expect(controle.falhouMais, isFalse);
      expect(controle.gifs.map((g) => g.id), ['a', 'b']);
    });

    testWidgets('mais que chega depois de uma busca nova é descartado', (tester) async {
      final tardia = Completer<PaginaDeGifs>();
      gifs.resposta = (termo, posicao) {
        if (posicao != null) return tardia.future;
        return Future.value(pagina([gif(termo ?? 'destaque')], proxima: '1'));
      };
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();

      final antigo = controle.mais();
      controle.mudar('novo');
      await tester.pump(_espera);
      await tester.pump();
      tardia.complete(pagina([gif('velho')]));
      await antigo;

      expect(controle.gifs.map((g) => g.id), ['novo']);
      expect(controle.buscandoMais, isFalse);
    });

    testWidgets('descartar o controle cancela a pausa e ignora a resposta que chega depois', (tester) async {
      final pendente = Completer<PaginaDeGifs>();
      gifs.resposta = (_, _) => pendente.future;
      final controle = ControleDeGifs(gifs.listar)..mudar('gato');
      controle.dispose();

      pendente.complete(pagina([gif('a')]));
      await tester.pump(_espera * 2);

      expect(gifs.consultas, ['|']);
    });

    testWidgets('mudar o termo limpa a falha do mais que ficou pendurada', (tester) async {
      gifs.resposta = (_, posicao) async {
        if (posicao == null) return pagina([gif('a')], proxima: '1');
        throw ErroDeAcesso.semConexao;
      };
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      await controle.mais();
      expect(controle.falhouMais, isTrue);

      controle.mudar('novo');

      expect(controle.falhouMais, isFalse);
      expect(controle.etapa, EtapaDosGifs.carregando);
    });

    testWidgets('falha que chega depois de uma busca nova é descartada', (tester) async {
      final lenta = Completer<PaginaDeGifs>();
      gifs.resposta = (termo, _) => termo == null ? lenta.future : Future.value(pagina([gif('novo')]));
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      controle.mudar('gato');
      await tester.pump(_espera);
      await tester.pump();
      expect(controle.gifs.map((g) => g.id), ['novo']);

      lenta.completeError(ErroDeAcesso.semConexao);
      await tester.pump();

      expect(controle.etapa, EtapaDosGifs.prontos);
      expect(controle.erro, isNull);
      expect(controle.gifs.map((g) => g.id), ['novo']);
    });

    testWidgets('uma busca que falha esquece a próxima página', (tester) async {
      gifs.resposta = (termo, _) async {
        if (termo == 'quebra') throw ErroDeAcesso.semConexao;
        return pagina([gif('a')], proxima: '1');
      };
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      expect(controle.temMais, isTrue);

      controle.mudar('quebra');
      await tester.pump(_espera);
      await tester.pump();

      expect(controle.etapa, EtapaDosGifs.falha);
      expect(controle.temMais, isFalse);
    });

    testWidgets('mais não pede nada enquanto a busca nova ainda carrega', (tester) async {
      gifs.resposta = (_, _) async => pagina([gif('a')], proxima: '1');
      final controle = ControleDeGifs(gifs.listar);
      addTearDown(controle.dispose);
      await tester.pump();
      controle.mudar('novo');
      gifs.consultas.clear();

      await controle.mais();

      expect(gifs.consultas, isEmpty);
    });

    testWidgets('descartar o controle na primeira leitura ignora a resposta que chega depois', (tester) async {
      final pendente = Completer<PaginaDeGifs>();
      gifs.resposta = (_, _) => pendente.future;
      ControleDeGifs(gifs.listar).dispose();

      pendente.complete(pagina([gif('a')]));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  group('diálogo do seletor', () {
    late BuildContext contexto;
    late Gifs gifs;
    late Envios envios;
    EnvioEscolhido? escolhido;
    var fechou = false;
    late List<Figurinha> lista;

    setUpAll(prepararDatas);

    setUp(() {
      gifs = Gifs()..resposta = (_, _) async => pagina([gif('a'), gif('b'), gif('c'), gif('d')], proxima: '4');
      envios = Envios();
      lista = [figurinha('f1'), figurinha('f2', nome: 'joinha')];
    });

    Future<void> abrir(
      WidgetTester tester, {
      Future<bool> Function()? disponivel,
      Future<List<Figurinha>> Function()? figurinhas,
      bool comFigurinhas = true,
      ImagensDeTeste? imagens,
    }) async {
      Widget conteudo = Overlay.wrap(
        child: Builder(
          builder: (context) {
            contexto = context;
            return const SizedBox();
          },
        ),
      );
      if (imagens != null) conteudo = ProvedorDeImagens(fabrica: imagens.fabrica, child: conteudo);
      await tester.pumpWidget(
        comTextos(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(size: Size(800, 700), disableAnimations: true),
              child: Shortcuts(
                shortcuts: WidgetsApp.defaultShortcuts,
                child: Actions(actions: WidgetsApp.defaultActions, child: conteudo),
              ),
            ),
          ),
        ),
      );
      escolhido = null;
      fechou = false;
      unawaited(
        abrirSeletor(
          contexto,
          envio: envioDe(
            gifs,
            envios: envios,
            disponivel: disponivel,
            figurinhas: comFigurinhas ? (figurinhas ?? () async => lista) : null,
          ),
        ).then((valor) {
          escolhido = valor;
          fechou = true;
        }),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
    }

    Finder celula(String rotulo) => find.byWidgetPredicate((w) => w is CelulaDeImagem && w.rotulo == rotulo);

    testWidgets('abre com o título, as duas abas, o campo de GIFs focado e os destaques', (tester) async {
      await abrir(tester);

      expect(find.text('GIF e figurinhas'), findsOneWidget);
      expect(find.byType(Segmentos<AbaDoSeletor>), findsOneWidget);
      expect(find.text('Figurinhas'), findsOneWidget);
      expect(find.text('Buscar GIFs'), findsOneWidget);
      expect(find.byType(CelulaDeImagem), findsNWidgets(4));
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      expect(gifs.consultas, ['|']);
    });

    testWidgets('a grade tem três colunas', (tester) async {
      await abrir(tester);

      final topos = [for (var i = 0; i < 4; i++) tester.getTopLeft(find.byType(CelulaDeImagem).at(i))];
      expect(topos[0].dy, topos[1].dy);
      expect(topos[1].dy, topos[2].dy);
      expect(topos[3].dy, greaterThan(topos[0].dy));
      expect(topos[3].dx, topos[0].dx);
      expect(Medidas.colunasDoSeletor, 3);
    });

    testWidgets('enquanto confere se os GIFs existem mostra o carregando', (tester) async {
      final pendente = Completer<bool>();
      await abrir(tester, disponivel: () => pendente.future);

      expect(find.text('Carregando…'), findsOneWidget);
      expect(find.byType(Segmentos<AbaDoSeletor>), findsNothing);

      pendente.complete(true);
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(find.byType(CelulaDeImagem), findsNWidgets(4));
    });

    testWidgets('sem GIFs disponíveis só sobram as figurinhas, sem abas, e o foco vai à primeira', (tester) async {
      await abrir(tester, disponivel: () async => false);

      expect(find.byType(Segmentos<AbaDoSeletor>), findsNothing);
      expect(find.byType(EditableText), findsNothing);
      expect(gifs.consultas, isEmpty);
      expect(find.byType(CelulaDeImagem), findsNWidgets(2));
      await tester.pump();
      expect(Focus.of(tester.element(celula('aceno'))).hasFocus, isTrue);
    });

    testWidgets('falha ao conferir os GIFs conta como indisponível', (tester) async {
      await abrir(tester, disponivel: () => Future.error(ErroDeAcesso.semConexao));

      expect(find.byType(Segmentos<AbaDoSeletor>), findsNothing);
      expect(find.byType(CelulaDeImagem), findsNWidgets(2));
    });

    testWidgets('sem figurinhas (sussurro) só há GIFs, sem abas', (tester) async {
      await abrir(tester, comFigurinhas: false);

      expect(find.byType(Segmentos<AbaDoSeletor>), findsNothing);
      expect(find.text('Buscar GIFs'), findsOneWidget);
      expect(find.byType(CelulaDeImagem), findsNWidgets(4));
    });

    testWidgets('sem GIFs e sem figurinhas avisa que não está disponível', (tester) async {
      await abrir(tester, disponivel: () async => false, comFigurinhas: false);

      expect(find.text(textosPt.seletorIndisponivel), findsOneWidget);
      expect(find.byType(CelulaDeImagem), findsNothing);
    });

    testWidgets('trocar de aba mostra as figurinhas e voltar mantém o termo e a lista', (tester) async {
      await abrir(tester);
      await tester.enterText(find.byType(EditableText), 'gato');
      await tester.pump(_espera);
      await tester.pump();
      expect(gifs.consultas, ['|', 'gato|']);

      await tester.tap(find.text('Figurinhas'));
      await tester.pump();
      expect(find.text('Buscar GIFs'), findsNothing);
      expect(celula('aceno'), findsOneWidget);
      expect(celula('joinha'), findsOneWidget);
      expect(celula('gato dançando'), findsNothing);

      await tester.tap(find.text('GIF'));
      await tester.pump();
      expect(find.text('Buscar GIFs'), findsOneWidget);
      expect(find.text('gato'), findsOneWidget);
      expect(celula('gato dançando'), findsNWidgets(4));
      expect(gifs.consultas, ['|', 'gato|']);
    });

    testWidgets('tocar num GIF fecha o seletor e devolve um envio que leva o GIF e a resposta', (tester) async {
      await abrir(tester);

      await tester.tap(find.byType(CelulaDeImagem).at(1));
      await tester.pump();
      expect(fechou, isTrue);
      final enviada = await escolhido!('m0');

      expect(envios.gifs, ['b|m0']);
      expect(enviada.id, 'm-b');
      expect(find.text('GIF e figurinhas'), findsNothing);
    });

    testWidgets('tocar numa figurinha devolve um envio da figurinha, sem resposta', (tester) async {
      await abrir(tester);
      await tester.tap(find.text('Figurinhas'));
      await tester.pump();

      await tester.tap(celula('joinha'));
      await tester.pump();
      expect(fechou, isTrue);
      await escolhido!(null);

      expect(envios.figurinhas, ['f2|']);
      expect(envios.gifs, isEmpty);
    });

    testWidgets('Enter na célula focada escolhe o GIF', (tester) async {
      await abrir(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(fechou, isTrue);
      await escolhido!(null);
      expect(envios.gifs.length, 1);
    });

    testWidgets('cada célula leva o título ou o nome como rótulo', (tester) async {
      final semantica = tester.ensureSemantics();
      gifs.resposta = (_, _) async => pagina([gif('a', titulo: 'cachorro correndo')]);
      await abrir(tester);

      expect(find.bySemanticsLabel('cachorro correndo'), findsOneWidget);

      await tester.tap(find.text('Figurinhas'));
      await tester.pump();
      expect(find.bySemanticsLabel('aceno'), findsOneWidget);
      expect(find.bySemanticsLabel('joinha'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('a prévia do GIF usa a miniatura e a da figurinha usa a imagem resolvida', (tester) async {
      final imagens = await prepararImagens(tester);
      await abrir(tester, imagens: imagens);
      await tester.pump();

      expect(imagens.pedidos.toSet(), {
        'https://giphy.exemplo/a/pequeno.gif',
        'https://giphy.exemplo/b/pequeno.gif',
        'https://giphy.exemplo/c/pequeno.gif',
        'https://giphy.exemplo/d/pequeno.gif',
        'https://astra.exemplo/uploads/f1.png',
        'https://astra.exemplo/uploads/f2.png',
      });
    });

    testWidgets('Mostrar mais pede a próxima página e acrescenta os GIFs novos', (tester) async {
      gifs.resposta = (_, posicao) async =>
          posicao == null ? pagina([gif('a'), gif('b')], proxima: '2') : pagina([gif('c'), gif('d')]);
      await abrir(tester);
      expect(find.byType(CelulaDeImagem), findsNWidgets(2));

      await tester.tap(find.text('Mostrar mais'));
      await tester.pump();
      await tester.pump();

      expect(gifs.consultas, ['|', '|2']);
      expect(find.byType(CelulaDeImagem), findsNWidgets(4));
      expect(find.text('Mostrar mais'), findsNothing);
    });

    testWidgets('enquanto busca mais o botão vira Carregando e não responde', (tester) async {
      final pendente = Completer<PaginaDeGifs>();
      gifs.resposta = (_, posicao) =>
          posicao == null ? Future.value(pagina([gif('a')], proxima: '1')) : pendente.future;
      await abrir(tester);

      await tester.tap(find.text('Mostrar mais'));
      await tester.pump();

      final botao = tester.widget<Botao>(find.widgetWithText(Botao, 'Carregando…'));
      expect(botao.aoToque, isNull);
      expect(find.text('Mostrar mais'), findsNothing);
      pendente.complete(pagina([]));
      await tester.pump();
    });

    testWidgets('falha ao buscar mais mostra o aviso e tentar de novo funciona', (tester) async {
      var falhar = true;
      gifs.resposta = (_, posicao) async {
        if (posicao == null) return pagina([gif('a')], proxima: '1');
        if (falhar) throw ErroDeAcesso.semConexao;
        return pagina([gif('b')]);
      };
      await abrir(tester);

      await tester.tap(find.text('Mostrar mais'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(Falha), findsOneWidget);
      expect(find.byType(CelulaDeImagem), findsOneWidget);

      falhar = false;
      await tester.tap(find.text(textosPt.falhaTentarDeNovo));
      await tester.pump();
      await tester.pump();
      expect(find.byType(Falha), findsNothing);
      expect(find.byType(CelulaDeImagem), findsNWidgets(2));
    });

    testWidgets('lista de GIFs vazia sem termo diz que não há destaques', (tester) async {
      gifs.resposta = (_, _) async => pagina([]);
      await abrir(tester);

      expect(find.text(textosPt.seletorGifsSemDestaques), findsOneWidget);
      expect(find.text('Mostrar mais'), findsNothing);
    });

    testWidgets('busca sem resultado cita o termo', (tester) async {
      gifs.resposta = (termo, _) async => termo == null ? pagina([gif('a')]) : pagina([]);
      await abrir(tester);

      await tester.enterText(find.byType(EditableText), 'zzz');
      await tester.pump(_espera);
      await tester.pump();

      expect(find.text(textosPt.seletorGifsVazio('zzz')), findsOneWidget);
    });

    testWidgets('falha da busca mostra o aviso e Tentar de novo pede outra vez', (tester) async {
      var falhar = true;
      gifs.resposta = (_, _) async {
        if (falhar) throw ErroDeAcesso.semConexao;
        return pagina([gif('a')]);
      };
      await abrir(tester);
      expect(find.byType(Falha), findsOneWidget);

      falhar = false;
      await tester.tap(find.text(textosPt.falhaTentarDeNovo));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.byType(Falha), findsNothing);
      expect(find.byType(CelulaDeImagem), findsOneWidget);
    });

    testWidgets('perto do limite o campo mostra quantos caracteres restam', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester);

      await tester.enterText(find.byType(EditableText), 'a' * 95);
      await tester.pump();

      expect(find.bySemanticsLabel(RegExp(textosPt.configuracoesPerfilRestam(5))), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('figurinhas: carregando, depois a grade', (tester) async {
      final pendente = Completer<List<Figurinha>>();
      await abrir(tester, disponivel: () async => false, figurinhas: () => pendente.future);
      expect(find.text('Carregando…'), findsOneWidget);

      pendente.complete(lista);
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(find.byType(CelulaDeImagem), findsNWidgets(2));
    });

    testWidgets('figurinhas: constelação sem nenhuma diz que está vazia', (tester) async {
      await abrir(tester, disponivel: () async => false, figurinhas: () async => []);

      expect(find.text(textosPt.seletorSemFigurinhas), findsOneWidget);
    });

    testWidgets('figurinhas: falha mostra o aviso e Tentar de novo lê outra vez', (tester) async {
      var leituras = 0;
      await abrir(
        tester,
        disponivel: () async => false,
        figurinhas: () async {
          leituras++;
          if (leituras == 1) throw ErroDeAcesso.semConexao;
          return lista;
        },
      );
      expect(find.byType(Falha), findsOneWidget);

      await tester.tap(find.text(textosPt.falhaTentarDeNovo));
      await tester.pump();
      await tester.pump();

      expect(leituras, 2);
      expect(find.byType(CelulaDeImagem), findsNWidgets(2));
    });

    testWidgets('o painel usa a largura média do catálogo', (tester) async {
      await abrir(tester);

      expect(
        tester.getSize(find.byType(CorpoDoSeletor)).width,
        Medidas.larguraDoDialogoMedio - 2 * Espacos.respiroDoDialogo,
      );
    });

    testWidgets('a grade para na altura máxima e rola por dentro', (tester) async {
      gifs.resposta = (_, _) async => pagina([for (var i = 0; i < 30; i++) gif('g$i')]);
      await abrir(tester);

      expect(tester.getSize(find.byType(GradeDoSeletor)).height, Medidas.alturaDaGradeDoSeletor);
    });

    testWidgets('o GIF preenche a célula e a figurinha cabe inteira nela', (tester) async {
      final imagens = await prepararImagens(tester);
      await abrir(tester, imagens: imagens);
      await tester.pump();
      BoxFit ajusteDe(String rotulo) =>
          tester.widget<RawImage>(find.descendant(of: celula(rotulo), matching: find.byType(RawImage)).first).fit!;

      expect(ajusteDe('gato dançando'), BoxFit.cover);
      await tester.tap(find.text('Figurinhas'));
      await tester.pump();
      expect(ajusteDe('aceno'), BoxFit.contain);
    });

    testWidgets('o estado da lista de GIFs é uma região viva para o leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      gifs.resposta = (_, _) async => pagina([]);
      await abrir(tester);

      final no = tester.getSemantics(find.text(textosPt.seletorGifsSemDestaques));

      expect(no.flagsCollection.isLiveRegion, isTrue);
      semantica.dispose();
    });

    testWidgets('Esc fecha o seletor sem escolher nada', (tester) async {
      await abrir(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump();

      expect(fechou, isTrue);
      expect(escolhido, isNull);
    });
  });
}
