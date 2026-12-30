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
}
