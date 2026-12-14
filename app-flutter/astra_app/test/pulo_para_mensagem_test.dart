import 'dart:async';

import 'package:astra_app/conversa/lista_de_mensagens.dart';
import 'package:astra_app/conversa/pulo_para_mensagem.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _altura = 60.0;
const _janela = 600.0;
const _meio = _janela / 2;
final _centro = UniqueKey();

Finder mensagem(int indice) => find.byKey(ValueKey('m$indice'));

Widget lista(ScrollController rolagem, {int quantidade = 200}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: SizedBox(
      height: _janela,
      child: ListaDeMensagens(
        rolagem: rolagem,
        centro: _centro,
        historia: [
          for (var i = 0; i < quantidade; i++) SizedBox(key: ValueKey('m$i'), height: _altura, child: Text('m$i')),
        ],
        aoFim: const [],
        aoMudarMetricas: () {},
      ),
    ),
  ),
);

class _Cena {
  _Cena(this.tester) : rolagem = ScrollController() {
    pulo = PuloParaMensagem(rolagem);
  }

  final WidgetTester tester;
  final ScrollController rolagem;
  late final PuloParaMensagem pulo;

  Future<void> montar({int quantidade = 200}) => tester.pumpWidget(lista(rolagem, quantidade: quantidade));

  void ir(String id, {bool semMovimento = false}) => unawaited(pulo.ir(id, semMovimento: semMovimento));

  Future<void> chegar() async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 1));
  }

  Future<void> encerrar() async {
    pulo.dispose();
    await tester.pumpWidget(const SizedBox());
    rolagem.dispose();
  }
}

void main() {
  group('PuloParaMensagem', () {
    testWidgets('leva a uma mensagem que ainda não foi construída e a deixa no meio da lista', (tester) async {
      final cena = _Cena(tester);
      await cena.montar();
      expect(mensagem(150), findsNothing);

      cena.ir('m150');
      await cena.chegar();

      expect(mensagem(150), findsOneWidget);
      expect(tester.getCenter(mensagem(150)).dy, closeTo(_meio, 1));
      await cena.encerrar();
    });

    testWidgets('uma mensagem já visível também é levada ao meio', (tester) async {
      final cena = _Cena(tester);
      await cena.montar();
      cena.rolagem.jumpTo(5000);
      await tester.pump();
      final visivel = find.byWidgetPredicate((w) => w.key == const ValueKey('m80'));
      expect(visivel, findsOneWidget);
      expect(tester.getCenter(visivel).dy, isNot(closeTo(_meio, 1)));

      cena.ir('m80');
      await cena.chegar();

      expect(tester.getCenter(visivel).dy, closeTo(_meio, 1));
      await cena.encerrar();
    });

    testWidgets('destaca a mensagem ao chegar e tira o destaque 1,2 s depois, avisando nas duas pontas', (
      tester,
    ) async {
      final cena = _Cena(tester);
      var avisos = 0;
      cena.pulo.addListener(() => avisos++);
      await cena.montar();

      cena.ir('m150');
      await cena.chegar();
      expect(cena.pulo.destacada, 'm150');
      expect(avisos, 1);

      await tester.pump(const Duration(milliseconds: 1000));
      expect(cena.pulo.destacada, 'm150');
      await tester.pump(const Duration(milliseconds: 200));
      expect(cena.pulo.destacada, isNull);
      expect(avisos, 2);
      await cena.encerrar();
    });

    testWidgets('a rolagem dura 220 ms; só depois a mensagem ganha o destaque', (tester) async {
      final cena = _Cena(tester);
      await cena.montar();
      cena.rolagem.jumpTo(5000);
      await tester.pump();

      cena.ir('m80');
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(tester.getCenter(mensagem(80)).dy, isNot(closeTo(_meio, 1)));
      expect(cena.pulo.destacada, isNull);

      await tester.pump(const Duration(milliseconds: 110));
      await tester.pump(const Duration(milliseconds: 1));
      expect(tester.getCenter(mensagem(80)).dy, closeTo(_meio, 1));
      expect(cena.pulo.destacada, 'm80');
      await tester.pump(Duracoes.destaqueDaMensagem);
      await cena.encerrar();
    });

    testWidgets('com movimento reduzido a mensagem chega ao meio de uma vez, sem rolagem animada', (tester) async {
      final cena = _Cena(tester);
      await cena.montar();
      cena.rolagem.jumpTo(5000);
      await tester.pump();

      cena.ir('m80', semMovimento: true);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));

      expect(tester.getCenter(mensagem(80)).dy, closeTo(_meio, 1));
      expect(cena.pulo.destacada, 'm80');
      await tester.pump(Duracoes.destaqueDaMensagem);
      await cena.encerrar();
    });

    testWidgets('id que não está na lista não destaca nada e deixa a rolagem onde estava', (tester) async {
      final cena = _Cena(tester);
      await cena.montar();
      cena.rolagem.jumpTo(1000);
      await tester.pump();

      cena.ir('inexistente');
      await cena.chegar();

      expect(cena.rolagem.offset, 1000);
      expect(cena.pulo.destacada, isNull);
      await cena.encerrar();
    });

    testWidgets('um segundo pulo no meio do primeiro vence: só ele destaca e chega ao meio', (tester) async {
      final cena = _Cena(tester);
      await cena.montar();

      cena.ir('m150');
      await tester.pump();
      await tester.pump();
      cena.ir('m100');
      await cena.chegar();

      expect(cena.pulo.destacada, 'm100');
      expect(tester.getCenter(mensagem(100)).dy, closeTo(_meio, 1));
      await tester.pump(Duracoes.destaqueDaMensagem);
      expect(cena.pulo.destacada, isNull);
      await cena.encerrar();
    });

    testWidgets('um pulo depois de outro troca o destaque e o fim do primeiro não apaga o do segundo', (tester) async {
      final cena = _Cena(tester);
      await cena.montar();

      cena.ir('m20');
      await cena.chegar();
      await tester.pump(const Duration(milliseconds: 300));
      cena.ir('m40');
      await cena.chegar();
      expect(cena.pulo.destacada, 'm40');

      await tester.pump(const Duration(milliseconds: 700));
      expect(cena.pulo.destacada, 'm40');
      await tester.pump(Duracoes.destaqueDaMensagem);
      expect(cena.pulo.destacada, isNull);
      await cena.encerrar();
    });

    testWidgets('descartar no meio do caminho não lança nem deixa temporizador', (tester) async {
      final cena = _Cena(tester);
      await cena.montar();

      cena.ir('m150');
      await tester.pump();
      await tester.pump();
      await cena.encerrar();
      await tester.pump(const Duration(seconds: 2));

      expect(tester.takeException(), isNull);
    });

    testWidgets('descartar durante a rolagem animada não destaca nem lança', (tester) async {
      final cena = _Cena(tester);
      await cena.montar();
      cena.rolagem.jumpTo(5000);
      await tester.pump();

      cena.ir('m80');
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 50));
      cena.pulo.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));

      expect(tester.takeException(), isNull);
      cena.rolagem.dispose();
    });
  });
}
