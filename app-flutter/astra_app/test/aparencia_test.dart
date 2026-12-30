import 'package:astra_app/preferencias.dart';
import 'package:astra_app/src/rust/api/preferencias.dart' show Densidade, PlanoDeFundo, Preferencias, TamanhoDaFonte;
import 'package:astra_ui/astra_ui.dart' show Cores, GradeDeTemas;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';
import 'apoio/toque.dart';
import 'configuracoes_test.dart' show aba, painel;

Finder get cartoes => find.byType(RawRadio<String>);

String? marcado(WidgetTester tester) => tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>)).groupValue;

Future<void> abrirAparencia(
  WidgetTester tester, {
  ValueNotifier<Preferencias>? preferencias,
  ValueChanged<Preferencias> aoMudar = _semGravar,
}) async {
  tester.view.physicalSize = const Size(1400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(painel(preferencias: preferencias, aoMudarPreferencias: aoMudar));
  await tester.pump();
  await tester.tap(aba.at(2));
  await tester.pump();
}

void _semGravar(Preferencias novas) => throw StateError('gravou a preferência sem ninguém esperar');

void main() {
  setUpAll(prepararDatas);

  testWidgets('a aba Aparência mostra os três grupos e os 16 temas', (tester) async {
    await abrirAparencia(tester);

    expect(find.byType(GradeDeTemas), findsOneWidget);
    expect(cartoes, findsNWidgets(16));
    for (final titulo in [
      textosPt.configuracoesAparenciaNeutros,
      textosPt.configuracoesAparenciaQuentes,
      textosPt.configuracoesAparenciaFrios,
    ]) {
      expect(find.text(titulo), findsOneWidget);
    }
  });

  testWidgets('os títulos dos grupos são Neutros, Quentes e Frios', (tester) async {
    await abrirAparencia(tester);

    expect(find.text('Neutros'), findsOneWidget);
    expect(find.text('Quentes'), findsOneWidget);
    expect(find.text('Frios'), findsOneWidget);
  });

  testWidgets('sem escolha o cartão marcado é o Preto e branco', (tester) async {
    await abrirAparencia(tester);

    expect(marcado(tester), 'preto-e-branco');
  });

  testWidgets('a grade marca o par que está nas preferências', (tester) async {
    await abrirAparencia(
      tester,
      preferencias: ValueNotifier(preferenciasPadrao.com(destaque: 'sage', fundo: 'olive')),
    );

    expect(marcado(tester), 'musgo');
  });

  testWidgets('tocar num cartão pede o conjunto com o tema e conserva o resto', (tester) async {
    final pedidos = <Preferencias>[];
    await abrirAparencia(
      tester,
      preferencias: ValueNotifier(
        preferenciasPadrao.com(
          reduzirMovimento: true,
          altoContraste: true,
          tamanhoDaFonte: TamanhoDaFonte.grande,
          densidade: Densidade.espacosa,
        ),
      ),
      aoMudar: pedidos.add,
    );

    await tester.ensureVisible(find.text('Terracota'));
    await tester.tap(find.text('Terracota'));
    await tester.pump();

    expect(pedidos, [
      preferenciasPadrao.com(
        reduzirMovimento: true,
        altoContraste: true,
        tamanhoDaFonte: TamanhoDaFonte.grande,
        densidade: Densidade.espacosa,
        destaque: 'copper',
        fundo: 'clay',
      ),
    ]);
  });

  testWidgets('tocar no cartão que já está marcado não pede nada', (tester) async {
    await abrirAparencia(tester);

    await tester.tap(find.text('Preto e branco'));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a marca acompanha a preferência quando ela muda por fora', (tester) async {
    final preferencias = ValueNotifier(preferenciasPadrao);
    await abrirAparencia(tester, preferencias: preferencias);

    preferencias.value = preferenciasPadrao.com(destaque: 'crimson', fundo: 'wine');
    await tester.pump();

    expect(marcado(tester), 'eclipse');
  });

  testWidgets('a aba oferece o fundo Liso e Estrelas e marca o que está nas preferências', (tester) async {
    await abrirAparencia(tester);

    expect(find.text('Fundo'), findsOneWidget);
    expect(find.text('Liso'), findsOneWidget);
    expect(find.text('Estrelas'), findsOneWidget);
    expect(
      tester.widget<RadioGroup<PlanoDeFundo>>(find.byType(RadioGroup<PlanoDeFundo>)).groupValue,
      PlanoDeFundo.liso,
    );
  });

  testWidgets('escolher Estrelas pede o conjunto com o fundo e conserva o tema', (tester) async {
    final pedidos = <Preferencias>[];
    await abrirAparencia(
      tester,
      preferencias: ValueNotifier(preferenciasPadrao.com(destaque: 'gold', fundo: 'void')),
      aoMudar: pedidos.add,
    );

    await tocarVisivel(tester, find.text('Estrelas'));
    await tester.pump();

    expect(pedidos, [preferenciasPadrao.com(destaque: 'gold', fundo: 'void', planoDeFundo: PlanoDeFundo.estrelas)]);
  });

  testWidgets('o cartão do tema atual leva a borda do destaque do tema de fábrica', (tester) async {
    await abrirAparencia(tester);

    final bordas = [
      for (final caixa in tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.ancestor(of: find.text('Preto e branco'), matching: cartoes),
          matching: find.byType(DecoratedBox),
        ),
      ))
        if (caixa.decoration case BoxDecoration(border: Border(top: BorderSide(:final color, width: 1)))) color,
    ];
    expect(bordas, [Cores.accent]);
  });
}
