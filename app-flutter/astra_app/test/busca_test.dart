import 'dart:async';

import 'package:astra_app/api_de_busca.dart';
import 'package:astra_app/busca/controle_da_busca.dart';
import 'package:astra_app/busca/dialogo_da_busca.dart';
import 'package:astra_app/busca/trecho_do_achado.dart';
import 'package:astra_app/falha.dart' show Falha;
import 'package:astra_app/src/rust/api/busca.dart' show ResultadoDeBusca;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart' show AvatarDeInicial, Botao, ItemDeLista, ProvedorDeImagens;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/imagens_de_teste.dart';
import 'apoio/textos_de_teste.dart';

const _espera = Duration(milliseconds: 300);

ResultadoDeBusca achado(
  String id, {
  String autor = 'Ana Souza',
  String conteudo = 'bom dia, café na mesa',
  String canal = 'geral',
  String constelacao = 'órbita',
  String? avatar,
}) => ResultadoDeBusca(
  mensagem: id,
  canal: 'ch-$canal',
  nomeDoCanal: canal,
  constelacao: 'c-$constelacao',
  nomeDaConstelacao: constelacao,
  autor: autor,
  avatar: avatar,
  conteudo: conteudo,
  criadaEm: '2026-12-20T14:30:00Z',
);

class Chamadas {
  final termos = <String>[];
  final pendentes = <Completer<List<ResultadoDeBusca>>>[];
  List<ResultadoDeBusca>? resposta;
  Object? erro;

  Future<List<ResultadoDeBusca>> buscar({required String termo}) {
    termos.add(termo);
    if (erro case final erro?) return Future.error(erro);
    if (resposta case final pronta?) return Future.value(pronta);
    final pendente = Completer<List<ResultadoDeBusca>>();
    pendentes.add(pendente);
    return pendente.future;
  }
}

void main() {
  group('trecho do achado', () {
    test('sem o termo devolve o texto inteiro, sem destaque', () {
      expect(partesDoTrecho('bom dia', 'noite'), [(texto: 'bom dia', destaque: false)]);
    });

    test('termo vazio devolve só o texto', () {
      expect(partesDoTrecho('bom dia', ''), [(texto: 'bom dia', destaque: false)]);
    });

    test('destaca o termo ignorando maiúsculas e mantendo a grafia do texto', () {
      expect(partesDoTrecho('Olá MUNDO bonito', 'mundo'), [
        (texto: 'Olá ', destaque: false),
        (texto: 'MUNDO', destaque: true),
        (texto: ' bonito', destaque: false),
      ]);
    });

    test('ignora maiúsculas também em letras acentuadas', () {
      expect(partesDoTrecho('CAFÉ quente', 'café'), [
        (texto: 'CAFÉ', destaque: true),
        (texto: ' quente', destaque: false),
      ]);
    });

    test('termo no fim do texto não deixa uma parte vazia depois dele', () {
      expect(partesDoTrecho('bom dia', 'dia'), [
        (texto: 'bom ', destaque: false),
        (texto: 'dia', destaque: true),
      ]);
    });

    test('destaca cada ocorrência', () {
      expect(partesDoTrecho('ab ab', 'ab').where((parte) => parte.destaque), hasLength(2));
    });

    test('caracteres de expressão regular valem como texto', () {
      expect(partesDoTrecho('axb e a.b', 'a.b').where((parte) => parte.destaque).map((parte) => parte.texto), [
        'a.b',
      ]);
    });

    test('junta quebras de linha e espaços repetidos', () {
      expect(partesDoTrecho('bom\n\n  dia', 'dia').map((parte) => parte.texto).join(), 'bom dia');
    });

    test('corta o começo com reticências quando o termo está longe', () {
      final partes = partesDoTrecho('${'início ' * 20}achado fim', 'achado');
      expect(partes.first, (texto: '…', destaque: false));
      expect(partes.map((parte) => parte.texto).join().length, lessThan(60));
      expect(partes.where((parte) => parte.destaque).single.texto, 'achado');
    });

    test('não parte um par substituto ao cortar o começo', () {
      final partes = partesDoTrecho('aaa😀${'b' * 23}termo', 'termo');
      expect(partes.map((parte) => parte.texto).join(), '…${'b' * 23}termo');
    });
  });

  group('controle da busca', () {
    testWidgets('texto curto fica ocioso e não chama a API', (tester) async {
      final chamadas = Chamadas();
      final controle = ControleDaBusca(chamadas.buscar)..mudar('a');
      await tester.pump(const Duration(seconds: 1));
      expect(controle.etapa, EtapaDaBusca.ociosa);
      expect(chamadas.termos, isEmpty);
      controle.dispose();
    });

    testWidgets('texto com mais de 100 caracteres fica longo e não chama a API', (tester) async {
      final chamadas = Chamadas();
      final controle = ControleDaBusca(chamadas.buscar)..mudar('a' * 101);
      await tester.pump(const Duration(seconds: 1));
      expect(controle.etapa, EtapaDaBusca.longa);
      expect(chamadas.termos, isEmpty);
      controle.dispose();
    });

    testWidgets('texto de exatamente 100 caracteres ainda busca', (tester) async {
      final chamadas = Chamadas()..resposta = const [];
      final controle = ControleDaBusca(chamadas.buscar)..mudar('a' * 100);
      await tester.pump(_espera);
      expect(chamadas.termos, ['a' * 100]);
      expect(controle.etapa, EtapaDaBusca.vazia);
      controle.dispose();
    });

    testWidgets('texto de exatamente 2 caracteres já busca', (tester) async {
      final chamadas = Chamadas()..resposta = const [];
      final controle = ControleDaBusca(chamadas.buscar)..mudar('ab');
      await tester.pump(_espera);
      expect(chamadas.termos, ['ab']);
      controle.dispose();
    });

    testWidgets('apagar o texto depois de achar limpa a lista', (tester) async {
      final chamadas = Chamadas()..resposta = [achado('m1')];
      final controle = ControleDaBusca(chamadas.buscar)..mudar('café');
      await tester.pump(_espera);
      expect(controle.achados, isNotEmpty);
      controle.mudar('c');
      expect(controle.etapa, EtapaDaBusca.ociosa);
      expect(controle.achados, isEmpty);
      controle.dispose();
    });

    testWidgets('espera a pausa na digitação e busca o último texto aparado', (tester) async {
      final chamadas = Chamadas()..resposta = [achado('m1')];
      final controle = ControleDaBusca(chamadas.buscar)..mudar('ca');
      await tester.pump(_espera - const Duration(milliseconds: 1));
      controle.mudar('  café ');
      await tester.pump(_espera - const Duration(milliseconds: 1));
      expect(chamadas.termos, isEmpty);
      expect(controle.etapa, EtapaDaBusca.buscando);
      await tester.pump(const Duration(milliseconds: 1));
      expect(chamadas.termos, ['café']);
      expect(controle.etapa, EtapaDaBusca.achados);
      expect(controle.achados.single.mensagem, 'm1');
      expect(controle.termo, 'café');
      controle.dispose();
    });

    testWidgets('resposta de busca antiga não passa por cima da nova', (tester) async {
      final chamadas = Chamadas();
      final controle = ControleDaBusca(chamadas.buscar)..mudar('ab');
      await tester.pump(_espera);
      controle.mudar('abc');
      await tester.pump(_espera);
      expect(chamadas.termos, ['ab', 'abc']);
      chamadas.pendentes[1].complete([achado('novo')]);
      await tester.pump();
      chamadas.pendentes[0].complete([achado('velho')]);
      await tester.pump();
      expect(controle.achados.single.mensagem, 'novo');
      expect(controle.termo, 'abc');
      controle.dispose();
    });

    testWidgets('apagar o texto descarta a resposta que ainda vinha', (tester) async {
      final chamadas = Chamadas();
      final controle = ControleDaBusca(chamadas.buscar)..mudar('ab');
      await tester.pump(_espera);
      controle.mudar('');
      chamadas.pendentes.single.complete([achado('m1')]);
      await tester.pump();
      expect(controle.etapa, EtapaDaBusca.ociosa);
      expect(controle.achados, isEmpty);
      controle.dispose();
    });

    testWidgets('erro de uma busca antiga não derruba a nova', (tester) async {
      final chamadas = Chamadas();
      final controle = ControleDaBusca(chamadas.buscar)..mudar('ab');
      await tester.pump(_espera);
      controle.mudar('abc');
      await tester.pump(_espera);
      chamadas.pendentes[1].complete([achado('novo')]);
      await tester.pump();
      chamadas.pendentes[0].completeError(ErroDeAcesso.servidor);
      await tester.pump();
      expect(controle.etapa, EtapaDaBusca.achados);
      expect(controle.erro, isNull);
      controle.dispose();
    });

    testWidgets('lista vazia vira etapa vazia', (tester) async {
      final chamadas = Chamadas()..resposta = const [];
      final controle = ControleDaBusca(chamadas.buscar)..mudar('zzz');
      await tester.pump(_espera);
      expect(controle.etapa, EtapaDaBusca.vazia);
      controle.dispose();
    });

    testWidgets('erro vira etapa de falha e guarda o erro', (tester) async {
      final chamadas = Chamadas()..erro = ErroDeAcesso.servidor;
      final controle = ControleDaBusca(chamadas.buscar)..mudar('café');
      await tester.pump(_espera);
      expect(controle.etapa, EtapaDaBusca.falha);
      expect(controle.erro, ErroDeAcesso.servidor);
      controle.dispose();
    });

    testWidgets('uma falha depois de achados esvazia a lista em vez de deixar os velhos', (tester) async {
      final chamadas = Chamadas()..resposta = [achado('m1')];
      final controle = ControleDaBusca(chamadas.buscar)..mudar('café');
      await tester.pump(_espera);
      expect(controle.achados, hasLength(1));

      chamadas
        ..resposta = null
        ..erro = ErroDeAcesso.servidor;
      controle.mudar('café frio');
      await tester.pump(_espera);

      expect(controle.etapa, EtapaDaBusca.falha);
      expect(controle.achados, isEmpty);
      controle.dispose();
    });

    testWidgets('descartar o controle cancela a busca que esperava', (tester) async {
      final chamadas = Chamadas();
      ControleDaBusca(chamadas.buscar)
        ..mudar('café')
        ..dispose();
      await tester.pump(const Duration(seconds: 1));
      expect(chamadas.termos, isEmpty);
    });

    testWidgets('descartar o controle ignora a resposta que ainda vinha', (tester) async {
      final chamadas = Chamadas();
      final controle = ControleDaBusca(chamadas.buscar)..mudar('café');
      await tester.pump(_espera);
      controle.dispose();
      chamadas.pendentes.single.complete([achado('m1')]);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('diálogo da busca', () {
    late BuildContext contexto;
    late Chamadas chamadas;
    late Future<ResultadoDeBusca?> resultado;
    late List<LogicalKeyboardKey> vistas;

    setUpAll(prepararDatas);

    setUp(() {
      chamadas = Chamadas();
      vistas = [];
    });

    Future<void> abrir(WidgetTester tester, {ImagensDeTeste? imagens}) async {
      Widget conteudo = Overlay.wrap(
        child: Builder(
          builder: (context) {
            contexto = context;
            return const SizedBox();
          },
        ),
      );
      if (imagens != null) conteudo = ProvedorDeImagens(fabrica: imagens.fabrica, child: conteudo);
      conteudo = Focus(
        canRequestFocus: false,
        onKeyEvent: (_, evento) {
          if (evento is KeyDownEvent) vistas.add(evento.logicalKey);
          return KeyEventResult.ignored;
        },
        child: conteudo,
      );
      await tester.pumpWidget(
        comTextos(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(size: Size(800, 600), disableAnimations: true),
              child: Shortcuts(
                shortcuts: WidgetsApp.defaultShortcuts,
                child: Actions(actions: WidgetsApp.defaultActions, child: conteudo),
              ),
            ),
          ),
        ),
      );
      resultado = abrirBusca(contexto, api: ApiDeBusca(buscar: chamadas.buscar));
      await tester.pump();
      await tester.pump();
    }

    Future<void> digitar(WidgetTester tester, String texto) async {
      await tester.enterText(find.byType(EditableText), texto);
      await tester.pump(_espera);
      await tester.pump();
    }

    testWidgets('abre com o título, o campo focado e a orientação', (tester) async {
      await abrir(tester);
      expect(find.text('Buscar mensagens'), findsOneWidget);
      expect(find.text('Termo da busca'), findsOneWidget);
      expect(find.text(textosPt.buscaOciosa), findsOneWidget);
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
    });

    testWidgets('mostra quem falou, onde, quando e o trecho com o termo em destaque', (tester) async {
      chamadas.resposta = [achado('m1'), achado('m2', autor: 'Beto Lima', conteudo: 'CAFÉ frio', canal: 'papo')];
      await abrir(tester);
      await digitar(tester, 'café');
      expect(find.text('2 mensagens encontradas'), findsOneWidget);
      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('# geral · órbita'), findsOneWidget);
      expect(find.text('# papo · órbita'), findsOneWidget);
      final destacados = <String?>[];
      for (final texto in tester.widgetList<RichText>(find.byType(RichText))) {
        texto.text.visitChildren((trecho) {
          if (trecho is TextSpan && trecho.style?.backgroundColor != null) destacados.add(trecho.text);
          return true;
        });
      }
      expect(destacados, ['café', 'CAFÉ']);
    });

    testWidgets('a linha marcada fica selecionada e a marcação acompanha as setas', (tester) async {
      chamadas.resposta = [achado('m1'), achado('m2', autor: 'Beto Lima')];
      await abrir(tester);
      await digitar(tester, 'café');
      List<bool> selecionadas() => [
        for (final linha in tester.widgetList<ItemDeLista>(find.byType(ItemDeLista))) linha.selecionado,
      ];
      expect(selecionadas(), [true, false]);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(selecionadas(), [false, true]);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(selecionadas(), [true, false]);
    });

    testWidgets('cada seta anda uma linha só, soltar a tecla não anda de novo', (tester) async {
      chamadas.resposta = [achado('m1'), achado('m2'), achado('m3')];
      await abrir(tester);
      await digitar(tester, 'café');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect((await resultado)?.mensagem, 'm2');
    });

    testWidgets('as setas ficam com a busca, e uma tecla comum segue para quem está acima', (tester) async {
      chamadas.resposta = [achado('m1'), achado('m2')];
      await abrir(tester);
      await digitar(tester, 'café');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(vistas, [LogicalKeyboardKey.keyA]);
    });

    testWidgets('a foto de quem escreveu chega ao avatar da linha', (tester) async {
      final imagens = await prepararImagens(tester);
      chamadas.resposta = [achado('m1', avatar: 'https://img.exemplo/ana.png'), achado('m2')];
      await abrir(tester, imagens: imagens);
      await digitar(tester, 'café');
      expect(tester.widgetList<AvatarDeInicial>(find.byType(AvatarDeInicial)).map((a) => a.foto), [
        'https://img.exemplo/ana.png',
        null,
      ]);
    });

    testWidgets('uma busca nova volta a marcar a primeira linha', (tester) async {
      chamadas.resposta = [achado('m1'), achado('m2')];
      await abrir(tester);
      await digitar(tester, 'café');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();

      await digitar(tester, 'café frio');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect((await resultado)?.mensagem, 'm1');
    });

    testWidgets('perto do limite o campo mostra quantos caracteres restam', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester);
      await digitar(tester, 'a' * 95);
      expect(find.bySemanticsLabel(RegExp(textosPt.configuracoesPerfilRestam(5))), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('uma mensagem usa o singular', (tester) async {
      chamadas.resposta = [achado('m1')];
      await abrir(tester);
      await digitar(tester, 'café');
      expect(find.text('1 mensagem encontrada'), findsOneWidget);
    });

    testWidgets('cada linha tem rótulo de leitor de tela com autor, canal, constelação, quando e trecho', (
      tester,
    ) async {
      chamadas.resposta = [achado('m1')];
      await abrir(tester);
      await digitar(tester, 'café');
      expect(
        find.bySemanticsLabel(RegExp('^Ana Souza, canal geral da constelação órbita, .*: bom dia, café na mesa')),
        findsOneWidget,
      );
    });

    testWidgets('seta para baixo e Enter devolvem a segunda mensagem', (tester) async {
      chamadas.resposta = [achado('m1'), achado('m2')];
      await abrir(tester);
      await digitar(tester, 'café');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect((await resultado)?.mensagem, 'm2');
    });

    testWidgets('Enter sem setas devolve a primeira mensagem', (tester) async {
      chamadas.resposta = [achado('m1'), achado('m2')];
      await abrir(tester);
      await digitar(tester, 'café');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect((await resultado)?.mensagem, 'm1');
    });

    testWidgets('seta para cima na primeira linha e para baixo na última não saem da lista', (tester) async {
      chamadas.resposta = [achado('m1'), achado('m2')];
      await abrir(tester);
      await digitar(tester, 'café');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      for (var i = 0; i < 5; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      }
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect((await resultado)?.mensagem, 'm2');
    });

    testWidgets('a linha marcada pelas setas aparece na janela da lista', (tester) async {
      chamadas.resposta = [for (var i = 0; i < 20; i++) achado('m$i', autor: 'Pessoa $i')];
      await abrir(tester);
      await digitar(tester, 'café');
      for (var i = 0; i < 15; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      final lista = tester.getRect(find.byType(ListView));
      final marcada = tester.getRect(find.ancestor(of: find.text('Pessoa 15'), matching: find.byType(ItemDeLista)));
      expect(marcada.top, greaterThanOrEqualTo(lista.top));
      expect(marcada.bottom, lessThanOrEqualTo(lista.bottom));
    });

    testWidgets('tocar numa linha devolve a mensagem dela', (tester) async {
      chamadas.resposta = [achado('m1'), achado('m2', autor: 'Beto Lima')];
      await abrir(tester);
      await digitar(tester, 'café');
      await tester.tap(find.text('Beto Lima'));
      await tester.pump();
      expect((await resultado)?.mensagem, 'm2');
    });

    testWidgets('Enter enquanto ainda busca não escolhe nada', (tester) async {
      chamadas.resposta = [achado('m1')];
      var devolveu = false;
      await abrir(tester);
      unawaited(resultado.then((_) => devolveu = true));
      await digitar(tester, 'café');
      chamadas.resposta = null;
      await tester.enterText(find.byType(EditableText), 'café frio');
      await tester.pump(_espera);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text(textosPt.buscaBuscando), findsOneWidget);
      expect(devolveu, isFalse);
    });

    testWidgets('Esc fecha sem devolver nada', (tester) async {
      await abrir(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(await resultado, isNull);
      expect(find.text('Buscar mensagens'), findsNothing);
    });

    testWidgets('sem achados diz o termo procurado', (tester) async {
      chamadas.resposta = const [];
      await abrir(tester);
      await digitar(tester, 'zzz');
      expect(find.text('Nenhuma mensagem encontrada para “zzz”.'), findsOneWidget);
    });

    testWidgets('termo longo avisa o limite e não chama a API', (tester) async {
      await abrir(tester);
      await digitar(tester, 'a' * 101);
      expect(find.text(textosPt.buscaLonga(100)), findsOneWidget);
      expect(chamadas.termos, isEmpty);
    });

    testWidgets('falha mostra o motivo e Tentar de novo refaz a busca', (tester) async {
      chamadas.erro = ErroDeAcesso.semConexao;
      await abrir(tester);
      await digitar(tester, 'café');
      expect(find.byType(Falha), findsOneWidget);
      chamadas
        ..erro = null
        ..resposta = [achado('m1')];
      await tester.tap(find.widgetWithText(Botao, textosPt.falhaTentarDeNovo));
      await tester.pump(_espera);
      await tester.pump();
      expect(chamadas.termos, ['café', 'café']);
      expect(find.byType(Falha), findsNothing);
      expect(find.text('Ana Souza'), findsOneWidget);
    });
  });
}
