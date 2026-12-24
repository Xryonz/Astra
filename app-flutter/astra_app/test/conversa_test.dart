import 'dart:async';

import 'package:astra_app/conversa.dart';
import 'package:astra_app/conversa/erros_da_conversa.dart';
import 'package:astra_app/conversa/linhas_do_dia.dart';
import 'package:astra_app/conversa/pulo_para_mensagem.dart' show PedidoDePulo;
import 'package:astra_app/falha.dart' show Falha;
import 'package:astra_app/src/rust/api/anexos.dart' show AnexoDoOriginal;
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, TipoDeAviso;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens, Referencia;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart'
    show
        Botao,
        Cartao,
        CaixaDeMensagem,
        CartaoDeMensagem,
        Cores,
        Duracoes,
        EntradaDaMensagem,
        Espacos,
        MiniCartaoDeReferencia;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';

Mensagem fala(
  String id,
  String autor,
  String texto,
  DateTime quando, {
  String autorId = '',
  bool editada = false,
  Referencia? respondeA,
}) => Mensagem(
  id: id,
  autor: autor,
  autorId: autorId,
  conteudo: texto,
  criadaEm: quando.toUtc().toIso8601String(),
  editada: editada,
  fixada: false,
  respondeA: respondeA,
  anexos: [],
);

DateTime hojeAs(int hora, int minuto) {
  final agora = DateTime.now();
  return DateTime(agora.year, agora.month, agora.day, hora, minuto);
}

Future<Mensagem> semEnvio(String texto, String? respondeA) => throw StateError('enviou "$texto" sem ninguém esperar');

Future<PaginaDeMensagens> semAnteriores(String cursor) =>
    throw StateError('pediu a página depois de "$cursor" sem ninguém esperar');

Future<String> semEdicao(String mensagem, String texto) =>
    throw StateError('editou "$mensagem" para "$texto" sem ninguém esperar');

Future<void> semExclusao(String mensagem) => throw StateError('apagou "$mensagem" sem ninguém esperar');

void semRascunho(String texto) {}

Widget comMenu(bool usar, Widget filho) => !usar
    ? filho
    : Shortcuts(
        shortcuts: WidgetsApp.defaultShortcuts,
        child: Actions(
          actions: WidgetsApp.defaultActions,
          child: Overlay.wrap(child: filho),
        ),
      );

Widget conversa(
  Future<List<Mensagem>> mensagens, {
  String? proxima,
  Future<PaginaDeMensagens> Function(String cursor) anteriores = semAnteriores,
  VoidCallback? tentarDeNovo,
  Future<Mensagem> Function(String texto, String? respondeA) enviar = semEnvio,
  Stream<MensagemAoVivo> aoVivo = const Stream.empty(),
  Size tamanho = const Size(400, 500),
  String meuId = 'eu',
  Future<String> Function(String mensagem, String texto) editar = semEdicao,
  Future<void> Function(String mensagem) apagar = semExclusao,
  String rascunho = '',
  ValueChanged<String> guardarRascunho = semRascunho,
  bool comOverlay = false,
  bool semMovimento = false,
}) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(size: tamanho, disableAnimations: semMovimento),
      child: comMenu(
        comOverlay,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(
            size: tamanho,
            child: ColunaDaConversa(
              canal: 'c1',
              nome: 'geral',
              mensagens: mensagens.then((lista) => PaginaDeMensagens(mensagens: lista, proxima: proxima))..ignore(),
              anteriores: anteriores,
              aoVivo: aoVivo,
              tentarDeNovo: tentarDeNovo ?? () {},
              enviar: enviar,
              meuId: meuId,
              editar: editar,
              apagar: apagar,
              rascunho: rascunho,
              guardarRascunho: guardarRascunho,
            ),
          ),
        ),
      ),
    ),
  ),
);

PedidoDePulo pedidoNovo(String mensagem) => PedidoDePulo(mensagem);

class _PedidoQueInsiste extends ValueNotifier<PedidoDePulo?> {
  _PedidoQueInsiste() : super(null);

  void insistir() => notifyListeners();
}

void main() {
  setUpAll(prepararDatas);

  group('horaCurta', () {
    test('completa hora e minuto com zero à esquerda', () {
      expect(horaCurta(DateTime(2026, 12, 6, 9, 5)), '09:05');
    });

    test('meia-noite e fim do dia', () {
      expect(horaCurta(DateTime(2026, 12, 6)), '00:00');
      expect(horaCurta(DateTime(2026, 12, 6, 23, 59)), '23:59');
    });
  });

  group('instanteDaMensagem', () {
    test('devolve a hora local da mensagem e a mesma instância nas chamadas seguintes', () {
      final mensagem = fala('1', 'Ana', 'oi', DateTime.utc(2026, 12, 6, 9, 5));

      final primeiro = instanteDaMensagem(mensagem);

      expect(primeiro, DateTime.utc(2026, 12, 6, 9, 5).toLocal());
      expect(primeiro!.isUtc, isFalse);
      expect(identical(instanteDaMensagem(mensagem), primeiro), isTrue);
    });

    test('mensagens diferentes não compartilham a hora, mesmo com o mesmo texto', () {
      final cedo = fala('1', 'Ana', 'oi', DateTime.utc(2026, 12, 6, 9, 5));
      final tarde = fala('2', 'Ana', 'oi', DateTime.utc(2026, 12, 6, 21, 40));

      expect(instanteDaMensagem(cedo), isNot(instanteDaMensagem(tarde)));
      expect(instanteDaMensagem(cedo), DateTime.utc(2026, 12, 6, 9, 5).toLocal());
      expect(instanteDaMensagem(tarde), DateTime.utc(2026, 12, 6, 21, 40).toLocal());
    });

    test('uma data ilegível dá nulo, sem lançar', () {
      const quebrada = Mensagem(
        id: 'x',
        autor: 'Ana',
        autorId: '',
        conteudo: 'oi',
        criadaEm: 'ontem à tarde',
        editada: false,
        fixada: false,
        anexos: [],
      );

      expect(instanteDaMensagem(quebrada), isNull);
      expect(instanteDaMensagem(quebrada), isNull);
    });
  });

  group('rotuloDoDia', () {
    final hoje = DateTime(2026, 12, 6, 15);

    test('o mesmo dia é hoje, mesmo em outra hora', () {
      expect(rotuloDoDia(textosPt, DateTime(2026, 12, 6, 0, 1), hoje), 'hoje');
      expect(rotuloDoDia(textosPt, DateTime(2026, 12, 6, 23, 59), hoje), 'hoje');
    });

    test('o dia anterior é ontem', () {
      expect(rotuloDoDia(textosPt, DateTime(2026, 12, 5, 23, 59), hoje), 'ontem');
    });

    test('ontem atravessa a virada de mês e de ano', () {
      expect(rotuloDoDia(textosPt, DateTime(2026, 2, 28), DateTime(2026, 3, 1)), 'ontem');
      expect(rotuloDoDia(textosPt, DateTime(2025, 12, 31), DateTime(2026, 1, 1)), 'ontem');
    });

    test('dois dias atrás no mesmo ano vem por extenso, sem o ano', () {
      expect(rotuloDoDia(textosPt, DateTime(2026, 12, 4), hoje), '4 de dezembro');
      expect(rotuloDoDia(textosPt, DateTime(2026, 3, 1), hoje), '1 de março');
    });

    test('de outro ano vem com o ano', () {
      expect(rotuloDoDia(textosPt, DateTime(2025, 12, 6), hoje), '6 de dezembro de 2025');
    });

    test('o mesmo dia do mês em outro mês não é hoje nem ontem', () {
      expect(rotuloDoDia(textosPt, DateTime(2026, 11, 6), hoje), '6 de novembro');
      expect(rotuloDoDia(textosPt, DateTime(2026, 11, 5), hoje), '5 de novembro');
    });
  });

  group('ColunaDaConversa', () {
    testWidgets('mostra o nome do canal em cima e Carregando enquanto as mensagens não chegam', (tester) async {
      await tester.pumpWidget(conversa(Completer<List<Mensagem>>().future));

      expect(find.text('# geral'), findsOneWidget);
      expect(find.text('Carregando mensagens…'), findsOneWidget);
      expect(find.byType(CartaoDeMensagem), findsNothing);
    });

    testWidgets('mensagens chegam do mais antigo ao mais novo, de cima para baixo', (tester) async {
      await tester.pumpWidget(
        conversa(
          Future.value([
            fala('1', 'Ana', 'primeira', hojeAs(9, 0)),
            fala('2', 'Beto', 'segunda', hojeAs(9, 1)),
            fala('3', 'Caio', 'terceira', hojeAs(9, 2)),
          ]),
        ),
      );
      await tester.pump();

      final y = [
        for (final texto in ['primeira', 'segunda', 'terceira']) tester.getTopLeft(find.text(texto)).dy,
      ];
      expect(y, orderedEquals([...y]..sort()));
      expect(y.toSet().length, 3);
    });

    testWidgets('uma conversa de 800 mensagens monta só as que cabem na janela', (tester) async {
      await tester.pumpWidget(
        conversa(
          Future.value([
            for (var i = 0; i < 800; i++) fala('m$i', 'Ana', 'mensagem $i', hojeAs(9, 0).add(Duration(minutes: i))),
          ]),
        ),
      );
      await tester.pump();

      expect(find.byType(CartaoDeMensagem), findsAtLeastNWidgets(3));
      expect(find.byType(CartaoDeMensagem).evaluate().length, lessThan(40));
      expect(find.text('mensagem 799'), findsOneWidget);
      expect(find.text('mensagem 0'), findsNothing);
    });

    testWidgets('com poucas mensagens elas ficam coladas no fim do cartão, como num chat', (tester) async {
      await tester.pumpWidget(conversa(Future.value([fala('1', 'Ana', 'oi', hojeAs(9, 0))])));
      await tester.pump();

      final cartao = tester.getRect(find.byType(Cartao).first);
      expect(tester.getRect(find.byType(CartaoDeMensagem)).bottom, lessThan(cartao.bottom));
      expect(tester.getRect(find.byType(CartaoDeMensagem)).bottom, greaterThan(cartao.bottom - 30));
    });

    testWidgets('com muitas mensagens abre no fim: a mais nova aparece e a mais antiga só rolando para cima', (
      tester,
    ) async {
      final muitas = [for (var i = 0; i < 60; i++) fala('$i', 'Ana', 'mensagem $i', hojeAs(9, 0))];
      await tester.pumpWidget(conversa(Future.value(muitas)));
      await tester.pump();

      expect(find.text('mensagem 59'), findsOneWidget);
      expect(find.text('mensagem 0'), findsNothing);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 6000));
      await tester.pumpAndSettle();

      expect(find.text('mensagem 0'), findsOneWidget);
      expect(find.text('mensagem 59'), findsNothing);
    });

    testWidgets('a hora de cada mensagem sai no fuso local, e o dia aparece uma vez por dia', (tester) async {
      final agora = DateTime.now();
      final ontem = DateTime(agora.year, agora.month, agora.day - 1, 23, 50);
      await tester.pumpWidget(
        conversa(
          Future.value([
            fala('1', 'Ana', 'de ontem', ontem),
            fala('2', 'Beto', 'de hoje cedo', hojeAs(9, 5)),
            fala('3', 'Ana', 'de hoje mais tarde', hojeAs(9, 6)),
          ]),
        ),
      );
      await tester.pump();

      expect(find.text('ontem'), findsOneWidget);
      expect(find.text('hoje'), findsOneWidget);
      expect(find.text('23:50'), findsOneWidget);
      expect(find.text('09:05'), findsOneWidget);
      expect(find.text('09:06'), findsOneWidget);
      expect(tester.getTopLeft(find.text('ontem')).dy, lessThan(tester.getTopLeft(find.text('de ontem')).dy));
      expect(tester.getTopLeft(find.text('de ontem')).dy, lessThan(tester.getTopLeft(find.text('hoje')).dy));
      expect(tester.getTopLeft(find.text('hoje')).dy, lessThan(tester.getTopLeft(find.text('de hoje cedo')).dy));
    });

    testWidgets('data que não dá para ler fica sem hora e sem dia, e a mensagem continua aparecendo', (tester) async {
      await tester.pumpWidget(
        conversa(
          Future.value(const [
            Mensagem(
              id: '1',
              autor: 'Ana',
              autorId: '',
              conteudo: 'sem data',
              criadaEm: 'ontem à noite',
              editada: false,
              fixada: false,
              anexos: [],
            ),
          ]),
        ),
      );
      await tester.pump();

      expect(find.text('sem data'), findsOneWidget);
      expect(find.text('hoje'), findsNothing);
      expect(find.text('ontem'), findsNothing);
      expect(find.textContaining(':'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('conversa sem mensagens diz que ainda não tem mensagens', (tester) async {
      await tester.pumpWidget(conversa(Future.value(const [])));
      await tester.pump();

      expect(find.text('Esta conversa ainda não tem mensagens.'), findsOneWidget);
      expect(find.text('Tentar de novo'), findsNothing);
    });

    testWidgets('falha mostra o motivo e Tentar de novo chama o callback, sem lista de mensagens', (tester) async {
      var tentativas = 0;
      final espera = Completer<List<Mensagem>>();
      await tester.pumpWidget(conversa(espera.future, tentarDeNovo: () => tentativas++));
      espera.completeError(ErroDeAcesso.semConexao);
      await tester.pumpAndSettle();

      expect(find.text('Não foi possível alcançar o servidor. Confira a conexão e tente de novo.'), findsOneWidget);
      expect(find.byType(CartaoDeMensagem), findsNothing);

      await tester.tap(find.text('Tentar de novo'));
      expect(tentativas, 1);
    });

    testWidgets('erro de tipo desconhecido cai na mensagem do servidor', (tester) async {
      final espera = Completer<List<Mensagem>>();
      await tester.pumpWidget(conversa(espera.future));
      espera.completeError(StateError('x'));
      await tester.pumpAndSettle();

      expect(find.text('O servidor não respondeu como esperado. Tente de novo em instantes.'), findsOneWidget);
    });

    testWidgets('nome de canal muito comprido fica numa linha só em cima da conversa', (tester) async {
      await tester.pumpWidget(
        comTextos(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 200,
                  height: 300,
                  child: ColunaDaConversa(
                    canal: 'c1',
                    nome: 'um canal com um nome que não cabe em duzentos pontos de largura',
                    mensagens: Future.value(const PaginaDeMensagens(mensagens: [])),
                    anteriores: semAnteriores,
                    aoVivo: const Stream.empty(),
                    tentarDeNovo: () {},
                    enviar: semEnvio,
                    meuId: 'eu',
                    editar: semEdicao,
                    apagar: semExclusao,
                    rascunho: '',
                    guardarRascunho: semRascunho,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.textContaining('# um canal')), const Size(200, 12));
    });

    testWidgets('para o leitor de tela cada mensagem da lista é um item, não um texto só', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(
        conversa(
          Future.value([fala('1', 'Ana', 'primeira', hojeAs(9, 0)), fala('2', 'Beto', 'segunda', hojeAs(9, 1))]),
        ),
      );
      await tester.pump();

      expect(find.bySemanticsLabel('Ana, 09:00: primeira'), findsOneWidget);
      expect(find.bySemanticsLabel('Beto, 09:01: segunda'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('as mensagens ficam separadas por 8 dp', (tester) async {
      await tester.pumpWidget(
        conversa(
          Future.value([fala('1', 'Ana', 'primeira', hojeAs(9, 0)), fala('2', 'Beto', 'segunda', hojeAs(9, 1))]),
        ),
      );
      await tester.pump();

      Rect cartaoDe(String texto) =>
          tester.getRect(find.ancestor(of: find.text(texto), matching: find.byType(CartaoDeMensagem)));
      expect(cartaoDe('segunda').top - cartaoDe('primeira').bottom, Espacos.rodapeDoDialogo);
    });

    testWidgets('o cartão da conversa vai até a caixa de mensagem, que fica no fim da coluna, mesmo carregando', (
      tester,
    ) async {
      await tester.pumpWidget(conversa(Completer<List<Mensagem>>().future));

      final caixa = tester.getRect(find.byType(CaixaDeMensagem));
      expect(tester.getRect(find.byType(Cartao).first).bottom + Espacos.rodapeDoDialogo, caixa.top);
      expect(caixa.bottom, tester.getRect(find.byType(ColunaDaConversa)).bottom);
    });
  });

  group('mensagens ao vivo', () {
    late StreamController<MensagemAoVivo> chegadas;

    setUp(() => chegadas = StreamController<MensagemAoVivo>());
    tearDown(() => chegadas.close());

    MensagemAoVivo aviso(String canal, Mensagem mensagem) =>
        MensagemAoVivo(canal: canal, tipo: TipoDeAviso.nova, mensagem: mensagem);

    Finder cartaoDe(String texto) => find.ancestor(of: find.text(texto), matching: find.byType(CartaoDeMensagem));

    testWidgets('mensagem nova do canal entra no fim da lista, depois das carregadas', (tester) async {
      await tester.pumpWidget(
        conversa(Future.value([fala('1', 'Ana', 'oi', hojeAs(9, 0))]), aoVivo: chegadas.stream),
      );
      await tester.pump();

      chegadas.add(aviso('c1', fala('2', 'Beto', 'chegou agora', hojeAs(9, 1))));
      await tester.pumpAndSettle();

      expect(find.text('chegou agora'), findsOneWidget);
      expect(tester.getTopLeft(cartaoDe('oi')).dy, lessThan(tester.getTopLeft(cartaoDe('chegou agora')).dy));
    });

    testWidgets('mensagem de outro canal não aparece', (tester) async {
      await tester.pumpWidget(conversa(Future.value([fala('1', 'Ana', 'oi', hojeAs(9, 0))]), aoVivo: chegadas.stream));
      await tester.pump();

      chegadas.add(aviso('c2', fala('2', 'Beto', 'é de outro canal', hojeAs(9, 1))));
      await tester.pumpAndSettle();

      expect(find.text('é de outro canal'), findsNothing);
      expect(find.byType(CartaoDeMensagem), findsOneWidget);
    });

    testWidgets('mensagem que já veio na lista carregada não aparece duas vezes', (tester) async {
      final oi = fala('1', 'Ana', 'oi', hojeAs(9, 0));
      await tester.pumpWidget(conversa(Future.value([oi]), aoVivo: chegadas.stream));
      await tester.pump();

      chegadas.add(aviso('c1', oi));
      await tester.pump();

      expect(find.text('oi'), findsOneWidget);
    });

    testWidgets('a mesma mensagem ao vivo duas vezes aparece uma só', (tester) async {
      await tester.pumpWidget(conversa(Future.value(const []), aoVivo: chegadas.stream));
      await tester.pump();

      final nova = fala('2', 'Beto', 'repetida', hojeAs(9, 1));
      chegadas
        ..add(aviso('c1', nova))
        ..add(aviso('c1', nova));
      await tester.pumpAndSettle();

      expect(find.text('repetida'), findsOneWidget);
    });

    testWidgets('mensagem enviada que volta ao vivo, antes ou depois da resposta do envio, aparece uma só', (
      tester,
    ) async {
      final resposta = Completer<Mensagem>();
      await tester.pumpWidget(
        conversa(Future.value(const []), aoVivo: chegadas.stream, enviar: (texto, _) => resposta.future),
      );
      await tester.pump();
      await tester.tap(find.byType(EditableText));
      await tester.enterText(find.byType(EditableText), 'minha');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      final minha = fala('3', 'Pessoa', 'minha', hojeAs(9, 2));
      chegadas.add(aviso('c1', minha));
      await tester.pump();
      resposta.complete(minha);
      await tester.pumpAndSettle();

      expect(find.text('minha'), findsOneWidget);
    });

    testWidgets('mensagem enviada cuja resposta chega antes do evento ao vivo aparece uma só', (tester) async {
      final minha = fala('3', 'Pessoa', 'minha', hojeAs(9, 2));
      await tester.pumpWidget(
        conversa(Future.value(const []), aoVivo: chegadas.stream, enviar: (texto, _) async => minha),
      );
      await tester.pump();
      await tester.tap(find.byType(EditableText));
      await tester.enterText(find.byType(EditableText), 'minha');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      chegadas.add(aviso('c1', minha));
      await tester.pump();

      expect(find.text('minha'), findsOneWidget);
    });

    testWidgets('mensagens recuperadas depois de uma ao vivo ficam na ordem da hora', (tester) async {
      await tester.pumpWidget(conversa(Future.value(const []), aoVivo: chegadas.stream));
      await tester.pump();

      chegadas
        ..add(aviso('c1', fala('10', 'Ana', 'terceira', hojeAs(9, 10))))
        ..add(aviso('c1', fala('8', 'Ana', 'primeira', hojeAs(9, 8))))
        ..add(aviso('c1', fala('9', 'Ana', 'segunda', hojeAs(9, 9))));
      await tester.pumpAndSettle();

      final y = [
        for (final texto in ['primeira', 'segunda', 'terceira']) tester.getTopLeft(find.text(texto)).dy,
      ];
      expect(y, orderedEquals([...y]..sort()));
      expect(y.toSet().length, 3);
    });

    testWidgets('mensagem que chega antes da lista carregar aparece junto com ela quando a lista chegar', (
      tester,
    ) async {
      final espera = Completer<List<Mensagem>>();
      await tester.pumpWidget(conversa(espera.future, aoVivo: chegadas.stream));

      chegadas.add(aviso('c1', fala('2', 'Beto', 'adiantada', hojeAs(9, 1))));
      await tester.pumpAndSettle();
      expect(find.text('Carregando mensagens…'), findsOneWidget);

      espera.complete([fala('1', 'Ana', 'carregada', hojeAs(9, 0))]);
      await tester.pumpAndSettle();

      expect(find.text('carregada'), findsOneWidget);
      expect(find.text('adiantada'), findsOneWidget);
    });

    testWidgets('numa conversa vazia a primeira mensagem ao vivo troca o aviso de vazia pela mensagem', (tester) async {
      await tester.pumpWidget(conversa(Future.value(const []), aoVivo: chegadas.stream));
      await tester.pump();
      expect(find.text('Esta conversa ainda não tem mensagens.'), findsOneWidget);

      chegadas.add(aviso('c1', fala('1', 'Ana', 'primeira de todas', hojeAs(9, 0))));
      await tester.pumpAndSettle();

      expect(find.text('Esta conversa ainda não tem mensagens.'), findsNothing);
      expect(find.text('primeira de todas'), findsOneWidget);
    });

    testWidgets('ao sair da tela deixa de ouvir o fluxo ao vivo', (tester) async {
      await tester.pumpWidget(conversa(Future.value(const []), aoVivo: chegadas.stream));
      await tester.pump();
      expect(chegadas.hasListener, isTrue);

      await tester.pumpWidget(const SizedBox());

      expect(chegadas.hasListener, isFalse);
    });
  });

  group('mensagens anteriores', () {
    Finder cartaoDe(String texto) => find.ancestor(of: find.text(texto), matching: find.byType(CartaoDeMensagem));

    List<Mensagem> numeradas(int quantas, {String prefixo = 'mensagem'}) => [
      for (var i = 0; i < quantas; i++) fala('$prefixo$i', 'Ana', '$prefixo $i', hojeAs(9, 0)),
    ];

    testWidgets('com a primeira página curta e mais para trás, pede a anterior sozinha e a põe acima', (tester) async {
      final pedidos = <String>[];
      await tester.pumpWidget(
        conversa(
          Future.value([fala('5', 'Ana', 'recente', hojeAs(9, 0))]),
          proxima: 'p1',
          anteriores: (cursor) async {
            pedidos.add(cursor);
            return PaginaDeMensagens(mensagens: [fala('4', 'Beto', 'antiga', hojeAs(8, 0))]);
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(pedidos, ['p1']);
      expect(tester.getTopLeft(cartaoDe('antiga')).dy, lessThan(tester.getTopLeft(cartaoDe('recente')).dy));
    });

    testWidgets('cada página pede o cursor da anterior e para quando o servidor não manda mais', (tester) async {
      final pedidos = <String>[];
      await tester.pumpWidget(
        conversa(
          Future.value([fala('5', 'Ana', 'terceira', hojeAs(9, 0))]),
          proxima: 'p1',
          anteriores: (cursor) async {
            pedidos.add(cursor);
            return switch (cursor) {
              'p1' => PaginaDeMensagens(mensagens: [fala('4', 'Beto', 'segunda', hojeAs(8, 0))], proxima: 'p2'),
              _ => PaginaDeMensagens(mensagens: [fala('3', 'Ana', 'primeira', hojeAs(7, 0))]),
            };
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(pedidos, ['p1', 'p2']);
      final alturas = ['primeira', 'segunda', 'terceira'].map((texto) => tester.getTopLeft(cartaoDe(texto)).dy);
      expect(alturas, orderedEquals([...alturas]..sort()));
      expect(tester.takeException(), isNull);
    });

    testWidgets('sem cursor na primeira página nunca pede nada, nem rolando até o topo', (tester) async {
      final pedidos = <String>[];
      await tester.pumpWidget(
        conversa(
          Future.value(numeradas(60)),
          anteriores: (cursor) async {
            pedidos.add(cursor);
            return const PaginaDeMensagens(mensagens: []);
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 9000));
      await tester.pumpAndSettle();

      expect(pedidos, isEmpty);
      expect(find.text('Carregando mensagens anteriores…'), findsNothing);
    });

    testWidgets('numa lista longa só pede ao chegar perto do topo e avisa enquanto carrega', (tester) async {
      final espera = Completer<PaginaDeMensagens>();
      final pedidos = <String>[];
      await tester.pumpWidget(
        conversa(
          Future.value(numeradas(60)),
          proxima: 'p1',
          anteriores: (cursor) {
            pedidos.add(cursor);
            return espera.future;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(pedidos, isEmpty);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 9000));
      await tester.pump();
      await tester.pump();

      expect(pedidos, ['p1']);
      expect(find.text('Carregando mensagens anteriores…'), findsOneWidget);

      espera.complete(PaginaDeMensagens(mensagens: numeradas(3, prefixo: 'antiga')));
      await tester.pumpAndSettle();

      expect(find.text('Carregando mensagens anteriores…'), findsNothing);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 9000));
      await tester.pumpAndSettle();
      expect(find.text('antiga 0'), findsOneWidget);
    });

    testWidgets('o pedido sai ao chegar a 400 dp do topo, antes de a mais antiga aparecer', (tester) async {
      final pedidos = <String>[];
      final uniformes = [
        for (var i = 0; i < 60; i++)
          Mensagem(
            id: 'u$i',
            autor: 'Ana',
            autorId: '',
            conteudo: 'linha $i',
            criadaEm: 'sem data',
            editada: false,
            fixada: false,
            anexos: [],
          ),
      ];
      await tester.pumpWidget(
        conversa(
          Future.value(uniformes),
          proxima: 'p1',
          anteriores: (cursor) async {
            pedidos.add(cursor);
            return const PaginaDeMensagens(mensagens: []);
          },
        ),
      );
      await tester.pumpAndSettle();

      for (var passo = 0; passo < 100 && pedidos.isEmpty; passo++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 150));
        await tester.pump();
      }

      expect(pedidos, ['p1']);
      expect(find.text('linha 0'), findsNothing);
    });

    testWidgets('só um pedido por vez mesmo com a rolagem se mexendo', (tester) async {
      final espera = Completer<PaginaDeMensagens>();
      var pedidos = 0;
      await tester.pumpWidget(
        conversa(
          Future.value(numeradas(60)),
          proxima: 'p1',
          anteriores: (cursor) {
            pedidos++;
            return espera.future;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 9000));
      await tester.pump();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pump();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
      await tester.pump();

      expect(pedidos, 1);
    });

    testWidgets('falha ao pedir mostra o motivo no topo, não insiste sozinha e Tentar de novo repete', (tester) async {
      var pedidos = 0;
      await tester.pumpWidget(
        conversa(
          Future.value([fala('5', 'Ana', 'recente', hojeAs(9, 0))]),
          proxima: 'p1',
          anteriores: (cursor) async {
            pedidos++;
            if (pedidos == 1) throw ErroDeAcesso.semConexao;
            return PaginaDeMensagens(mensagens: [fala('4', 'Beto', 'antiga', hojeAs(8, 0))]);
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(pedidos, 1);
      expect(find.text('Não foi possível alcançar o servidor. Confira a conexão e tente de novo.'), findsOneWidget);
      expect(find.text('recente'), findsOneWidget);

      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();

      expect(pedidos, 2);
      expect(find.byType(Falha), findsNothing);
      expect(find.text('antiga'), findsOneWidget);
    });

    testWidgets('sair da conversa no meio do pedido não derruba nada, com página ou com falha', (tester) async {
      for (final falha in [false, true]) {
        final espera = Completer<PaginaDeMensagens>();
        await tester.pumpWidget(
          conversa(
            Future.value([fala('5', 'Ana', 'recente', hojeAs(9, 0))]),
            proxima: 'p1',
            anteriores: (cursor) => espera.future,
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
        if (falha) {
          espera.completeError(ErroDeAcesso.semConexao);
        } else {
          espera.complete(const PaginaDeMensagens(mensagens: []));
        }
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'falha=$falha');
      }
    });

    testWidgets('numa lista longa a falha também não insiste sozinha', (tester) async {
      var pedidos = 0;
      await tester.pumpWidget(
        conversa(
          Future.value(numeradas(60)),
          proxima: 'p1',
          anteriores: (cursor) async {
            pedidos++;
            throw ErroDeAcesso.semConexao;
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 9000));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(pedidos, 1);
      expect(find.byType(Falha), findsOneWidget);
    });

    testWidgets('mensagem que vem de novo na página anterior não aparece duas vezes', (tester) async {
      final repetida = fala('5', 'Ana', 'repetida', hojeAs(9, 0));
      await tester.pumpWidget(
        conversa(
          Future.value([repetida]),
          proxima: 'p1',
          anteriores: (cursor) async =>
              PaginaDeMensagens(mensagens: [fala('4', 'Beto', 'antiga', hojeAs(8, 0)), repetida]),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('repetida'), findsOneWidget);
      expect(find.text('antiga'), findsOneWidget);
    });

    testWidgets('o dia só aparece uma vez mesmo que as páginas o dividam', (tester) async {
      final ontem = DateTime.now().subtract(const Duration(days: 1));
      await tester.pumpWidget(
        conversa(
          Future.value([fala('9', 'Ana', 'de hoje', hojeAs(9, 0))]),
          proxima: 'p1',
          anteriores: (cursor) async => PaginaDeMensagens(
            mensagens: [
              fala('7', 'Beto', 'ontem cedo', DateTime(ontem.year, ontem.month, ontem.day, 8)),
              fala('8', 'Beto', 'ontem tarde', DateTime(ontem.year, ontem.month, ontem.day, 18)),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ontem'), findsOneWidget);
      expect(find.text('hoje'), findsOneWidget);
    });
  });

  group('rolagem com mensagem ao vivo', () {
    late StreamController<MensagemAoVivo> chegadas;

    setUp(() => chegadas = StreamController<MensagemAoVivo>());
    tearDown(() => chegadas.close());

    List<Mensagem> muitas() => [
      for (var i = 0; i < 60; i++) fala('$i', 'Ana', 'mensagem $i ${'linha ' * (i % 4)}', hojeAs(9, 0)),
    ];

    void chega(String id) => chegadas.add(
      MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.nova, mensagem: fala(id, 'Beto', 'viva $id', hojeAs(9, 5))),
    );

    final lista = find.byType(CustomScrollView);

    Finder cartaoDe(String texto) => find.ancestor(of: find.text(texto), matching: find.byType(CartaoDeMensagem));

    Future<void> abrirRoladaParaCima(WidgetTester tester) async {
      await tester.pumpWidget(conversa(Future.value(muitas()), aoVivo: chegadas.stream));
      await tester.pumpAndSettle();
      await tester.drag(lista, const Offset(0, 1500));
      await tester.pumpAndSettle();
    }

    Finder umVisivel() => find.byWidgetPredicate(
      (widget) =>
          widget is Text && (widget.data ?? '').startsWith('mensagem ') && !widget.data!.startsWith('mensagem 5'),
    );

    testWidgets('com a lista rolada para cima o que se lê não se mexe quando chega mensagem', (tester) async {
      await abrirRoladaParaCima(tester);
      final alvo = umVisivel().first;
      final antes = tester.getTopLeft(alvo).dy;
      final texto = tester.widget<Text>(alvo).data;

      chega('v1');
      chega('v2');
      chega('v3');
      await tester.pumpAndSettle();

      expect(find.text(texto!), findsOneWidget);
      expect(tester.getTopLeft(find.text(texto)).dy, closeTo(antes, 0.01));
    });

    testWidgets('mensagem que já está na lista não se repete ao chegar ao vivo com a lista rolada para cima', (
      tester,
    ) async {
      await abrirRoladaParaCima(tester);
      chegadas.add(MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.nova, mensagem: muitas().last));
      chega('v1');
      await tester.pumpAndSettle();

      await tester.drag(lista, const Offset(0, -9000));
      await tester.pumpAndSettle();

      expect(find.textContaining('mensagem 59'), findsOneWidget);
      expect(find.text('viva v1'), findsOneWidget);
    });

    testWidgets('ao voltar ao fim as que chegaram estão lá, na ordem, coladas no fim', (tester) async {
      await abrirRoladaParaCima(tester);
      chega('v1');
      chega('v2');
      await tester.pumpAndSettle();

      await tester.drag(lista, const Offset(0, -9000));
      await tester.pumpAndSettle();

      final caixa = tester.getRect(find.byType(Cartao).first);
      expect(find.text('viva v1'), findsOneWidget);
      expect(tester.getTopLeft(cartaoDe('viva v1')).dy, lessThan(tester.getTopLeft(cartaoDe('viva v2')).dy));
      expect(tester.getRect(cartaoDe('viva v2')).bottom, lessThanOrEqualTo(caixa.bottom));
      expect(tester.getRect(cartaoDe('viva v2')).bottom, greaterThan(caixa.bottom - 30));
      expect(find.text('hoje'), findsNothing);
    });

    testWidgets('quem está no fim continua no fim: a mensagem que chega aparece sem rolar', (tester) async {
      await tester.pumpWidget(conversa(Future.value(muitas()), aoVivo: chegadas.stream));
      await tester.pumpAndSettle();

      chega('v1');
      await tester.pumpAndSettle();
      chega('v2');
      await tester.pumpAndSettle();

      final caixa = tester.getRect(find.byType(Cartao).first);
      expect(find.text('viva v2'), findsOneWidget);
      expect(tester.getRect(cartaoDe('viva v2')).bottom, lessThanOrEqualTo(caixa.bottom));
      expect(tester.getRect(cartaoDe('viva v2')).bottom, greaterThan(caixa.bottom - 30));
    });

    testWidgets('depois de ler o histórico e voltar ao fim, a próxima também aparece sem rolar', (tester) async {
      await abrirRoladaParaCima(tester);
      chega('v1');
      await tester.pumpAndSettle();
      await tester.drag(lista, const Offset(0, -9000));
      await tester.pumpAndSettle();

      chega('v2');
      await tester.pumpAndSettle();

      final caixa = tester.getRect(find.byType(Cartao).first);
      expect(find.text('viva v2'), findsOneWidget);
      expect(tester.getRect(cartaoDe('viva v2')).bottom, lessThanOrEqualTo(caixa.bottom));
      expect(tester.getRect(cartaoDe('viva v2')).bottom, greaterThan(caixa.bottom - 30));
    });

    testWidgets('numa conversa curta a lista não rola e nenhuma mensagem some', (tester) async {
      await tester.pumpWidget(
        conversa(Future.value([fala('1', 'Ana', 'primeira', hojeAs(9, 0))]), aoVivo: chegadas.stream),
      );
      await tester.pumpAndSettle();
      chega('v1');
      chega('v2');
      await tester.pumpAndSettle();

      await tester.drag(lista, const Offset(0, 300));
      await tester.pumpAndSettle();
      await tester.drag(lista, const Offset(0, -300));
      await tester.pumpAndSettle();

      for (final texto in ['primeira', 'viva v1', 'viva v2']) {
        expect(find.text(texto), findsOneWidget, reason: texto);
      }
    });
  });

  group('entrada das mensagens novas', () {
    late StreamController<MensagemAoVivo> chegadas;

    setUp(() => chegadas = StreamController<MensagemAoVivo>());
    tearDown(() => chegadas.close());

    List<Mensagem> muitas() => [
      for (var i = 0; i < 60; i++) fala('$i', 'Ana', 'mensagem $i ${'linha ' * (i % 4)}', hojeAs(9, 0)),
    ];

    void chega(String id) => chegadas.add(
      MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.nova, mensagem: fala(id, 'Beto', 'viva $id', hojeAs(9, 5))),
    );

    Future<void> chegar(WidgetTester tester, String id) async {
      chega(id);
      await tester.pump();
      await tester.pump();
    }

    final lista = find.byType(CustomScrollView);

    Finder cartaoDe(String texto) => find.ancestor(of: find.text(texto), matching: find.byType(CartaoDeMensagem));

    double opacidadeDe(WidgetTester tester, String texto) {
      final camada = find.descendant(
        of: find.ancestor(of: find.text(texto), matching: find.byType(EntradaDaMensagem)),
        matching: find.byType(Opacity),
      );
      return camada.evaluate().isEmpty ? 1 : tester.widget<Opacity>(camada).opacity;
    }

    Future<void> abrirRoladaParaCima(
      WidgetTester tester, {
      Future<Mensagem> Function(String texto, String? respondeA) enviar = semEnvio,
    }) async {
      await tester.pumpWidget(conversa(Future.value(muitas()), aoVivo: chegadas.stream, enviar: enviar));
      await tester.pumpAndSettle();
      await tester.drag(lista, const Offset(0, 1500));
      await tester.pumpAndSettle();
    }

    testWidgets('a mensagem que chega ao vivo entra invisível e 8 dp abaixo do lugar, e assenta em 160 ms', (
      tester,
    ) async {
      await tester.pumpWidget(
        conversa(Future.value([fala('1', 'Ana', 'oi', hojeAs(9, 0))]), aoVivo: chegadas.stream),
      );
      await tester.pumpAndSettle();

      await chegar(tester, 'v1');
      final topoNoInicio = tester.getTopLeft(cartaoDe('viva v1')).dy;
      expect(opacidadeDe(tester, 'viva v1'), 0);

      await tester.pump(Duracoes.entradaDaMensagem);
      expect(opacidadeDe(tester, 'viva v1'), 1);
      expect(topoNoInicio - tester.getTopLeft(cartaoDe('viva v1')).dy, 8);
    });

    testWidgets('as mensagens que já estavam ao abrir a conversa não animam', (tester) async {
      await tester.pumpWidget(
        conversa(
          Future.value([fala('1', 'Ana', 'primeira', hojeAs(9, 0)), fala('2', 'Beto', 'segunda', hojeAs(9, 1))]),
          aoVivo: chegadas.stream,
        ),
      );
      await tester.pump();

      expect(opacidadeDe(tester, 'primeira'), 1);
      expect(opacidadeDe(tester, 'segunda'), 1);
    });

    testWidgets('a que chega depois não mexe nas que já estavam', (tester) async {
      await tester.pumpWidget(
        conversa(Future.value([fala('1', 'Ana', 'oi', hojeAs(9, 0))]), aoVivo: chegadas.stream),
      );
      await tester.pumpAndSettle();
      final antes = tester.getTopLeft(cartaoDe('oi')).dy;

      await chegar(tester, 'v1');

      expect(opacidadeDe(tester, 'oi'), 1);
      expect(tester.getTopLeft(cartaoDe('oi')).dy, lessThan(antes));
    });

    testWidgets('uma segunda mensagem no meio da entrada da primeira não a recria nem a corta', (tester) async {
      await tester.pumpWidget(conversa(Future.value(const []), aoVivo: chegadas.stream));
      await tester.pumpAndSettle();
      await chegar(tester, 'v1');
      await tester.pump(const Duration(milliseconds: 80));
      final antes = opacidadeDe(tester, 'viva v1');

      await chegar(tester, 'v2');

      expect(opacidadeDe(tester, 'viva v1'), allOf(greaterThanOrEqualTo(antes), lessThan(1)));
      expect(opacidadeDe(tester, 'viva v2'), 0);
      await tester.pump(Duracoes.entradaDaMensagem);
      expect(opacidadeDe(tester, 'viva v1'), 1);
      expect(opacidadeDe(tester, 'viva v2'), 1);
    });

    testWidgets('a que já terminou de entrar não entra de novo quando sai da tela e volta', (tester) async {
      await tester.pumpWidget(conversa(Future.value(muitas()), aoVivo: chegadas.stream));
      await tester.pumpAndSettle();
      await chegar(tester, 'v1');
      await tester.pumpAndSettle();
      await tester.drag(lista, const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(find.text('viva v1'), findsNothing);

      await tester.drag(lista, const Offset(0, -9000));
      await tester.pump();

      expect(find.text('viva v1'), findsOneWidget);
      expect(opacidadeDe(tester, 'viva v1'), 1);
    });

    testWidgets('as que chegaram com a lista rolada para cima aparecem inteiras quando se rola até elas', (
      tester,
    ) async {
      await abrirRoladaParaCima(tester);
      chega('v1');
      chega('v2');
      await tester.pumpAndSettle();

      await tester.drag(lista, const Offset(0, -9000));
      await tester.pump();

      expect(find.text('viva v2'), findsOneWidget);
      expect(opacidadeDe(tester, 'viva v1'), 1);
      expect(opacidadeDe(tester, 'viva v2'), 1);
    });

    testWidgets('a que você envia com a lista rolada para cima salta ao fim e entra animada', (tester) async {
      await abrirRoladaParaCima(
        tester,
        enviar: (texto, _) async => fala('m1', 'Pessoa', 'minha', hojeAs(9, 9), autorId: 'eu'),
      );
      await tester.tap(find.byType(EditableText));
      await tester.enterText(find.byType(EditableText), 'minha');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      for (var quadro = 0; quadro < 6 && find.text('minha').evaluate().isEmpty; quadro++) {
        await tester.pump();
      }

      expect(find.text('minha'), findsOneWidget);
      expect(opacidadeDe(tester, 'minha'), lessThan(1));
      await tester.pump(Duracoes.entradaDaMensagem);
      expect(opacidadeDe(tester, 'minha'), 1);
    });

    testWidgets('o painel das mensagens tem cantos de 10 dp e cada mensagem, 8 dp', (tester) async {
      await tester.pumpWidget(
        conversa(Future.value([fala('1', 'Ana', 'oi', hojeAs(9, 0))]), aoVivo: chegadas.stream),
      );
      await tester.pump();

      BorderRadiusGeometry? raioDe(Finder cartao) {
        final caixa = tester.widget<DecoratedBox>(
          find.descendant(of: cartao, matching: find.byType(DecoratedBox)).first,
        );
        return (caixa.decoration as BoxDecoration).borderRadius;
      }

      final daMensagem = find.descendant(of: find.byType(CartaoDeMensagem), matching: find.byType(Cartao));
      expect(raioDe(find.byType(Cartao).first), BorderRadius.circular(10));
      expect(raioDe(daMensagem), BorderRadius.circular(8));
    });
  });

  group('enviar mensagem', () {
    Future<void> digitar(WidgetTester tester, String texto) async {
      await tester.tap(find.byType(EditableText));
      await tester.enterText(find.byType(EditableText), texto);
      await tester.pump();
    }

    String escrito(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).controller.text;

    Finder cartaoDe(String texto) => find.ancestor(of: find.text(texto), matching: find.byType(CartaoDeMensagem));

    testWidgets('a caixa pede a mensagem com o nome do canal', (tester) async {
      await tester.pumpWidget(conversa(Future.value(const [])));
      await tester.pump();

      expect(find.text('Escreva em #geral…'), findsOneWidget);
    });

    testWidgets('Enter manda o texto como foi digitado, limpa a caixa e a mensagem entra no fim da lista', (
      tester,
    ) async {
      final recebidos = <String>[];
      await tester.pumpWidget(
        conversa(
          Future.value([fala('1', 'Ana', 'oi', hojeAs(9, 0))]),
          enviar: (texto, _) async {
            recebidos.add(texto);
            return fala('2', 'Pessoa', 'olá, tudo bem?', hojeAs(9, 1));
          },
        ),
      );
      await tester.pump();

      await digitar(tester, 'olá, tudo bem?');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(recebidos, ['olá, tudo bem?']);
      expect(escrito(tester), '');
      expect(find.text('olá, tudo bem?'), findsOneWidget);
      expect(tester.getTopLeft(cartaoDe('oi')).dy, lessThan(tester.getTopLeft(cartaoDe('olá, tudo bem?')).dy));
    });

    testWidgets('o botão Enviar faz o mesmo que o Enter', (tester) async {
      var envios = 0;
      await tester.pumpWidget(
        conversa(
          Future.value(const []),
          enviar: (texto, _) async {
            envios++;
            return fala('2', 'Pessoa', texto, hojeAs(9, 1));
          },
        ),
      );
      await tester.pump();

      await digitar(tester, 'pelo botão');
      await tester.tap(find.text('Enviar'));
      await tester.pumpAndSettle();

      expect(envios, 1);
      expect(find.text('pelo botão'), findsOneWidget);
      expect(escrito(tester), '');
    });

    testWidgets('a primeira mensagem troca o aviso de conversa vazia', (tester) async {
      await tester.pumpWidget(
        conversa(Future.value(const []), enviar: (texto, _) async => fala('1', 'Pessoa', texto, hojeAs(9, 0))),
      );
      await tester.pump();
      expect(find.text('Esta conversa ainda não tem mensagens.'), findsOneWidget);

      await digitar(tester, 'estreia');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.text('Esta conversa ainda não tem mensagens.'), findsNothing);
      expect(find.text('estreia'), findsOneWidget);
      expect(find.text('O servidor não respondeu como esperado. Tente de novo em instantes.'), findsNothing);
    });

    testWidgets('duas mensagens enviadas em seguida ficam as duas, na ordem do envio', (tester) async {
      var proxima = 0;
      await tester.pumpWidget(
        conversa(
          Future.value(const []),
          enviar: (texto, _) async => fala('${proxima++}', 'Pessoa', texto, hojeAs(9, proxima)),
        ),
      );
      await tester.pump();

      for (final texto in ['primeira enviada', 'segunda enviada']) {
        await digitar(tester, texto);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
      }

      expect(
        tester.getTopLeft(cartaoDe('primeira enviada')).dy,
        lessThan(tester.getTopLeft(cartaoDe('segunda enviada')).dy),
      );
    });

    testWidgets('durante o envio a caixa fica desligada e um segundo Enter não envia de novo', (tester) async {
      var envios = 0;
      final espera = Completer<Mensagem>();
      await tester.pumpWidget(
        conversa(
          Future.value(const []),
          enviar: (texto, _) {
            envios++;
            return espera.future;
          },
        ),
      );
      await tester.pump();

      await digitar(tester, 'devagar');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(envios, 1);
      expect(tester.widget<EditableText>(find.byType(EditableText)).readOnly, isTrue);
      expect(escrito(tester), 'devagar');

      espera.complete(fala('1', 'Pessoa', 'devagar', hojeAs(9, 0)));
      await tester.pumpAndSettle();

      expect(tester.widget<EditableText>(find.byType(EditableText)).readOnly, isFalse);
      expect(escrito(tester), '');
    });

    for (final (erro, texto) in [
      (
        ErroDeAcesso.dadosInvalidos,
        'A mensagem está vazia ou passa de 4000 caracteres. Ajuste o texto e tente de novo.',
      ),
      (ErroDeAcesso.credenciais, 'A sessão terminou. Entre de novo para enviar mensagens.'),
      (ErroDeAcesso.muitasTentativas, 'Muitas mensagens seguidas. Aguarde alguns segundos e tente de novo.'),
      (ErroDeAcesso.semConexao, 'Não foi possível alcançar o servidor. Confira a conexão e tente de novo.'),
      (ErroDeAcesso.servidor, 'O servidor não respondeu como esperado. Tente de novo em instantes.'),
    ]) {
      testWidgets('falha de envio por $erro mostra o motivo, mantém o texto e libera a caixa', (tester) async {
        await tester.pumpWidget(conversa(Future.value(const []), enviar: (_, _) => Future.error(erro)));
        await tester.pump();

        await digitar(tester, 'não perder');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(mensagemDoErroDeEnvio(textosPt, erro), texto);
        expect(find.text(texto), findsOneWidget);
        expect(tester.widget<Text>(find.text(texto)).style?.color, Cores.danger);
        expect(escrito(tester), 'não perder');
        expect(tester.widget<EditableText>(find.byType(EditableText)).readOnly, isFalse);
        expect(find.byType(CartaoDeMensagem), findsNothing);
      });
    }

    testWidgets('erro de tipo desconhecido no envio cai na mensagem do servidor', (tester) async {
      await tester.pumpWidget(conversa(Future.value(const []), enviar: (_, _) => Future.error(StateError('x'))));
      await tester.pump();

      await digitar(tester, 'oi');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.text('O servidor não respondeu como esperado. Tente de novo em instantes.'), findsOneWidget);
    });

    testWidgets('o erro fica entre o cartão e a caixa, é anunciado ao leitor de tela e some no próximo envio', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      var falha = true;
      await tester.pumpWidget(
        conversa(
          Future.value(const []),
          enviar: (texto, _) async {
            if (falha) throw ErroDeAcesso.semConexao;
            return fala('1', 'Pessoa', texto, hojeAs(9, 0));
          },
        ),
      );
      await tester.pump();
      await digitar(tester, 'oi');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      const aviso = 'Não foi possível alcançar o servidor. Confira a conexão e tente de novo.';
      final cartao = tester.getRect(find.byType(Cartao).first);
      final caixa = tester.getRect(find.byType(CaixaDeMensagem));
      final erro = tester.getRect(find.text(aviso));
      expect(erro.top, cartao.bottom + Espacos.rodapeDoDialogo);
      expect(caixa.top, erro.bottom + Espacos.rodapeDoDialogo);
      expect(tester.getSemantics(find.text(aviso)), matchesSemantics(label: aviso, isLiveRegion: true));

      falha = false;
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.text(aviso), findsNothing);
      expect(find.text('oi'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('o envio de um texto que já veio na recarga da lista não aparece duas vezes', (tester) async {
      final enviada = fala('7', 'Pessoa', 'repetida', hojeAs(9, 0));
      await tester.pumpWidget(conversa(Future.value(const []), enviar: (_, _) async => enviada));
      await tester.pump();
      await digitar(tester, 'repetida');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('repetida'), findsOneWidget);

      await tester.pumpWidget(conversa(Future.value([enviada, fala('8', 'Ana', 'depois', hojeAs(9, 2))])));
      await tester.pumpAndSettle();

      expect(find.text('repetida'), findsOneWidget);
      expect(find.text('depois'), findsOneWidget);
    });

    testWidgets('com a lista rolada para cima, enviar leva de volta ao fim para ver a mensagem nova', (tester) async {
      final muitas = [for (var i = 0; i < 60; i++) fala('$i', 'Ana', 'mensagem $i', hojeAs(9, 0))];
      await tester.pumpWidget(
        conversa(Future.value(muitas), enviar: (texto, _) async => fala('99', 'Pessoa', texto, hojeAs(9, 5))),
      );
      await tester.pump();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 6000));
      await tester.pumpAndSettle();
      expect(find.text('mensagem 59'), findsNothing);

      await digitar(tester, 'a mais nova');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      final cartao = tester.getRect(find.byType(Cartao).first);
      expect(find.text('a mais nova'), findsOneWidget);
      expect(tester.getRect(find.text('a mais nova')).bottom, lessThanOrEqualTo(cartao.bottom));
      expect(tester.getRect(find.text('a mais nova')).top, greaterThanOrEqualTo(cartao.top));
    });

    testWidgets('sair da conversa no meio do envio não derruba nada', (tester) async {
      final espera = Completer<Mensagem>();
      await tester.pumpWidget(conversa(Future.value(const []), enviar: (_, _) => espera.future));
      await tester.pump();
      await digitar(tester, 'oi');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      espera.complete(fala('1', 'Pessoa', 'oi', hojeAs(9, 0)));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('sair da conversa no meio de um envio que falha não derruba nada', (tester) async {
      final espera = Completer<Mensagem>();
      await tester.pumpWidget(conversa(Future.value(const []), enviar: (_, _) => espera.future));
      await tester.pump();
      await digitar(tester, 'oi');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      espera.completeError(ErroDeAcesso.servidor);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('falha ao carregar numa coluna larga', () {
    testWidgets('a falha da conversa não passa de 320 dp de largura e fica no topo à esquerda do cartão', (
      tester,
    ) async {
      await tester.pumpWidget(
        conversa(Future<List<Mensagem>>.error(ErroDeAcesso.semConexao)..ignore(), tamanho: const Size(900, 500)),
      );
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(Falha)).width, 320);
      expect(
        tester.getTopLeft(find.byType(Falha)).dx,
        tester.getTopLeft(find.byType(Cartao).first).dx + Espacos.cartaoX,
      );
    });

    testWidgets('numa coluna estreita a falha ocupa o que tem, sem estourar', (tester) async {
      await tester.pumpWidget(
        conversa(Future<List<Mensagem>>.error(ErroDeAcesso.semConexao)..ignore(), tamanho: const Size(200, 500)),
      );
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(Falha)).width, lessThan(200));
      expect(tester.takeException(), isNull);
    });
  });

  group('mensagemDoErroDeExclusao', () {
    test('cada falha tem um texto que diz o que houve e o que fazer', () {
      expect(
        mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.credenciais),
        'A sessão terminou. Entre de novo para apagar mensagens.',
      );
      expect(
        mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.muitasTentativas),
        'Muitas ações seguidas. Aguarde alguns segundos e tente de novo.',
      );
      expect(
        mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.semConexao),
        'Não foi possível alcançar o servidor. Confira a conexão e tente de novo.',
      );
      expect(
        mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.servidor),
        'O servidor não respondeu como esperado. Tente de novo em instantes.',
      );
    });

    test('dados inválidos não fala de e-mail: usa o texto do servidor', () {
      expect(
        mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.dadosInvalidos),
        mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.servidor),
      );
    });
  });

  group('editar e apagar a própria mensagem', () {
    final minha = fala('1', 'Eu', 'meu texto', hojeAs(9, 0), autorId: 'eu');
    final dela = fala('2', 'Ana', 'texto dela', hojeAs(9, 1), autorId: 'ana');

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

    FocusNode foco(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).focusNode;

    String escrito(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).controller.text;

    Future<void> editar(WidgetTester tester, String texto) async {
      await botaoDireito(tester, 'meu texto');
      await escolher(tester, 'Editar');
      await tester.enterText(find.byType(EditableText), texto);
      await tester.pump();
    }

    group('menu', () {
      testWidgets('botão direito na própria mensagem mostra Responder, Editar e Apagar, nessa ordem', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), comOverlay: true));
        await tester.pump();

        await botaoDireito(tester, 'meu texto');

        expect(find.text('Responder'), findsOneWidget);
        expect(find.text('Editar'), findsOneWidget);
        expect(find.text('Apagar'), findsOneWidget);
        expect(tester.getTopLeft(find.text('Responder')).dy, lessThan(tester.getTopLeft(find.text('Editar')).dy));
        expect(tester.getTopLeft(find.text('Editar')).dy, lessThan(tester.getTopLeft(find.text('Apagar')).dy));
      });

      testWidgets('o menu abre onde o botão foi apertado', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha]), comOverlay: true));
        await tester.pump();
        final ponto = tester.getCenter(find.text('meu texto'));

        await tester.tapAt(ponto, buttons: kSecondaryButton);
        await tester.pump();

        expect(tester.getTopLeft(find.byType(IntrinsicWidth)), ponto);
      });

      testWidgets('na mensagem de outra pessoa o menu traz só Responder', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), comOverlay: true));
        await tester.pump();

        await botaoDireito(tester, 'texto dela');

        expect(find.text('Responder'), findsOneWidget);
        expect(find.text('Editar'), findsNothing);
        expect(find.text('Apagar'), findsNothing);
      });

      testWidgets('mensagem sem autor conhecido, como a do bot, também só traz Responder', (tester) async {
        await tester.pumpWidget(
          conversa(Future.value([fala('9', 'Astra', 'aviso do bot', hojeAs(9, 2))]), comOverlay: true),
        );
        await tester.pump();

        await botaoDireito(tester, 'aviso do bot');

        expect(find.text('Responder'), findsOneWidget);
        expect(find.text('Editar'), findsNothing);
      });

      testWidgets('mensagem que chegou ao vivo, minha, também abre o menu', (tester) async {
        final chegadas = StreamController<MensagemAoVivo>();
        addTearDown(chegadas.close);
        await tester.pumpWidget(conversa(Future.value(const []), aoVivo: chegadas.stream, comOverlay: true));
        await tester.pump();
        chegadas.add(MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.nova, mensagem: minha));
        await tester.pumpAndSettle();

        await botaoDireito(tester, 'meu texto');

        expect(find.text('Editar'), findsOneWidget);
      });

      testWidgets('Tab chega à mensagem própria e Enter abre o menu embaixo dela', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), comOverlay: true));
        await tester.pump();
        FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(foco(tester).hasFocus, isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();

        expect(find.text('Editar'), findsOneWidget);
        final cartao = tester.getRect(
          find.ancestor(of: find.text('meu texto'), matching: find.byType(CartaoDeMensagem)),
        );
        expect(tester.getTopLeft(find.byType(IntrinsicWidth)), cartao.bottomLeft);
      });
    });

    group('editar', () {
      testWidgets('Editar põe o texto na caixa, com o cursor no fim, a faixa e o botão Salvar, e foca a caixa', (
        tester,
      ) async {
        await tester.pumpWidget(conversa(Future.value([minha]), comOverlay: true, rascunho: 'rascunho'));
        await tester.pump();

        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Editar');

        expect(escrito(tester), 'meu texto');
        expect(
          tester.widget<EditableText>(find.byType(EditableText)).controller.selection,
          const TextSelection.collapsed(offset: 9),
        );
        expect(find.text('Editando mensagem'), findsOneWidget);
        expect(find.widgetWithText(Botao, 'Salvar'), findsOneWidget);
        expect(foco(tester).hasPrimaryFocus, isTrue);
      });

      testWidgets('Enter salva: pede a edição pelo id, mostra o texto novo com a marca editada e devolve o rascunho', (
        tester,
      ) async {
        final pedidos = <(String, String)>[];
        await tester.pumpWidget(
          conversa(
            Future.value([minha, dela]),
            comOverlay: true,
            rascunho: 'rascunho',
            editar: (mensagem, texto) async {
              pedidos.add((mensagem, texto));
              return texto.trim();
            },
          ),
        );
        await tester.pump();

        await editar(tester, 'texto novo');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(pedidos, [('1', 'texto novo')]);
        expect(find.text('texto novo'), findsOneWidget);
        expect(find.text('meu texto'), findsNothing);
        expect(find.text('editada'), findsOneWidget);
        expect(find.text('Editando mensagem'), findsNothing);
        expect(escrito(tester), 'rascunho');
        expect(find.widgetWithText(Botao, 'Enviar'), findsOneWidget);
      });

      testWidgets('o texto salvo é o que o servidor devolveu, não o que foi digitado', (tester) async {
        await tester.pumpWidget(
          conversa(Future.value([minha]), comOverlay: true, editar: (mensagem, texto) async => 'aparado'),
        );
        await tester.pump();

        await editar(tester, '  com espaços  ');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(find.text('aparado'), findsOneWidget);
      });

      testWidgets('o botão Salvar também salva', (tester) async {
        await tester.pumpWidget(
          conversa(Future.value([minha]), comOverlay: true, editar: (mensagem, texto) async => texto),
        );
        await tester.pump();

        await editar(tester, 'pelo botão');
        await tester.tap(find.widgetWithText(Botao, 'Salvar'));
        await tester.pumpAndSettle();

        expect(find.text('pelo botão'), findsOneWidget);
      });

      testWidgets('Esc cancela: o texto da mensagem não muda e a caixa volta ao rascunho', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha]), comOverlay: true, rascunho: 'rascunho'));
        await tester.pump();

        await editar(tester, 'desisti');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(Duracoes.saidaDaFaixa * 2);

        expect(find.text('meu texto'), findsOneWidget);
        expect(find.text('editada'), findsNothing);
        expect(find.text('Editando mensagem'), findsNothing);
        expect(escrito(tester), 'rascunho');
        expect(foco(tester).hasPrimaryFocus, isTrue);
      });

      testWidgets('o botão Cancelar da faixa também cancela', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha]), comOverlay: true));
        await tester.pump();
        await editar(tester, 'desisti');

        await tester.tap(find.widgetWithText(Botao, 'Cancelar'));
        await tester.pump();
        await tester.pump(Duracoes.saidaDaFaixa * 2);

        expect(find.text('Editando mensagem'), findsNothing);
        expect(escrito(tester), '');
        expect(foco(tester).hasPrimaryFocus, isTrue);
      });

      testWidgets('Esc durante o salvamento e outra edição em seguida: a resposta atrasada não derruba a nova edição', (
        tester,
      ) async {
        final resposta = Completer<String>();
        final segunda = fala('3', 'Eu', 'segunda minha', hojeAs(9, 2), autorId: 'eu');
        await tester.pumpWidget(
          conversa(
            Future.value([minha, segunda]),
            comOverlay: true,
            rascunho: 'rascunho',
            editar: (mensagem, texto) => resposta.future,
          ),
        );
        await tester.pump();
        await editar(tester, 'texto novo');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await botaoDireito(tester, 'segunda minha');
        await escolher(tester, 'Editar');

        resposta.complete('texto novo');
        await tester.pumpAndSettle();

        expect(find.text('Editando mensagem'), findsOneWidget);
        expect(escrito(tester), 'segunda minha');
        expect(find.text('texto novo'), findsOneWidget);
      });

      testWidgets('falha ao salvar: mostra o erro, mantém o texto digitado e continua editando', (tester) async {
        var falha = true;
        await tester.pumpWidget(
          conversa(
            Future.value([minha]),
            comOverlay: true,
            editar: (mensagem, texto) async {
              if (falha) throw ErroDeAcesso.semConexao;
              return texto;
            },
          ),
        );
        await tester.pump();
        await editar(tester, 'tentativa');

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(find.text(mensagemDoErroDeEnvio(textosPt, ErroDeAcesso.semConexao)), findsOneWidget);
        expect(escrito(tester), 'tentativa');
        expect(find.text('Editando mensagem'), findsOneWidget);
        expect(find.text('meu texto'), findsOneWidget);

        falha = false;
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(find.text('tentativa'), findsOneWidget);
        expect(find.text(mensagemDoErroDeEnvio(textosPt, ErroDeAcesso.semConexao)), findsNothing);
      });

      testWidgets('editar de novo parte do texto já salvo, não do original', (tester) async {
        await tester.pumpWidget(
          conversa(Future.value([minha]), comOverlay: true, editar: (mensagem, texto) async => texto),
        );
        await tester.pump();
        await editar(tester, 'primeira edição');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        await botaoDireito(tester, 'primeira edição');
        await escolher(tester, 'Editar');

        expect(escrito(tester), 'primeira edição');
      });

      testWidgets('editar outra mensagem durante a edição não perde o rascunho original', (tester) async {
        final segunda = fala('3', 'Eu', 'segunda minha', hojeAs(9, 2), autorId: 'eu');
        await tester.pumpWidget(
          conversa(Future.value([minha, segunda]), comOverlay: true, rascunho: 'rascunho', editar: (m, t) async => t),
        );
        await tester.pump();
        await editar(tester, 'meio caminho');

        await botaoDireito(tester, 'segunda minha');
        await escolher(tester, 'Editar');
        expect(escrito(tester), 'segunda minha');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();

        expect(escrito(tester), 'rascunho');
      });

      testWidgets('uma mensagem editada vinda do servidor já mostra a marca', (tester) async {
        await tester.pumpWidget(
          conversa(Future.value([fala('5', 'Ana', 'velha', hojeAs(9, 0), editada: true)]), comOverlay: true),
        );
        await tester.pump();

        expect(find.text('editada'), findsOneWidget);
      });

      testWidgets('a edição acontece na caixa de baixo: o cartão da mensagem não muda de tamanho enquanto se digita', (
        tester,
      ) async {
        await tester.pumpWidget(conversa(Future.value([minha]), comOverlay: true));
        await tester.pump();
        final cartao = find.byType(CartaoDeMensagem);
        final antes = tester.getSize(cartao);

        await editar(tester, 'um texto bem mais comprido que o original,\npara ocupar várias linhas\nna caixa');

        expect(find.text('meu texto'), findsOneWidget);
        expect(tester.getSize(cartao), antes);
        expect(find.text('Editando mensagem'), findsOneWidget);
      });
    });

    group('apagar', () {
      testWidgets('Apagar abre o diálogo de confirmação e não apaga ainda', (tester) async {
        var apagadas = 0;
        await tester.pumpWidget(
          conversa(Future.value([minha]), comOverlay: true, apagar: (mensagem) async => apagadas++),
        );
        await tester.pump();

        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Apagar');

        expect(find.text('Apagar mensagem'), findsOneWidget);
        expect(find.text('Ela some para todos e não pode ser desfeita.'), findsOneWidget);
        expect(apagadas, 0);
        expect(find.text('meu texto'), findsOneWidget);
      });

      testWidgets('Cancelar fecha o diálogo e a mensagem fica, sem chamar o núcleo', (tester) async {
        var apagadas = 0;
        await tester.pumpWidget(
          conversa(Future.value([minha]), comOverlay: true, apagar: (mensagem) async => apagadas++),
        );
        await tester.pump();
        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Apagar');

        await tester.tap(find.widgetWithText(Botao, 'Cancelar'));
        await tester.pumpAndSettle();

        expect(find.text('Apagar mensagem'), findsNothing);
        expect(find.text('meu texto'), findsOneWidget);
        expect(apagadas, 0);
      });

      testWidgets('confirmar apaga pelo id e a mensagem some da lista', (tester) async {
        final apagadas = <String>[];
        await tester.pumpWidget(
          conversa(Future.value([minha, dela]), comOverlay: true, apagar: (mensagem) async => apagadas.add(mensagem)),
        );
        await tester.pump();
        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Apagar');

        await tester.tap(find.widgetWithText(Botao, 'Apagar'));
        await tester.pumpAndSettle();

        expect(apagadas, ['1']);
        expect(find.text('meu texto'), findsNothing);
        expect(find.text('texto dela'), findsOneWidget);
        expect(find.text('Apagar mensagem'), findsNothing);
      });

      testWidgets('falha ao apagar mostra o erro e a mensagem continua', (tester) async {
        await tester.pumpWidget(
          conversa(
            Future.value([minha]),
            comOverlay: true,
            apagar: (mensagem) => Future.error(ErroDeAcesso.credenciais),
          ),
        );
        await tester.pump();
        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Apagar');

        await tester.tap(find.widgetWithText(Botao, 'Apagar'));
        await tester.pumpAndSettle();

        expect(find.text(mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.credenciais)), findsOneWidget);
        expect(find.text('meu texto'), findsOneWidget);
      });

      testWidgets('erro que não é de acesso vira o texto do servidor', (tester) async {
        await tester.pumpWidget(
          conversa(Future.value([minha]), comOverlay: true, apagar: (mensagem) => Future.error(StateError('x'))),
        );
        await tester.pump();
        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Apagar');

        await tester.tap(find.widgetWithText(Botao, 'Apagar'));
        await tester.pumpAndSettle();

        expect(find.text(mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.servidor)), findsOneWidget);
      });

      testWidgets('o erro de exclusão some quando o próximo envio começa', (tester) async {
        await tester.pumpWidget(
          conversa(
            Future.value([minha]),
            comOverlay: true,
            apagar: (mensagem) => Future.error(ErroDeAcesso.semConexao),
            enviar: (texto, _) async => fala('7', 'Eu', texto, hojeAs(9, 3), autorId: 'eu'),
          ),
        );
        await tester.pump();
        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Apagar');
        await tester.tap(find.widgetWithText(Botao, 'Apagar'));
        await tester.pumpAndSettle();
        expect(find.text(mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.semConexao)), findsOneWidget);

        await tester.enterText(find.byType(EditableText), 'outra');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(find.text(mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.semConexao)), findsNothing);
      });

      Future<void> falharAoApagar(WidgetTester tester) async {
        await tester.pumpWidget(
          conversa(
            Future.value([minha, dela]),
            comOverlay: true,
            apagar: (mensagem) => Future.error(ErroDeAcesso.semConexao),
            editar: (mensagem, texto) => Future.error(ErroDeAcesso.semConexao),
          ),
        );
        await tester.pump();
        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Apagar');
        await tester.tap(find.widgetWithText(Botao, 'Apagar'));
        await tester.pumpAndSettle();
        expect(find.text(mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.semConexao)), findsOneWidget);
      }

      testWidgets('o erro de exclusão some quando começa uma resposta', (tester) async {
        await falharAoApagar(tester);

        await botaoDireito(tester, 'texto dela');
        await escolher(tester, 'Responder');

        expect(find.text(mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.semConexao)), findsNothing);
      });

      testWidgets('o erro de exclusão some quando começa uma edição', (tester) async {
        await falharAoApagar(tester);

        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Editar');

        expect(find.text(mensagemDoErroDeExclusao(textosPt, ErroDeAcesso.semConexao)), findsNothing);
      });

      testWidgets('o erro ao salvar some quando a edição é cancelada', (
        tester,
      ) async {
        await falharAoApagar(tester);
        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Editar');
        await tester.enterText(find.byType(EditableText), 'tentativa');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        final erro = find.text(mensagemDoErroDeEnvio(textosPt, ErroDeAcesso.semConexao));
        expect(erro, findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(Duracoes.saidaDaFaixa * 2);

        expect(erro, findsNothing);
        expect(find.text('Editando mensagem'), findsNothing);
      });

      testWidgets('o foco volta à caixa de mensagem depois de cancelar', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha]), comOverlay: true));
        await tester.pump();
        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Apagar');

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(foco(tester).hasPrimaryFocus, isTrue);
      });
    });

    group('ao vivo', () {
      late StreamController<MensagemAoVivo> chegadas;

      setUp(() => chegadas = StreamController<MensagemAoVivo>());
      tearDown(() => chegadas.close());

      MensagemAoVivo edicao(String id, String texto, {String canal = 'c1'}) => MensagemAoVivo(
        canal: canal,
        tipo: TipoDeAviso.editada,
        mensagem: Mensagem(
          id: id,
          autor: '',
          autorId: '',
          conteudo: texto,
          criadaEm: '',
          editada: true,
          fixada: false,
          anexos: [],
        ),
      );

      MensagemAoVivo remocao(String id, {String canal = 'c1'}) => MensagemAoVivo(
        canal: canal,
        tipo: TipoDeAviso.apagada,
        mensagem: Mensagem(
          id: id,
          autor: '',
          autorId: '',
          conteudo: '',
          criadaEm: '',
          editada: false,
          fixada: false,
          anexos: [],
        ),
      );

      testWidgets('edição de outra pessoa troca o texto e acende a marca, mantendo autor e hora', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), aoVivo: chegadas.stream, comOverlay: true));
        await tester.pump();

        chegadas.add(edicao('2', 'ela mudou de ideia'));
        await tester.pumpAndSettle();

        expect(find.text('ela mudou de ideia'), findsOneWidget);
        expect(find.text('texto dela'), findsNothing);
        expect(find.text('editada'), findsOneWidget);
        expect(find.text('Ana'), findsOneWidget);
        expect(find.text('09:01'), findsOneWidget);
      });

      testWidgets('edição de mensagem que chegou ao vivo também vale', (tester) async {
        await tester.pumpWidget(conversa(Future.value(const []), aoVivo: chegadas.stream, comOverlay: true));
        await tester.pump();
        chegadas.add(MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.nova, mensagem: dela));
        await tester.pumpAndSettle();

        chegadas.add(edicao('2', 'depois'));
        await tester.pumpAndSettle();

        expect(find.text('depois'), findsOneWidget);
        expect(find.text('texto dela'), findsNothing);
      });

      testWidgets('remoção tira a mensagem da lista', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), aoVivo: chegadas.stream, comOverlay: true));
        await tester.pump();

        chegadas.add(remocao('2'));
        await tester.pumpAndSettle();

        expect(find.text('texto dela'), findsNothing);
        expect(find.text('meu texto'), findsOneWidget);
      });

      testWidgets('a mensagem removida não volta quando a recuperação reemite a mesma id', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), aoVivo: chegadas.stream, comOverlay: true));
        await tester.pump();
        chegadas.add(remocao('2'));
        await tester.pumpAndSettle();

        chegadas.add(MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.nova, mensagem: dela));
        await tester.pumpAndSettle();

        expect(find.text('texto dela'), findsNothing);
      });

      testWidgets('aviso de outro canal é ignorado', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), aoVivo: chegadas.stream, comOverlay: true));
        await tester.pump();

        chegadas.add(edicao('2', 'em outro canal', canal: 'c9'));
        chegadas.add(remocao('1', canal: 'c9'));
        await tester.pumpAndSettle();

        expect(find.text('texto dela'), findsOneWidget);
        expect(find.text('meu texto'), findsOneWidget);
      });

      testWidgets('aviso de id que a lista não tem não derruba nada', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha]), aoVivo: chegadas.stream, comOverlay: true));
        await tester.pump();

        chegadas.add(edicao('999', 'ninguém'));
        chegadas.add(remocao('999'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('meu texto'), findsOneWidget);
      });

      testWidgets('remover a mensagem que está sendo editada encerra a edição e devolve o rascunho', (tester) async {
        await tester.pumpWidget(
          conversa(Future.value([minha]), aoVivo: chegadas.stream, comOverlay: true, rascunho: 'rascunho'),
        );
        await tester.pump();
        await editar(tester, 'no meio da edição');

        chegadas.add(remocao('1'));
        await tester.pumpAndSettle();

        expect(find.text('Editando mensagem'), findsNothing);
        expect(escrito(tester), 'rascunho');
        expect(find.text('meu texto'), findsNothing);
      });

      testWidgets('edição vinda de outro aparelho com o menu aberto: Editar já traz o texto novo', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha]), aoVivo: chegadas.stream, comOverlay: true));
        await tester.pump();
        await botaoDireito(tester, 'meu texto');

        chegadas.add(edicao('1', 'versão de outro aparelho'));
        await tester.pump();
        await escolher(tester, 'Editar');

        expect(escrito(tester), 'versão de outro aparelho');
      });

      testWidgets('edição vinda de fora durante a minha edição não mexe no que estou digitando', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha]), aoVivo: chegadas.stream, comOverlay: true));
        await tester.pump();
        await editar(tester, 'minha versão');

        chegadas.add(edicao('1', 'versão de outro aparelho'));
        await tester.pumpAndSettle();

        expect(escrito(tester), 'minha versão');
        expect(find.text('versão de outro aparelho'), findsOneWidget);
      });
    });

    group('responder', () {
      late StreamController<MensagemAoVivo> chegadas;
      const original = Referencia(id: '2', autor: 'Ana', resumo: 'texto dela');

      setUp(() => chegadas = StreamController<MensagemAoVivo>.broadcast());
      tearDown(() => chegadas.close());

      Future<void> responderA(WidgetTester tester, String texto) async {
        await botaoDireito(tester, texto);
        await escolher(tester, 'Responder');
        await tester.pumpAndSettle();
      }

      Future<void> enviarTexto(WidgetTester tester, String texto) async {
        await tester.enterText(find.byType(EditableText), texto);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
      }

      Finder botao(String rotulo) => find.widgetWithText(Botao, rotulo);

      String miniCartao(WidgetTester tester) => tester
          .widget<RichText>(find.descendant(of: find.byType(MiniCartaoDeReferencia), matching: find.byType(RichText)))
          .text
          .toPlainText();

      testWidgets('Responder abre a faixa com o nome, mantém o botão Enviar e leva o foco à caixa', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), comOverlay: true));
        await tester.pump();

        await responderA(tester, 'texto dela');

        expect(find.text('Respondendo a Ana'), findsOneWidget);
        expect(botao('Enviar'), findsOneWidget);
        expect(botao('Salvar'), findsNothing);
        expect(botao('Cancelar'), findsOneWidget);
        expect(foco(tester).hasPrimaryFocus, isTrue);
      });

      testWidgets('o que já estava escrito continua na caixa ao começar a resposta', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), comOverlay: true, rascunho: 'a meio'));
        await tester.pump();

        await responderA(tester, 'texto dela');

        expect(escrito(tester), 'a meio');
      });

      testWidgets('enviar leva o id da mensagem respondida, fecha a faixa e o envio seguinte vai sem resposta', (
        tester,
      ) async {
        final envios = <(String, String?)>[];
        await tester.pumpWidget(
          conversa(
            Future.value([minha, dela]),
            comOverlay: true,
            enviar: (texto, respondeA) async {
              envios.add((texto, respondeA));
              return fala('${10 + envios.length}', 'Eu', texto, hojeAs(9, 10 + envios.length), autorId: 'eu');
            },
          ),
        );
        await tester.pump();
        await responderA(tester, 'texto dela');

        await enviarTexto(tester, 'concordo');
        expect(find.text('Respondendo a Ana'), findsNothing);
        await enviarTexto(tester, 'outra coisa');

        expect(envios, [('concordo', '2'), ('outra coisa', null)]);
      });

      testWidgets('Cancelar fecha a faixa e o envio vai sem resposta', (tester) async {
        final envios = <(String, String?)>[];
        await tester.pumpWidget(
          conversa(
            Future.value([minha, dela]),
            comOverlay: true,
            enviar: (texto, respondeA) async {
              envios.add((texto, respondeA));
              return fala('11', 'Eu', texto, hojeAs(9, 11), autorId: 'eu');
            },
          ),
        );
        await tester.pump();
        await responderA(tester, 'texto dela');

        await tester.tap(botao('Cancelar'));
        await tester.pumpAndSettle();
        await enviarTexto(tester, 'solta');

        expect(find.text('Respondendo a Ana'), findsNothing);
        expect(envios, [('solta', null)]);
      });

      testWidgets('Esc fecha a faixa de resposta', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), comOverlay: true));
        await tester.pump();
        await responderA(tester, 'texto dela');

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(find.text('Respondendo a Ana'), findsNothing);
      });

      testWidgets('falha no envio mantém a resposta e o texto para tentar de novo', (tester) async {
        await tester.pumpWidget(
          conversa(
            Future.value([minha, dela]),
            comOverlay: true,
            enviar: (texto, respondeA) => Future.error(ErroDeAcesso.semConexao),
          ),
        );
        await tester.pump();
        await responderA(tester, 'texto dela');

        await enviarTexto(tester, 'não foi');

        expect(find.text('Respondendo a Ana'), findsOneWidget);
        expect(escrito(tester), 'não foi');
      });

      testWidgets('responder no meio de uma edição cancela a edição, devolve o rascunho e abre a resposta', (
        tester,
      ) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), comOverlay: true, rascunho: 'rascunho'));
        await tester.pump();
        await editar(tester, 'a meio da edição');
        expect(find.text('Editando mensagem'), findsOneWidget);

        await responderA(tester, 'texto dela');

        expect(find.text('Editando mensagem'), findsNothing);
        expect(find.text('Respondendo a Ana'), findsOneWidget);
        expect(botao('Enviar'), findsOneWidget);
        expect(escrito(tester), 'rascunho');
      });

      testWidgets('editar no meio de uma resposta troca a faixa, e cancelar a edição não traz a resposta de volta', (
        tester,
      ) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), comOverlay: true));
        await tester.pump();
        await responderA(tester, 'texto dela');

        await botaoDireito(tester, 'meu texto');
        await escolher(tester, 'Editar');
        await tester.pumpAndSettle();
        expect(find.text('Editando mensagem'), findsOneWidget);
        expect(find.text('Respondendo a Ana'), findsNothing);
        await tester.tap(botao('Cancelar'));
        await tester.pumpAndSettle();

        expect(find.text('Respondendo a Ana'), findsNothing);
        expect(find.text('Editando mensagem'), findsNothing);
      });

      testWidgets('a mensagem respondida apagada ao vivo fecha a faixa', (tester) async {
        await tester.pumpWidget(
          conversa(Future.value([minha, dela]), aoVivo: chegadas.stream, comOverlay: true),
        );
        await tester.pump();
        await responderA(tester, 'texto dela');

        chegadas.add(
          MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.apagada, mensagem: fala('2', '', '', hojeAs(9, 1))),
        );
        await tester.pumpAndSettle();

        expect(find.text('Respondendo a Ana'), findsNothing);
      });

      testWidgets('dá para responder à própria mensagem', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela]), comOverlay: true));
        await tester.pump();

        await responderA(tester, 'meu texto');

        expect(find.text('Respondendo a Eu'), findsOneWidget);
      });

      testWidgets('a resposta mostra o mini-cartão com o autor e o resumo do original', (tester) async {
        final resposta = fala('3', 'Eu', 'concordo', hojeAs(9, 2), autorId: 'eu', respondeA: original);
        await tester.pumpWidget(conversa(Future.value([dela, resposta])));
        await tester.pump();

        expect(find.byType(MiniCartaoDeReferencia), findsOneWidget);
        expect(miniCartao(tester), 'Ana  texto dela');
      });

      testWidgets('mensagem sem referência não tem mini-cartão', (tester) async {
        await tester.pumpWidget(conversa(Future.value([minha, dela])));
        await tester.pump();

        expect(find.byType(MiniCartaoDeReferencia), findsNothing);
      });

      testWidgets('original apagado no servidor chega com resumo vazio e aparece como Mensagem apagada', (
        tester,
      ) async {
        const vazio = Referencia(id: '2', autor: 'Ana', resumo: '');
        final resposta = fala('3', 'Eu', 'concordo', hojeAs(9, 2), autorId: 'eu', respondeA: vazio);
        await tester.pumpWidget(conversa(Future.value([resposta])));
        await tester.pump();

        expect(miniCartao(tester), 'Ana  Mensagem apagada');
      });

      for (final (tipo, texto) in [
        (AnexoDoOriginal.imagem, 'Imagem'),
        (AnexoDoOriginal.gif, 'GIF'),
        (AnexoDoOriginal.arquivo, 'Arquivo'),
      ]) {
        testWidgets('original só com anexo ($tipo) chega com resumo vazio e aparece como $texto', (tester) async {
          final sem = Referencia(id: '2', autor: 'Ana', resumo: '', anexoDoOriginal: tipo);
          final resposta = fala('3', 'Eu', 'concordo', hojeAs(9, 2), autorId: 'eu', respondeA: sem);
          await tester.pumpWidget(conversa(Future.value([resposta])));
          await tester.pump();

          expect(miniCartao(tester), 'Ana  $texto');
        });
      }

      testWidgets('original só com anexo apagado ao vivo volta a aparecer como Mensagem apagada', (tester) async {
        const sem = Referencia(id: '2', autor: 'Ana', resumo: '', anexoDoOriginal: AnexoDoOriginal.imagem);
        final resposta = fala('3', 'Eu', 'concordo', hojeAs(9, 2), autorId: 'eu', respondeA: sem);
        await tester.pumpWidget(conversa(Future.value([resposta]), aoVivo: chegadas.stream));
        await tester.pump();
        expect(miniCartao(tester), 'Ana  Imagem');

        chegadas.add(
          MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.apagada, mensagem: fala('2', '', '', hojeAs(9, 1))),
        );
        await tester.pumpAndSettle();

        expect(miniCartao(tester), 'Ana  Mensagem apagada');
      });

      testWidgets('original com texto e anexo mostra o texto, não o tipo do anexo', (tester) async {
        const com = Referencia(id: '2', autor: 'Ana', resumo: 'olha isto', anexoDoOriginal: AnexoDoOriginal.gif);
        final resposta = fala('3', 'Eu', 'concordo', hojeAs(9, 2), autorId: 'eu', respondeA: com);
        await tester.pumpWidget(conversa(Future.value([resposta])));
        await tester.pump();

        expect(miniCartao(tester), 'Ana  olha isto');
      });

      testWidgets('original apagado ao vivo troca o resumo da resposta que já está na tela', (tester) async {
        final resposta = fala('3', 'Eu', 'concordo', hojeAs(9, 2), autorId: 'eu', respondeA: original);
        await tester.pumpWidget(conversa(Future.value([dela, resposta]), aoVivo: chegadas.stream));
        await tester.pump();
        expect(miniCartao(tester), 'Ana  texto dela');

        chegadas.add(
          MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.apagada, mensagem: fala('2', '', '', hojeAs(9, 1))),
        );
        await tester.pumpAndSettle();

        expect(miniCartao(tester), 'Ana  Mensagem apagada');
      });

      testWidgets('resposta que chega ao vivo já vem com o mini-cartão', (tester) async {
        await tester.pumpWidget(conversa(Future.value([dela]), aoVivo: chegadas.stream));
        await tester.pump();

        chegadas.add(
          MensagemAoVivo(
            canal: 'c1',
            tipo: TipoDeAviso.nova,
            mensagem: fala('3', 'Beto', 'também acho', hojeAs(9, 2), autorId: 'beto', respondeA: original),
          ),
        );
        await tester.pumpAndSettle();

        expect(miniCartao(tester), 'Ana  texto dela');
      });

      testWidgets('editar uma resposta mantém a referência no cartão', (tester) async {
        final resposta = fala('3', 'Eu', 'concordo', hojeAs(9, 2), autorId: 'eu', respondeA: original);
        await tester.pumpWidget(conversa(Future.value([dela, resposta]), aoVivo: chegadas.stream));
        await tester.pump();

        chegadas.add(
          const MensagemAoVivo(
            canal: 'c1',
            tipo: TipoDeAviso.editada,
            mensagem: Mensagem(
              id: '3',
              autor: '',
              autorId: '',
              conteudo: 'concordo muito',
              criadaEm: '',
              editada: true,
              fixada: false,
              anexos: [],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('concordo muito'), findsOneWidget);
        expect(miniCartao(tester), 'Ana  texto dela');
      });
    });

    group('rascunho e foco', () {
      testWidgets('a caixa abre com o rascunho recebido, o cursor no fim e o foco nela', (tester) async {
        await tester.pumpWidget(conversa(Future.value(const []), rascunho: 'em andamento'));
        await tester.pump();

        expect(escrito(tester), 'em andamento');
        expect(
          tester.widget<EditableText>(find.byType(EditableText)).controller.selection,
          const TextSelection.collapsed(offset: 12),
        );
        expect(foco(tester).hasPrimaryFocus, isTrue);
      });

      testWidgets('ao sair da conversa entrega o que estava escrito', (tester) async {
        final guardados = <String>[];
        await tester.pumpWidget(conversa(Future.value(const []), guardarRascunho: guardados.add));
        await tester.pump();
        await tester.enterText(find.byType(EditableText), 'deixei pela metade');
        await tester.pump();

        await tester.pumpWidget(const SizedBox());

        expect(guardados, ['deixei pela metade']);
      });

      testWidgets('ao sair no meio de uma edição entrega o rascunho, não o texto da mensagem', (tester) async {
        final guardados = <String>[];
        await tester.pumpWidget(
          conversa(Future.value([minha]), comOverlay: true, rascunho: 'rascunho', guardarRascunho: guardados.add),
        );
        await tester.pump();
        await editar(tester, 'a meio da edição');

        await tester.pumpWidget(const SizedBox());

        expect(guardados, ['rascunho']);
      });

      testWidgets('depois de enviar, o que fica guardado é a caixa vazia', (tester) async {
        final guardados = <String>[];
        await tester.pumpWidget(
          conversa(
            Future.value(const []),
            guardarRascunho: guardados.add,
            enviar: (texto, _) async => fala('1', 'Eu', texto, hojeAs(9, 0), autorId: 'eu'),
          ),
        );
        await tester.pump();
        await tester.enterText(find.byType(EditableText), 'enviada');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        await tester.pumpWidget(const SizedBox());

        expect(guardados, ['']);
      });
    });
  });

  group('pulo para a mensagem original', () {
    const original = Referencia(id: 'm10', autor: 'Ana', resumo: 'texto 10');
    final historia = [for (var i = 0; i < 40; i++) fala('m$i', 'Ana', 'texto $i', hojeAs(8, i))];
    final resposta = fala('r', 'Beto', 'resposta', hojeAs(9, 0), respondeA: original);

    Finder cartaoDe(String id) => find.byKey(ValueKey(id));

    Color? fundoDe(WidgetTester tester, String id) {
      final cartao = find.descendant(of: cartaoDe(id), matching: find.byType(Cartao)).first;
      final caixa = tester.widget<DecoratedBox>(find.descendant(of: cartao, matching: find.byType(DecoratedBox)).first);
      return (caixa.decoration as BoxDecoration).color;
    }

    Future<void> chegar(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 1));
    }

    Finder miniCartao() => find.byType(MiniCartaoDeReferencia);

    VoidCallback? pulo(WidgetTester tester) =>
        tester.widget<MiniCartaoDeReferencia>(miniCartao()).referencia.aoIrParaOriginal;

    testWidgets('tocar na referência leva ao original, que fica no meio da lista e sobe um degrau', (tester) async {
      await tester.pumpWidget(conversa(Future.value([...historia, resposta])));
      await tester.pump();
      expect(cartaoDe('m10'), findsNothing);
      expect(fundoDe(tester, 'r'), Cores.raised);

      await tester.tap(miniCartao());
      await chegar(tester);

      final lista = tester.getRect(find.byType(Cartao).first);
      expect(tester.getCenter(cartaoDe('m10')).dy, closeTo(lista.center.dy, 2));
      expect(fundoDe(tester, 'm10'), Cores.overlay);
      expect(fundoDe(tester, 'm11'), Cores.raised);
    });

    testWidgets('o degrau some 1,2 s depois e o cartão volta ao que era', (tester) async {
      await tester.pumpWidget(conversa(Future.value([...historia, resposta])));
      await tester.pump();

      await tester.tap(miniCartao());
      await chegar(tester);
      await tester.pump(Duracoes.destaqueDaMensagem);
      await tester.pump(Duracoes.estado);

      expect(fundoDe(tester, 'm10'), Cores.raised);
    });

    group('original já à vista', () {
      const proxima = Referencia(id: 'm11', autor: 'Ana', resumo: 'texto 11');
      final curta = [for (var i = 0; i < 14; i++) fala('m$i', 'Ana', 'texto $i', hojeAs(8, i))];
      final respostaCurta = fala('r', 'Beto', 'resposta', hojeAs(9, 0), respondeA: proxima);

      Future<void> tocar(WidgetTester tester, {required bool semMovimento}) async {
        await tester.pumpWidget(conversa(Future.value([...curta, respostaCurta]), semMovimento: semMovimento));
        await tester.pump();
        expect(cartaoDe('m11'), findsOneWidget);
        await tester.tap(miniCartao());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump(const Duration(milliseconds: 1));
      }

      testWidgets('com movimento a rolagem ainda está a caminho e o degrau não subiu', (tester) async {
        await tocar(tester, semMovimento: false);

        final lista = tester.getRect(find.byType(Cartao).first);
        expect(tester.getCenter(cartaoDe('m11')).dy, isNot(closeTo(lista.center.dy, 2)));
        expect(fundoDe(tester, 'm11'), Cores.raised);
        await tester.pumpAndSettle();
        await tester.pump(Duracoes.destaqueDaMensagem);
      });

      testWidgets('com movimento reduzido a mensagem já está no meio e com o degrau, sem transição', (tester) async {
        await tocar(tester, semMovimento: true);

        final lista = tester.getRect(find.byType(Cartao).first);
        expect(tester.getCenter(cartaoDe('m11')).dy, closeTo(lista.center.dy, 2));
        expect(fundoDe(tester, 'm11'), Cores.overlay);
        await tester.pump(Duracoes.destaqueDaMensagem);
      });
    });

    testWidgets('original que não está carregado não é alvo: a referência não leva a lugar nenhum', (tester) async {
      const fora = Referencia(id: 'antiga', autor: 'Ana', resumo: 'bem antiga');
      await tester.pumpWidget(
        conversa(Future.value([...historia, fala('r', 'Beto', 'resposta', hojeAs(9, 0), respondeA: fora)])),
      );
      await tester.pump();

      expect(pulo(tester), isNull);
      final antes = tester.getTopLeft(cartaoDe('r'));
      await tester.tap(miniCartao());
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(cartaoDe('r')), antes);
    });

    testWidgets('original apagado deixa de ser alvo, mesmo ainda carregado', (tester) async {
      final chegadas = StreamController<MensagemAoVivo>.broadcast();
      addTearDown(chegadas.close);
      await tester.pumpWidget(conversa(Future.value([...historia, resposta]), aoVivo: chegadas.stream));
      await tester.pump();
      expect(pulo(tester), isNotNull);

      chegadas.add(
        MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.apagada, mensagem: fala('m10', '', '', hojeAs(8, 10))),
      );
      await tester.pump();

      expect(pulo(tester), isNull);
    });

    testWidgets('original de uma página anterior vira alvo depois que a página é carregada', (tester) async {
      final recentes = [for (var i = 0; i < 30; i++) fala('n$i', 'Ana', 'nova $i', hojeAs(9, i))];
      const antiga = Referencia(id: 'a0', autor: 'Caio', resumo: 'bem antiga');
      final resposta = fala('r', 'Beto', 'resposta', hojeAs(10, 0), respondeA: antiga);
      await tester.pumpWidget(
        conversa(
          Future.value([...recentes, resposta]),
          proxima: 'p1',
          anteriores: (_) async => PaginaDeMensagens(mensagens: [fala('a0', 'Caio', 'bem antiga', hojeAs(8, 0))]),
        ),
      );
      await tester.pump();
      expect(pulo(tester), isNull);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 6000));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -9000));
      await tester.pumpAndSettle();

      expect(cartaoDe('a0'), findsNothing);
      expect(pulo(tester), isNotNull);
    });

    testWidgets('o leitor de tela recebe "Ir para a mensagem original" na resposta, e a ação leva ao original', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(conversa(Future.value([...historia, resposta])));
      await tester.pump();

      final dados = tester
          .getSemantics(find.ancestor(of: miniCartao(), matching: find.byType(CartaoDeMensagem)))
          .getSemanticsData();
      final acao = CustomSemanticsAction.getAction(dados.customSemanticsActionIds!.single)!;
      expect(acao.label, 'Ir para a mensagem original');
      tester.semantics.performAction(
        find.semantics.byLabel(RegExp('^Em resposta a Ana')),
        SemanticsAction.customAction,
        args: CustomSemanticsAction.getIdentifier(acao),
      );
      await chegar(tester);

      expect(fundoDe(tester, 'm10'), isNot(Cores.raised));
      semantica.dispose();
    });
  });

  group('pulo pedido de fora da conversa', () {
    final recentes = [for (var i = 60; i < 100; i++) fala('m$i', 'Ana', 'texto $i', hojeAs(8, i % 60))];
    final meio = [for (var i = 30; i < 60; i++) fala('m$i', 'Ana', 'texto $i', hojeAs(8, i))];
    final antigas = [for (var i = 0; i < 30; i++) fala('m$i', 'Ana', 'texto $i', hojeAs(8, i))];
    final pedidos = <String>[];

    Future<PaginaDeMensagens> historico(String cursor) async {
      pedidos.add(cursor);
      return switch (cursor) {
        'p1' => PaginaDeMensagens(mensagens: meio, proxima: 'p2'),
        _ => PaginaDeMensagens(mensagens: antigas),
      };
    }

    setUp(pedidos.clear);

    Widget coluna(
      Future<PaginaDeMensagens> pagina,
      ValueListenable<PedidoDePulo?> pedido, {
      Future<PaginaDeMensagens> Function(String cursor)? anteriores,
    }) => comTextos(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(400, 500), disableAnimations: true),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 400,
              height: 500,
              child: ValueListenableBuilder<PedidoDePulo?>(
                valueListenable: pedido,
                builder: (_, valor, _) => ColunaDaConversa(
                  canal: 'c1',
                  nome: 'geral',
                  mensagens: pagina,
                  anteriores: anteriores ?? historico,
                  aoVivo: const Stream.empty(),
                  tentarDeNovo: () {},
                  enviar: semEnvio,
                  meuId: 'eu',
                  apagar: semExclusao,
                  rascunho: '',
                  guardarRascunho: semRascunho,
                  irPara: valor,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Future<void> chegar(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 1));
    }

    bool? destacada(WidgetTester tester, String id) {
      final cartao = find.descendant(of: find.byKey(ValueKey(id)), matching: find.byType(CartaoDeMensagem));
      return cartao.evaluate().isEmpty ? null : tester.widget<CartaoDeMensagem>(cartao).destacada;
    }

    Future<PaginaDeMensagens> primeira({String? proxima = 'p1'}) async =>
        PaginaDeMensagens(mensagens: recentes, proxima: proxima);

    testWidgets('a mensagem que já está na primeira página é levada ao meio e destacada, sem pedir mais nada', (
      tester,
    ) async {
      await tester.pumpWidget(coluna(primeira(), ValueNotifier(const PedidoDePulo('m80'))));
      await chegar(tester);

      expect(destacada(tester, 'm80'), isTrue);
      expect(pedidos, isEmpty);
    });

    testWidgets('uma mensagem mais antiga faz pedir as páginas anteriores uma a uma até aparecer', (tester) async {
      await tester.pumpWidget(coluna(primeira(), ValueNotifier(const PedidoDePulo('m45'))));
      await chegar(tester);

      expect(pedidos, ['p1']);
      expect(destacada(tester, 'm45'), isTrue);
    });

    testWidgets('uma mensagem ainda mais antiga continua pedindo até a página que a tem', (tester) async {
      await tester.pumpWidget(coluna(primeira(), ValueNotifier(const PedidoDePulo('m5'))));
      await chegar(tester);

      expect(pedidos, ['p1', 'p2']);
      expect(destacada(tester, 'm5'), isTrue);
    });

    testWidgets('sem a mensagem em nenhuma página, para quando o histórico acaba e não destaca nada', (tester) async {
      await tester.pumpWidget(coluna(primeira(), ValueNotifier(const PedidoDePulo('sumiu'))));
      await chegar(tester);

      expect(pedidos, ['p1', 'p2']);
      expect([for (var i = 0; i < 100; i++) destacada(tester, 'm$i')], everyElement(isNot(isTrue)));
      expect(tester.takeException(), isNull);
    });

    testWidgets('com a coluna já aberta, um pedido novo leva à mensagem e o mesmo pedido não se repete', (
      tester,
    ) async {
      final pedido = _PedidoQueInsiste();
      await tester.pumpWidget(coluna(primeira(), pedido));
      await chegar(tester);
      expect(destacada(tester, 'm80'), isNot(isTrue));

      final primeiroPedido = pedidoNovo('m80');
      pedido.value = primeiroPedido;
      await chegar(tester);
      expect(destacada(tester, 'm80'), isTrue);

      await tester.pump(Duracoes.destaqueDaMensagem);
      await tester.pump(Duracoes.estado);
      expect(destacada(tester, 'm80'), isFalse);

      pedido.insistir();
      await chegar(tester);
      expect(destacada(tester, 'm80'), isFalse);

      pedido.value = pedidoNovo('m80');
      await chegar(tester);
      expect(destacada(tester, 'm80'), isTrue);
    });

    testWidgets('sair da conversa antes da primeira página chegar não pede página nenhuma', (tester) async {
      final primeiraPagina = Completer<PaginaDeMensagens>();
      await tester.pumpWidget(coluna(primeiraPagina.future, ValueNotifier(const PedidoDePulo('m45'))));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());

      primeiraPagina.complete(PaginaDeMensagens(mensagens: recentes, proxima: 'p1'));
      await tester.pumpAndSettle();

      expect(pedidos, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('se uma página anterior falha, para de pedir, não destaca e não lança erro', (tester) async {
      await tester.pumpWidget(
        coluna(
          primeira(),
          ValueNotifier(const PedidoDePulo('m5')),
          anteriores: (cursor) {
            pedidos.add(cursor);
            return Future.error(ErroDeAcesso.semConexao);
          },
        ),
      );
      await chegar(tester);

      expect(pedidos, ['p1']);
      expect(destacada(tester, 'm5'), isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('se a primeira página falha, não pula nem lança erro', (tester) async {
      await tester.pumpWidget(
        coluna(
          Future<PaginaDeMensagens>.error(ErroDeAcesso.servidor)..ignore(),
          ValueNotifier(const PedidoDePulo('m5')),
        ),
      );
      await chegar(tester);

      expect(pedidos, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}
