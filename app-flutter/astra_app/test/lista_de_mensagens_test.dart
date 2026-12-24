import 'package:astra_app/conversa/lista_de_mensagens.dart';
import 'package:astra_app/preferencias.dart';
import 'package:astra_app/src/rust/api/preferencias.dart' show Densidade, Preferencias, TamanhoDaFonte;
import 'package:astra_ui/astra_ui.dart' show CaixaDeMensagem, CartaoDeMensagem;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'conversa_test.dart' show conversa, fala, hojeAs;

const centro = ValueKey('centro');

Key chaveDa(String nome) => ValueKey(nome);

Widget item(String nome) => SizedBox(key: chaveDa(nome), height: 20, child: Text(nome));

Widget lista(ScrollController rolagem, {Preferencias? preferencias, double escalaDoSistema = 1, Widget? fora}) {
  final miolo = SizedBox(
    height: 400,
    child: ListaDeMensagens(
      rolagem: rolagem,
      centro: centro,
      historia: [item('h0'), item('h1'), item('h2')],
      aoFim: [item('f0'), item('f1')],
      aoMudarMetricas: () {},
    ),
  );
  final conteudo = Column(children: [?fora, miolo]);
  return Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(size: const Size(600, 500), textScaler: TextScaler.linear(escalaDoSistema)),
      child: preferencias == null ? conteudo : PreferenciasDoAplicativo(preferencias: preferencias, child: conteudo),
    ),
  );
}

Future<ScrollController> montar(
  WidgetTester tester, {
  Preferencias? preferencias,
  double escalaDoSistema = 1,
  Widget? fora,
}) async {
  final rolagem = ScrollController();
  addTearDown(rolagem.dispose);
  await tester.pumpWidget(lista(rolagem, preferencias: preferencias, escalaDoSistema: escalaDoSistema, fora: fora));
  rolagem.jumpTo(rolagem.position.minScrollExtent);
  await tester.pump();
  return rolagem;
}

double espacoEntreHistorias(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(chaveDa('h0'))).dy - tester.getBottomLeft(find.byKey(chaveDa('h1'))).dy;

double espacoEntreAFimEAHistoria(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(chaveDa('f0'))).dy - tester.getBottomLeft(find.byKey(chaveDa('h0'))).dy;

double escalaVista(WidgetTester tester, String nome) =>
    MediaQuery.textScalerOf(tester.element(find.byKey(chaveDa(nome)))).scale(10);

class _Contador extends StatefulWidget {
  const _Contador({super.key, required this.nascimentos});

  final List<Key?> nascimentos;

  @override
  State<_Contador> createState() => _ContadorState();
}

class _ContadorState extends State<_Contador> {
  @override
  void initState() {
    super.initState();
    widget.nascimentos.add(widget.key);
  }

  @override
  Widget build(BuildContext context) => SizedBox(height: 20, child: Text('${widget.key}'));
}

void main() {
  group('sem preferências no ambiente', () {
    testWidgets('o espaço entre as linhas é 8 dp, o de hoje', (tester) async {
      await montar(tester);

      expect(espacoEntreHistorias(tester), 8);
      expect(espacoEntreAFimEAHistoria(tester), 8);
    });

    testWidgets('o texto não é escalado', (tester) async {
      await montar(tester);

      expect(escalaVista(tester, 'h0'), 10);
    });
  });

  group('densidade', () {
    for (final (densidade, espaco) in [
      (Densidade.compacta, 4.0),
      (Densidade.confortavel, 8.0),
      (Densidade.espacosa, 16.0),
    ]) {
      testWidgets('$densidade deixa $espaco dp entre as linhas, no histórico e nas novas', (tester) async {
        await montar(tester, preferencias: preferenciasPadrao.com(densidade: densidade));

        expect(espacoEntreHistorias(tester), espaco);
        expect(espacoEntreAFimEAHistoria(tester), espaco);
        expect(
          tester.getTopLeft(find.byKey(chaveDa('f1'))).dy - tester.getBottomLeft(find.byKey(chaveDa('f0'))).dy,
          espaco,
        );
      });
    }

    testWidgets('mudar a densidade com a lista aberta refaz o espaço', (tester) async {
      final rolagem = await montar(tester, preferencias: preferenciasPadrao);
      expect(espacoEntreHistorias(tester), 8);

      await tester.pumpWidget(lista(rolagem, preferencias: preferenciasPadrao.com(densidade: Densidade.espacosa)));

      expect(espacoEntreHistorias(tester), 16);
    });
  });

  group('linhas que mudam de lugar', () {
    Widget com(List<String> ids, List<Key?> nascimentos) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(600, 500)),
        child: SizedBox(
          height: 400,
          child: ListaDeMensagens(
            rolagem: ScrollController(),
            centro: centro,
            historia: [for (final id in ids) _Contador(key: ValueKey(id), nascimentos: nascimentos)],
            aoFim: const [],
            aoMudarMetricas: () {},
          ),
        ),
      ),
    );

    testWidgets('uma linha que entra na frente não recria as que já estavam', (tester) async {
      final nascimentos = <Key?>[];
      await tester.pumpWidget(com(['b', 'c', 'd'], nascimentos));
      expect(nascimentos, hasLength(3));

      await tester.pumpWidget(com(['a', 'b', 'c', 'd'], nascimentos));

      expect(nascimentos, [const ValueKey('b'), const ValueKey('c'), const ValueKey('d'), const ValueKey('a')]);
    });

    testWidgets('uma linha que sai do meio não recria as que ficaram', (tester) async {
      final nascimentos = <Key?>[];
      await tester.pumpWidget(com(['a', 'b', 'c', 'd'], nascimentos));

      await tester.pumpWidget(com(['a', 'c', 'd'], nascimentos));

      expect(nascimentos, hasLength(4));
    });

    testWidgets('as linhas sem chave de texto continuam funcionando ao lado das que têm', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(600, 500)),
            child: SizedBox(
              height: 400,
              child: ListaDeMensagens(
                rolagem: ScrollController(),
                centro: centro,
                historia: [
                  item('h0'),
                  const SizedBox(height: 20, child: Text('sem chave')),
                  item('h1'),
                ],
                aoFim: const [],
                aoMudarMetricas: () {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('sem chave'), findsOneWidget);
      expect(find.text('h0'), findsOneWidget);
      expect(find.text('h1'), findsOneWidget);
    });
  });

  group('preferência trocada por cima', () {
    testWidgets('a lista idêntica refaz o espaço e a escala quando só a preferência muda', (tester) async {
      final rolagem = ScrollController();
      addTearDown(rolagem.dispose);
      final filha = SizedBox(
        height: 400,
        child: ListaDeMensagens(
          rolagem: rolagem,
          centro: centro,
          historia: [item('h0'), item('h1')],
          aoFim: const [],
          aoMudarMetricas: () {},
        ),
      );
      Widget com(Preferencias preferencias) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(600, 500)),
          child: PreferenciasDoAplicativo(preferencias: preferencias, child: filha),
        ),
      );

      await tester.pumpWidget(com(preferenciasPadrao));
      expect(espacoEntreHistorias(tester), 8);
      expect(escalaVista(tester, 'h0'), 10);

      await tester.pumpWidget(
        com(preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.maior, densidade: Densidade.espacosa)),
      );

      expect(espacoEntreHistorias(tester), 16);
      expect(escalaVista(tester, 'h0'), 12.5);
    });
  });

  group('tamanho da fonte', () {
    for (final (tamanho, escala) in [
      (TamanhoDaFonte.pequena, 0.9),
      (TamanhoDaFonte.padrao, 1.0),
      (TamanhoDaFonte.grande, 1.12),
      (TamanhoDaFonte.maior, 1.25),
    ]) {
      testWidgets('$tamanho escala o texto da lista por $escala', (tester) async {
        await montar(tester, preferencias: preferenciasPadrao.com(tamanhoDaFonte: tamanho));

        expect(escalaVista(tester, 'h1'), closeTo(10 * escala, 1e-9));
        expect(escalaVista(tester, 'f0'), closeTo(10 * escala, 1e-9));
      });
    }

    testWidgets('soma-se ao ajuste de texto do sistema em vez de trocá-lo', (tester) async {
      await montar(
        tester,
        preferencias: preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.grande),
        escalaDoSistema: 1.5,
      );

      expect(escalaVista(tester, 'h0'), closeTo(10 * 1.12 * 1.5, 1e-9));
    });

    testWidgets('o que está fora da lista não muda de tamanho', (tester) async {
      await montar(
        tester,
        preferencias: preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.maior),
        fora: const SizedBox(key: ValueKey('fora'), height: 10),
      );

      expect(escalaVista(tester, 'fora'), 10);
      expect(escalaVista(tester, 'h0'), 12.5);
    });

    testWidgets('o texto de verdade cresce: 20 de corpo viram 25 com Maior', (tester) async {
      Widget com(TamanhoDaFonte tamanho) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(600, 500)),
          child: PreferenciasDoAplicativo(
            preferencias: preferenciasPadrao.com(tamanhoDaFonte: tamanho),
            child: SizedBox(
              height: 400,
              child: ListaDeMensagens(
                rolagem: ScrollController(),
                centro: centro,
                historia: const [Text('texto', style: TextStyle(fontSize: 20))],
                aoFim: const [],
                aoMudarMetricas: () {},
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(com(TamanhoDaFonte.padrao));
      expect(tester.getSize(find.text('texto')).height, 20);

      await tester.pumpWidget(com(TamanhoDaFonte.maior));
      expect(tester.getSize(find.text('texto')).height, 25);
    });
  });

  group('na conversa', () {
    Widget conversaCom(Preferencias preferencias) => PreferenciasDoAplicativo(
      preferencias: preferencias,
      child: conversa(
        Future.value([fala('1', 'Ana', 'um', hojeAs(9, 0)), fala('2', 'Ana', 'dois', hojeAs(9, 1))]),
        tamanho: const Size(600, 700),
      ),
    );

    testWidgets('as mensagens crescem com a fonte e a caixa de mensagem fica como estava', (tester) async {
      await tester.pumpWidget(conversaCom(preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.maior)));
      await tester.pumpAndSettle();

      final cartao = tester.element(find.byType(CartaoDeMensagem).first);
      final caixa = tester.element(find.byType(CaixaDeMensagem));
      expect(MediaQuery.textScalerOf(cartao).scale(10), 12.5);
      expect(MediaQuery.textScalerOf(caixa).scale(10), 10);
    });

    testWidgets('o espaço entre dois cartões segue a densidade', (tester) async {
      for (final (densidade, espaco) in [
        (Densidade.compacta, 4.0),
        (Densidade.confortavel, 8.0),
        (Densidade.espacosa, 16.0),
      ]) {
        await tester.pumpWidget(conversaCom(preferenciasPadrao.com(densidade: densidade)));
        await tester.pumpAndSettle();

        final primeiro = tester.getRect(find.byType(CartaoDeMensagem).at(0));
        final segundo = tester.getRect(find.byType(CartaoDeMensagem).at(1));
        expect(find.byType(CartaoDeMensagem), findsNWidgets(2));
        final espacoMedido = primeiro.top > segundo.top ? primeiro.top - segundo.bottom : segundo.top - primeiro.bottom;
        expect(espacoMedido, espaco, reason: '$densidade');
      }
    });
  });
}
