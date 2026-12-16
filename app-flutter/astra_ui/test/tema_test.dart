import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

double contraste(Color a, Color b) {
  final claro = a.computeLuminance() > b.computeLuminance() ? a : b;
  final escuro = identical(claro, a) ? b : a;
  return (claro.computeLuminance() + 0.05) / (escuro.computeLuminance() + 0.05);
}

List<Color> superficiesDeTexto(Tema tema) => [...tema.superficies, tema.hover, tema.active];

List<Color> textos(Tema tema) => [tema.text1, tema.text2, tema.text3];

Widget sob(Tema tema, Widget filho) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(disableAnimations: true),
    child: TemaDoAstra(
      tema: tema,
      child: Overlay.wrap(
        child: Align(alignment: Alignment.topLeft, child: filho),
      ),
    ),
  ),
);

class Leitor extends StatelessWidget {
  const Leitor(this.contagem, {super.key});

  final List<Tema> contagem;

  @override
  Widget build(BuildContext context) {
    contagem.add(context.tema);
    return const SizedBox();
  }
}

class Alheio extends StatelessWidget {
  const Alheio(this.contagem, {super.key});

  final List<int> contagem;

  @override
  Widget build(BuildContext context) {
    contagem.add(contagem.length);
    return const SizedBox();
  }
}

Border? bordaDoCartaoDeCampo(WidgetTester tester) {
  final caixa = tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
  return (caixa.foregroundDecoration! as BoxDecoration).border as Border?;
}

Iterable<DecoratedBox> caixas(WidgetTester tester) => tester.widgetList<DecoratedBox>(find.byType(DecoratedBox));

BoxDecoration? decoracaoComRaio(WidgetTester tester, BorderRadius raio) =>
    caixas(tester)
        .map((caixa) => caixa.decoration)
        .whereType<BoxDecoration>()
        .where((decoracao) => decoracao.borderRadius == raio && decoracao.color != null)
        .firstOrNull;

void main() {
  group('Tema', () {
    test('a fábrica é a paleta de tokens do Astra', () {
      const t = Tema.fabrica;
      expect(
        [
          t.vazio,
          t.base,
          t.raised,
          t.overlay,
          t.hover,
          t.active,
          t.accent,
          t.accentDim,
          t.anelApagado,
          t.borderDim,
          t.borderMid,
          t.text1,
          t.text2,
          t.text3,
          t.veu,
          t.camadaSobre,
        ],
        [
          Cores.vazio,
          Cores.base,
          Cores.raised,
          Cores.overlay,
          Cores.hover,
          Cores.active,
          Cores.accent,
          Cores.accentDim,
          Cores.anelApagado,
          Cores.borderDim,
          Cores.borderMid,
          Cores.text1,
          Cores.text2,
          Cores.text3,
          Cores.veu,
          Cores.camadaSobre,
        ],
      );
      expect(t.comBordaDeRepouso, isFalse);
    });

    test('o alto contraste usa os valores do Kotlin: textos F7F7FA, E0E0E6, B8B8C0 e bordas 656565, 808080', () {
      const t = Tema.altoContraste;
      expect(t.text1, const Color(0xFFF7F7FA));
      expect(t.text2, const Color(0xFFE0E0E6));
      expect(t.text3, const Color(0xFFB8B8C0));
      expect(t.borderDim, const Color(0xFF656565));
      expect(t.borderMid, const Color(0xFF808080));
      expect(t.comBordaDeRepouso, isTrue);
    });

    test('o alto contraste só muda textos e bordas: superfícies e destaque ficam iguais', () {
      const f = Tema.fabrica;
      const a = Tema.altoContraste;
      expect(
        [a.vazio, a.base, a.raised, a.overlay, a.hover, a.active, a.accent, a.accentDim, a.anelApagado, a.veu],
        [f.vazio, f.base, f.raised, f.overlay, f.hover, f.active, f.accent, f.accentDim, f.anelApagado, f.veu],
      );
    });

    test('o alto contraste clareia cada texto e cada borda em relação à fábrica', () {
      const f = Tema.fabrica;
      const a = Tema.altoContraste;
      for (final (alto, normal) in [
        (a.text1, f.text1),
        (a.text2, f.text2),
        (a.text3, f.text3),
        (a.borderDim, f.borderDim),
        (a.borderMid, f.borderMid),
      ]) {
        expect(alto.computeLuminance(), greaterThan(normal.computeLuminance()));
      }
    });

    for (final (nome, tema) in [('fábrica', Tema.fabrica), ('alto contraste', Tema.altoContraste)]) {
      test('$nome: cada texto chega a AA sobre cada superfície em que aparece', () {
        for (final texto in textos(tema)) {
          for (final superficie in superficiesDeTexto(tema)) {
            expect(contraste(texto, superficie), greaterThanOrEqualTo(4.5));
          }
        }
      });

      test('$nome: o texto sobre o destaque preenchido chega a AA', () {
        expect(contraste(Cores.textInv, tema.accent), greaterThanOrEqualTo(4.5));
      });

      test('$nome: o anel de foco chega a 3:1 sobre as superfícies onde aparece', () {
        for (final superficie in [tema.raised, tema.overlay, tema.hover]) {
          expect(contraste(tema.accent, superficie), greaterThanOrEqualTo(3));
        }
      });

      test('$nome: a hierarquia de texto desce de text1 a text3', () {
        expect(tema.text1.computeLuminance(), greaterThan(tema.text2.computeLuminance()));
        expect(tema.text2.computeLuminance(), greaterThan(tema.text3.computeLuminance()));
      });
    }

    test('no alto contraste a borda forte chega a 3:1 sobre toda superfície', () {
      for (final superficie in superficiesDeTexto(Tema.altoContraste)) {
        expect(contraste(Tema.altoContraste.borderMid, superficie), greaterThanOrEqualTo(3));
      }
    });

    test('no alto contraste a borda fraca chega a 3:1 sobre base e raised, onde o item descansa', () {
      for (final superficie in [Tema.altoContraste.base, Tema.altoContraste.raised]) {
        expect(contraste(Tema.altoContraste.borderDim, superficie), greaterThanOrEqualTo(3));
      }
    });

    test('o alto contraste sobe o contraste de cada texto em cada superfície', () {
      for (final superficie in superficiesDeTexto(Tema.fabrica)) {
        final normais = textos(Tema.fabrica).map((texto) => contraste(texto, superficie)).toList();
        final altos = textos(Tema.altoContraste).map((texto) => contraste(texto, superficie)).toList();
        for (var i = 0; i < normais.length; i++) {
          expect(altos[i], greaterThan(normais[i]));
        }
      }
    });

    test('a fábrica entrega os mesmos estilos de texto dos tokens', () {
      expect(Tema.fabrica.corpo, Tipos.corpo);
      expect(Tema.fabrica.rotulo, Tipos.rotulo);
      expect(Tema.fabrica.apoio, Tipos.apoio);
      expect(Tema.fabrica.inicialGrande, Tipos.inicialGrande);
      expect(Tema.fabrica.tituloDoDialogo, Tipos.tituloDoDialogo);
    });

    test('os estilos do alto contraste trocam só a cor', () {
      const a = Tema.altoContraste;
      expect(a.corpo, Tipos.corpo.copyWith(color: a.text1));
      expect(a.rotulo, Tipos.rotulo.copyWith(color: a.text2));
      expect(a.apoio, Tipos.apoio.copyWith(color: a.text3));
      expect(a.inicialGrande, Tipos.inicialGrande.copyWith(color: a.text1));
      expect(a.tituloDoDialogo, Tipos.tituloDoDialogo.copyWith(color: a.text1));
    });

    test('a rampa de superfícies é vazio, base, raised e overlay', () {
      const t = Tema.altoContraste;
      expect(t.superficies, [t.vazio, t.base, t.raised, t.overlay]);
    });
  });

  group('TemaDoAstra', () {
    testWidgets('sem tema ambiente vale a fábrica', (tester) async {
      final lidos = <Tema>[];
      await tester.pumpWidget(Leitor(lidos));

      expect(lidos.single, same(Tema.fabrica));
    });

    testWidgets('quem está embaixo lê o tema ambiente', (tester) async {
      final lidos = <Tema>[];
      await tester.pumpWidget(TemaDoAstra(tema: Tema.altoContraste, child: Leitor(lidos)));

      expect(lidos.single, same(Tema.altoContraste));
    });

    testWidgets('trocar o tema reconstrói quem lê, e só quem lê', (tester) async {
      final lidos = <Tema>[];
      final alheios = <int>[];
      final tema = ValueNotifier<Tema>(Tema.fabrica);
      addTearDown(tema.dispose);
      final filho = Column(children: [Leitor(lidos), Alheio(alheios)]);
      await tester.pumpWidget(
        ValueListenableBuilder<Tema>(
          valueListenable: tema,
          builder: (context, valor, filho) => TemaDoAstra(tema: valor, child: filho!),
          child: filho,
        ),
      );
      expect(lidos, [Tema.fabrica]);
      expect(alheios, hasLength(1));

      tema.value = Tema.altoContraste;
      await tester.pump();

      expect(lidos, [Tema.fabrica, Tema.altoContraste]);
      expect(alheios, hasLength(1));
    });

    testWidgets('o mesmo tema entregue de novo não reconstrói quem lê', (tester) async {
      final lidos = <Tema>[];
      final filho = Leitor(lidos);
      await tester.pumpWidget(TemaDoAstra(tema: Tema.altoContraste, child: filho));
      await tester.pumpWidget(TemaDoAstra(tema: Tema.altoContraste, child: filho));

      expect(lidos, hasLength(1));
    });
  });

  group('borda de repouso', () {
    Widget lista({bool selecionado = false}) =>
        ItemDeLista(aoToque: () {}, selecionado: selecionado, child: const Text('canal'));

    testWidgets('o item de lista não tem borda em repouso na fábrica', (tester) async {
      await tester.pumpWidget(sob(Tema.fabrica, lista()));

      expect(decoracaoComRaio(tester, Raios.itemDeLista)?.border, isNull);
    });

    testWidgets('o item de lista ganha a borda fina no alto contraste', (tester) async {
      await tester.pumpWidget(sob(Tema.altoContraste, lista()));

      expect(decoracaoComRaio(tester, Raios.itemDeLista)?.border, Border.all(color: Cores.borderDimAlto));
    });

    Future<void> passarOMouse(WidgetTester tester) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('canal')));
      await tester.pump();
    }

    testWidgets('com o mouse em cima o item usa borderMid no alto contraste', (tester) async {
      await tester.pumpWidget(sob(Tema.altoContraste, lista()));

      await passarOMouse(tester);

      expect(decoracaoComRaio(tester, Raios.itemDeLista)?.border, Border.all(color: Cores.borderMidAlto));
    });

    testWidgets('com o mouse em cima o item não ganha borda na fábrica', (tester) async {
      await tester.pumpWidget(sob(Tema.fabrica, lista()));

      await passarOMouse(tester);

      expect(decoracaoComRaio(tester, Raios.itemDeLista)?.border, isNull);
    });

    testWidgets('com o mouse em cima o item selecionado continua com borderDim na fábrica', (tester) async {
      await tester.pumpWidget(sob(Tema.fabrica, lista(selecionado: true)));

      await passarOMouse(tester);

      expect(decoracaoComRaio(tester, Raios.itemDeLista)?.border, Border.all(color: Cores.borderDim));
    });

    testWidgets('o item selecionado já tinha a borda e continua com ela', (tester) async {
      await tester.pumpWidget(sob(Tema.fabrica, lista(selecionado: true)));

      expect(decoracaoComRaio(tester, Raios.itemDeLista)?.border, Border.all(color: Cores.borderDim));
    });

    testWidgets('o cartão comum nunca ganha borda por causa do alto contraste', (tester) async {
      await tester.pumpWidget(sob(Tema.altoContraste, const Cartao(child: SizedBox())));

      expect(decoracaoComRaio(tester, Raios.padrao)?.border, isNull);
    });

    testWidgets('o campo sem foco não tem borda visível na fábrica', (tester) async {
      await tester.pumpWidget(
        sob(Tema.fabrica, CartaoDeCampo(focado: false, aoToque: () {}, child: const SizedBox())),
      );

      expect(bordaDoCartaoDeCampo(tester)?.top.color, Cores.anelApagado);
    });

    testWidgets('o campo sem foco mostra borderMid no alto contraste', (tester) async {
      await tester.pumpWidget(
        sob(Tema.altoContraste, CartaoDeCampo(focado: false, aoToque: () {}, child: const SizedBox())),
      );

      expect(bordaDoCartaoDeCampo(tester)?.top.color, Cores.borderMidAlto);
    });

    testWidgets('o campo com foco usa o destaque nos dois temas', (tester) async {
      for (final tema in [Tema.fabrica, Tema.altoContraste]) {
        await tester.pumpWidget(
          sob(tema, CartaoDeCampo(focado: true, aoToque: () {}, child: const SizedBox())),
        );

        expect(bordaDoCartaoDeCampo(tester)?.top.color, Cores.accent);
      }
    });

    Widget barra() => BarraLateral(
      selecionado: null,
      filhos: [ItemDaBarra(rotulo: 'a', aoToque: () {}, child: const Text('A'))],
    );

    testWidgets('a barra lateral e seus itens não têm borda na fábrica', (tester) async {
      await tester.pumpWidget(sob(Tema.fabrica, barra()));

      expect(decoracaoComRaio(tester, Raios.pilula)?.border, isNull);
      expect(decoracaoComRaio(tester, Raios.itemDaBarra)?.border, isNull);
    });

    testWidgets('a barra lateral e seus itens ganham borderMid no alto contraste', (tester) async {
      await tester.pumpWidget(sob(Tema.altoContraste, barra()));

      final esperada = Border.all(color: Cores.borderMidAlto, width: Medidas.bordaFina);
      expect(decoracaoComRaio(tester, Raios.pilula)?.border, esperada);
      final item = tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
      expect((item.decoration! as BoxDecoration).border, esperada);
    });
  });
}
