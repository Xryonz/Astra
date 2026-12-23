import 'dart:async';

import 'package:astra_app/conversa/historico_da_conversa.dart';
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:flutter_test/flutter_test.dart';

Mensagem fala(String id) => Mensagem(
  id: id,
  autor: 'Ana',
  autorId: '',
  conteudo: 'texto $id',
  criadaEm: 'sem data',
  editada: false,
  fixada: false,
  anexos: const [],
);

PaginaDeMensagens pagina(List<String> ids, {String? proxima}) =>
    PaginaDeMensagens(mensagens: [for (final id in ids) fala(id)], proxima: proxima);

void main() {
  late List<String> pedidos;
  late Map<String, PaginaDeMensagens> servidor;

  setUp(() {
    pedidos = [];
    servidor = {
      'p1': pagina(['d', 'e'], proxima: 'p2'),
      'p2': pagina(['b', 'c'], proxima: 'p3'),
      'p3': pagina(['a']),
    };
  });

  HistoricoDaConversa historico() => HistoricoDaConversa((cursor) async {
    pedidos.add(cursor);
    return servidor[cursor]!;
  });

  List<String> ids(HistoricoDaConversa historico) => [for (final mensagem in historico.mensagens) mensagem.id];

  group('carregar', () {
    test('sem cursor não pede nada', () async {
      final h = historico();
      expect(await h.carregar(pagina(['x'])), isFalse);
      expect(pedidos, isEmpty);
    });

    test('põe a página pedida acima das que já tinha', () async {
      final h = historico();
      final inicial = pagina(['f'], proxima: 'p1');
      await h.carregar(inicial);
      await h.carregar(inicial);
      expect(ids(h), ['b', 'c', 'd', 'e']);
      expect(pedidos, ['p1', 'p2']);
    });

    test('uma carga já em andamento faz a outra voltar sem pedir de novo', () async {
      final h = historico();
      final inicial = pagina(['f'], proxima: 'p1');
      final primeira = h.carregar(inicial);
      expect(await h.carregar(inicial), isFalse);
      await primeira;
      expect(pedidos, ['p1']);
    });
  });

  group('carregarAte', () {
    test('mensagem já na primeira página não pede nada', () async {
      final h = historico();
      expect(await h.carregarAte(pagina(['f', 'g'], proxima: 'p1'), 'g'), isTrue);
      expect(pedidos, isEmpty);
    });

    test('pede página por página e para na que tem a mensagem', () async {
      final h = historico();
      expect(await h.carregarAte(pagina(['f'], proxima: 'p1'), 'c'), isTrue);
      expect(pedidos, ['p1', 'p2']);
      expect(ids(h), ['b', 'c', 'd', 'e']);
    });

    test('acaba o histórico sem achar e devolve falso', () async {
      final h = historico();
      expect(await h.carregarAte(pagina(['f'], proxima: 'p1'), 'sumiu'), isFalse);
      expect(pedidos, ['p1', 'p2', 'p3']);
    });

    test('falha numa página para, guarda o erro e não insiste', () async {
      final erro = StateError('sem rede');
      final h = HistoricoDaConversa((cursor) {
        pedidos.add(cursor);
        return Future.error(erro);
      });
      expect(await h.carregarAte(pagina(['f'], proxima: 'p1'), 'a'), isFalse);
      expect(pedidos, ['p1']);
      expect(h.erro, erro);
      expect(h.carregando, isFalse);
    });

    test('espera a carga que já estava em andamento e segue dali', () async {
      final espera = Completer<PaginaDeMensagens>();
      final h = HistoricoDaConversa((cursor) {
        pedidos.add(cursor);
        return cursor == 'p1' ? espera.future : Future.value(servidor[cursor]!);
      });
      final inicial = pagina(['f'], proxima: 'p1');
      unawaited(h.carregar(inicial));
      final chegou = h.carregarAte(inicial, 'b');
      await Future<void>.delayed(Duration.zero);
      expect(pedidos, ['p1']);
      espera.complete(servidor['p1']!);
      expect(await chegou, isTrue);
      expect(pedidos, ['p1', 'p2']);
    });

    test('desiste depois de 50 páginas sem achar', () async {
      var pedidas = 0;
      final h = HistoricoDaConversa((cursor) async {
        pedidas++;
        return pagina(['p$pedidas'], proxima: 'seguinte');
      });
      expect(await h.carregarAte(pagina(['f'], proxima: 'inicio'), 'nunca'), isFalse);
      expect(pedidas, 50);
    });

    test('descartado no meio da busca para sem erro', () async {
      final espera = Completer<PaginaDeMensagens>();
      final h = HistoricoDaConversa((cursor) => espera.future);
      final chegou = h.carregarAte(pagina(['f'], proxima: 'p1'), 'a');
      await Future<void>.delayed(Duration.zero);
      h.dispose();
      espera.complete(servidor['p1']!);
      expect(await chegou, isFalse);
    });
  });
}
