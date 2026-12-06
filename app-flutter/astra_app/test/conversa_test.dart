import 'dart:async';

import 'package:astra_app/conversa.dart';
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso, Mensagem;
import 'package:astra_ui/astra_ui.dart' show Cartao, CartaoDeMensagem, Espacos;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Mensagem fala(String id, String autor, String texto, DateTime quando) =>
    Mensagem(id: id, autor: autor, conteudo: texto, criadaEm: quando.toUtc().toIso8601String());

DateTime hojeAs(int hora, int minuto) {
  final agora = DateTime.now();
  return DateTime(agora.year, agora.month, agora.day, hora, minuto);
}

Widget conversa(Future<List<Mensagem>> mensagens, {VoidCallback? tentarDeNovo, Size tamanho = const Size(400, 500)}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(size: tamanho),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(
            size: tamanho,
            child: ColunaDaConversa(nome: 'geral', mensagens: mensagens, tentarDeNovo: tentarDeNovo ?? () {}),
          ),
        ),
      ),
    );

void main() {
  group('horaCurta', () {
    test('completa hora e minuto com zero à esquerda', () {
      expect(horaCurta(DateTime(2026, 12, 6, 9, 5)), '09:05');
    });

    test('meia-noite e fim do dia', () {
      expect(horaCurta(DateTime(2026, 12, 6)), '00:00');
      expect(horaCurta(DateTime(2026, 12, 6, 23, 59)), '23:59');
    });
  });

  group('rotuloDoDia', () {
    final hoje = DateTime(2026, 12, 6, 15);

    test('o mesmo dia é hoje, mesmo em outra hora', () {
      expect(rotuloDoDia(DateTime(2026, 12, 6, 0, 1), hoje), 'hoje');
      expect(rotuloDoDia(DateTime(2026, 12, 6, 23, 59), hoje), 'hoje');
    });

    test('o dia anterior é ontem', () {
      expect(rotuloDoDia(DateTime(2026, 12, 5, 23, 59), hoje), 'ontem');
    });

    test('ontem atravessa a virada de mês e de ano', () {
      expect(rotuloDoDia(DateTime(2026, 2, 28), DateTime(2026, 3, 1)), 'ontem');
      expect(rotuloDoDia(DateTime(2025, 12, 31), DateTime(2026, 1, 1)), 'ontem');
    });

    test('dois dias atrás no mesmo ano vem por extenso, sem o ano', () {
      expect(rotuloDoDia(DateTime(2026, 12, 4), hoje), '4 de dezembro');
      expect(rotuloDoDia(DateTime(2026, 3, 1), hoje), '1 de março');
    });

    test('de outro ano vem com o ano', () {
      expect(rotuloDoDia(DateTime(2025, 12, 6), hoje), '6 de dezembro de 2025');
    });

    test('o mesmo dia do mês em outro mês não é hoje nem ontem', () {
      expect(rotuloDoDia(DateTime(2026, 11, 6), hoje), '6 de novembro');
      expect(rotuloDoDia(DateTime(2026, 11, 5), hoje), '5 de novembro');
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

    testWidgets('com poucas mensagens elas ficam coladas no fim da coluna, como num chat', (tester) async {
      await tester.pumpWidget(conversa(Future.value([fala('1', 'Ana', 'oi', hojeAs(9, 0))])));
      await tester.pump();

      final coluna = tester.getRect(find.byType(ColunaDaConversa));
      expect(tester.getRect(find.byType(CartaoDeMensagem)).bottom, lessThan(coluna.bottom));
      expect(tester.getRect(find.byType(CartaoDeMensagem)).bottom, greaterThan(coluna.bottom - 30));
    });

    testWidgets('com muitas mensagens abre no fim: a mais nova aparece e a mais antiga só rolando para cima', (
      tester,
    ) async {
      final muitas = [for (var i = 0; i < 60; i++) fala('$i', 'Ana', 'mensagem $i', hojeAs(9, 0))];
      await tester.pumpWidget(conversa(Future.value(muitas)));
      await tester.pump();

      expect(find.text('mensagem 59'), findsOneWidget);
      expect(find.text('mensagem 0'), findsNothing);

      await tester.drag(find.byType(ListView), const Offset(0, 6000));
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
          Future.value(const [Mensagem(id: '1', autor: 'Ana', conteudo: 'sem data', criadaEm: 'ontem à noite')]),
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
                  nome: 'um canal com um nome que não cabe em duzentos pontos de largura',
                  mensagens: Future.value(const []),
                  tentarDeNovo: () {},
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

    testWidgets('o cartão da conversa vai até o fim da coluna, mesmo com a conversa ainda carregando', (tester) async {
      await tester.pumpWidget(conversa(Completer<List<Mensagem>>().future));

      expect(tester.getRect(find.byType(Cartao).first).bottom, tester.getRect(find.byType(ColunaDaConversa)).bottom);
    });
  });
}
