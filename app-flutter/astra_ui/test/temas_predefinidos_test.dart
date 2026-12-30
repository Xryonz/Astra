import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

double contraste(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final claro = la > lb ? la : lb;
  final escuro = la > lb ? lb : la;
  return (claro + 0.05) / (escuro + 0.05);
}

Tema temaDe(TemaPredefinido predefinido, {bool altoContraste = false}) =>
    Tema.derivar(destaque: predefinido.destaque, fundo: predefinido.fundo, altoContraste: altoContraste);

void main() {
  group('a derivação do tema', () {
    test('do par de fábrica reproduz o tema de fábrica, campo a campo', () {
      expect(Tema.derivar(), Tema.fabrica);
    });

    test('do par de fábrica com alto contraste reproduz o tema de alto contraste', () {
      expect(Tema.derivar(altoContraste: true), Tema.altoContraste);
    });

    test('destaque ou fundo desconhecido ou nulo cai no par de fábrica', () {
      expect(Tema.derivar(destaque: 'nao-existe', fundo: 'nem-este'), Tema.fabrica);
      expect(Tema.derivar(destaque: null, fundo: null), Tema.fabrica);
    });

    test('reconhece os 20 destaques e os 19 fundos do Kotlin, e cada um muda o tema', () {
      const destaques = [
        'neutral-white',
        'white',
        'gold',
        'violet',
        'teal',
        'rose',
        'emerald',
        'orange',
        'crimson',
        'indigo',
        'sage',
        'copper',
        'slate',
        'lilac',
        'cobalt',
        'red',
        'yellow',
        'blue',
        'green',
        'black',
      ];
      const fundos = [
        'neutral-black',
        'void',
        'dark',
        'navy',
        'forest',
        'wine',
        'pure-black',
        'pure-red',
        'pure-yellow',
        'pure-blue',
        'pure-green',
        'arctic',
        'clay',
        'indigo-night',
        'mauve',
        'petrol',
        'olive',
        'haze',
        'lead',
      ];
      expect(Destaques.porId.keys, unorderedEquals(destaques));
      expect(Fundos.porId.keys, unorderedEquals(fundos));
      for (final id in destaques.where((id) => id != destaqueDeFabrica)) {
        expect(
          Tema.derivar(destaque: id, fundo: fundoDeFabrica),
          isNot(Tema.fabrica),
          reason: id,
        );
      }
      for (final id in fundos.where((id) => id != fundoDeFabrica)) {
        expect(
          Tema.derivar(destaque: destaqueDeFabrica, fundo: id),
          isNot(Tema.fabrica),
          reason: id,
        );
      }
    });

    test('o tema compara por valor e muda com o destaque, com o fundo e com o contraste', () {
      expect(Tema.derivar(destaque: 'gold', fundo: 'void'), Tema.derivar(destaque: 'gold', fundo: 'void'));
      expect(
        Tema.derivar(destaque: 'gold', fundo: 'void').hashCode,
        Tema.derivar(destaque: 'gold', fundo: 'void').hashCode,
      );
      expect(Tema.derivar(destaque: 'gold', fundo: 'void'), isNot(Tema.derivar(destaque: 'violet', fundo: 'void')));
      expect(Tema.derivar(destaque: 'gold', fundo: 'void'), isNot(Tema.derivar(destaque: 'gold', fundo: 'navy')));
      expect(
        Tema.derivar(destaque: 'gold', fundo: 'void'),
        isNot(Tema.derivar(destaque: 'gold', fundo: 'void', altoContraste: true)),
      );
    });

    test('as superfícies sobem de degrau: vazio, base, raised, overlay, hover, active', () {
      for (final predefinido in temasPredefinidos) {
        final tema = temaDe(predefinido);
        final escada = [tema.vazio, tema.base, tema.raised, tema.overlay, tema.hover, tema.active];
        for (var i = 1; i < escada.length; i++) {
          expect(
            escada[i].computeLuminance(),
            greaterThanOrEqualTo(escada[i - 1].computeLuminance()),
            reason: '${predefinido.id} $i',
          );
        }
      }
    });
  });

  group('os 16 temas', () {
    test('são 16, com ids e pares distintos, e o primeiro é o de fábrica', () {
      expect(temasPredefinidos, hasLength(16));
      expect({for (final t in temasPredefinidos) t.id}, hasLength(16));
      expect({for (final t in temasPredefinidos) (t.destaque, t.fundo)}, hasLength(16));
      expect(temaDe(temasPredefinidos.first), Tema.fabrica);
    });

    test('três famílias, com os mesmos números do Kotlin: 5 neutros, 3 quentes e 8 frios', () {
      int total(FamiliaDeTema familia) => temasPredefinidos.where((t) => t.familia == familia).length;
      expect([total(FamiliaDeTema.neutro), total(FamiliaDeTema.quente), total(FamiliaDeTema.frio)], [5, 3, 8]);
    });

    for (final predefinido in temasPredefinidos) {
      for (final alto in [false, true]) {
        test(
          '${predefinido.id}${alto ? ' em alto contraste' : ''}: os três textos passam de 4,5:1 nas superfícies que o app usa',
          () {
            final tema = temaDe(predefinido, altoContraste: alto);
            for (final superficie in [tema.raised, tema.overlay, tema.hover]) {
              for (final (nome, texto) in [('text1', tema.text1), ('text2', tema.text2), ('text3', tema.text3)]) {
                expect(contraste(texto, superficie), greaterThanOrEqualTo(4.5), reason: nome);
              }
            }
          },
        );
      }

      test('${predefinido.id}: o anel do destaque passa de 3:1 e o texto invertido sobre o destaque, de 4,5:1', () {
        final tema = temaDe(predefinido);
        expect(contraste(tema.accent, tema.overlay), greaterThanOrEqualTo(3));
        expect(contraste(Cores.textInv, tema.accent), greaterThanOrEqualTo(4.5));
      });

      test(
        '${predefinido.id}: a hierarquia dos textos se mantém, text1 mais claro que text2 e text2 mais claro que text3',
        () {
          final tema = temaDe(predefinido);
          expect(tema.text1.computeLuminance(), greaterThan(tema.text2.computeLuminance()));
          expect(tema.text2.computeLuminance(), greaterThan(tema.text3.computeLuminance()));
        },
      );
    }

    test('só o Musgo precisa de texto terciário mais claro que o padrão, e só um pouco', () {
      final diferentes = [
        for (final t in temasPredefinidos)
          if (temaDe(t).text3 != Cores.text3) t.id,
      ];
      expect(diferentes, ['musgo']);
      final musgo = temaDe(temasPredefinidos.firstWhere((t) => t.id == 'musgo'));
      expect(musgo.text3.computeLuminance(), greaterThan(Cores.text3.computeLuminance()));
      expect(contraste(musgo.text3, musgo.hover), inInclusiveRange(4.5, 4.6));
    });
  });

  group('as superfícies derivadas, calculadas à mão com a fórmula do Kotlin', () {
    test('o Solar (dourado sobre o fundo void) tem exatamente estes bytes', () {
      final solar = Tema.derivar(destaque: 'gold', fundo: 'void');

      expect(solar.vazio, const Color(0xFF030308));
      expect(solar.base, const Color(0xFF0A0A17));
      expect(solar.raised, const Color(0xFF0F0F24));
      expect(solar.overlay, const Color(0xFF1A1A2F));
      expect(solar.hover, const Color(0xFF222237));
      expect(solar.active, const Color(0xFF2A2A3F));
      expect(solar.borderDim, const Color(0xFF353555));
      expect(solar.borderMid, const Color(0xFF47476E));
      expect(solar.accent, const Color(0xFFC9A96E));
    });
  });

  group('a igualdade do Tema olha cada um dos 17 campos', () {
    const outra = Color(0xFF123456);
    const campos = [
      'vazio',
      'base',
      'raised',
      'overlay',
      'hover',
      'active',
      'accent',
      'accentDim',
      'anelApagado',
      'borderDim',
      'borderMid',
      'text1',
      'text2',
      'text3',
      'veu',
      'camadaSobre',
      'comBordaDeRepouso',
    ];

    Tema variante(String campo) {
      Color cor(String nome, Color original) => nome == campo ? outra : original;
      const base = Tema.fabrica;
      return Tema(
        vazio: cor('vazio', base.vazio),
        base: cor('base', base.base),
        raised: cor('raised', base.raised),
        overlay: cor('overlay', base.overlay),
        hover: cor('hover', base.hover),
        active: cor('active', base.active),
        accent: cor('accent', base.accent),
        accentDim: cor('accentDim', base.accentDim),
        anelApagado: cor('anelApagado', base.anelApagado),
        borderDim: cor('borderDim', base.borderDim),
        borderMid: cor('borderMid', base.borderMid),
        text1: cor('text1', base.text1),
        text2: cor('text2', base.text2),
        text3: cor('text3', base.text3),
        veu: cor('veu', base.veu),
        camadaSobre: cor('camadaSobre', base.camadaSobre),
        comBordaDeRepouso: campo == 'comBordaDeRepouso' ? !base.comBordaDeRepouso : base.comBordaDeRepouso,
      );
    }

    for (final campo in campos) {
      test('mudar só $campo deixa de ser igual', () {
        expect(variante(campo), isNot(Tema.fabrica));
        expect(Tema.fabrica, isNot(variante(campo)));
      });
    }

    test('sem mudar nada continua igual', () {
      expect(variante('nenhum'), Tema.fabrica);
      expect(variante('nenhum').hashCode, Tema.fabrica.hashCode);
    });
  });
}
