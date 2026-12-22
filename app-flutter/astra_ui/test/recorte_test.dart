import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

ControleDoRecorte controle(double largura, double altura) => ControleDoRecorte(imagem: Size(largura, altura));

int avisos(ControleDoRecorte controle, void Function() mudar) {
  var vezes = 0;
  controle.addListener(() => vezes++);
  mudar();
  return vezes;
}

void main() {
  group('quadro inicial', () {
    test('imagem larga: o quadrado do tamanho da altura, no meio', () {
      expect(controle(400, 200).quadro, (x: 100, y: 0, lado: 200));
    });

    test('imagem alta: o quadrado do tamanho da largura, no meio', () {
      expect(controle(200, 400).quadro, (x: 0, y: 100, lado: 200));
    });

    test('imagem quadrada: a imagem toda', () {
      expect(controle(120, 120).quadro, (x: 0, y: 0, lado: 120));
    });

    test('começa sem zoom e com o centro da imagem', () {
      final inicial = controle(400, 200);
      expect(inicial.zoom, 1);
      expect(inicial.centro, const Offset(200, 100));
      expect(inicial.ladoVisivel, 200);
    });
  });

  group('zoom', () {
    test('zoom 2 mostra metade do lado, no mesmo centro', () {
      final c = controle(400, 200)..definirZoom(2);
      expect(c.quadro, (x: 150, y: 50, lado: 100));
      expect(c.ladoVisivel, 100);
    });

    test('aproximar e afastar andam um passo de 0,25', () {
      final c = controle(400, 200)..aproximar();
      expect(c.zoom, 1.25);
      c.aproximar();
      expect(c.zoom, 1.5);
      c.afastar();
      expect(c.zoom, 1.25);
    });

    test('o zoom fica entre 1 e 4', () {
      final c = controle(400, 200)..definirZoom(9);
      expect(c.zoom, 4);
      c.definirZoom(0.2);
      expect(c.zoom, 1);
    });

    test('só pode aproximar abaixo de 4 e só pode afastar acima de 1', () {
      final c = controle(400, 200);
      expect((c.podeAproximar, c.podeAfastar), (true, false));
      c.definirZoom(2);
      expect((c.podeAproximar, c.podeAfastar), (true, true));
      c.definirZoom(4);
      expect((c.podeAproximar, c.podeAfastar), (false, true));
    });

    test('aproximar no limite não muda nada nem avisa', () {
      final c = controle(400, 200)..definirZoom(4);
      expect(avisos(c, c.aproximar), 0);
      expect(c.zoom, 4);
    });

    test('afastar no limite não muda nada nem avisa', () {
      final c = controle(400, 200);
      expect(avisos(c, c.afastar), 0);
      expect(c.zoom, 1);
    });

    test('mudar o zoom avisa uma vez', () {
      final c = controle(400, 200);
      expect(avisos(c, () => c.definirZoom(2)), 1);
    });

    test('afastar traz de volta para dentro o centro que ficou perto da borda', () {
      final c = controle(400, 200)
        ..definirZoom(4)
        ..mover(const Offset(1000, 1000));
      expect(c.quadro, (x: 350, y: 150, lado: 50));
      c.definirZoom(1);
      expect(c.centro, const Offset(300, 100));
      expect(c.quadro, (x: 200, y: 0, lado: 200));
    });
  });

  group('mover', () {
    test('anda em pixels da imagem', () {
      final c = controle(400, 200)
        ..definirZoom(2)
        ..mover(const Offset(20, -10));
      expect(c.quadro, (x: 170, y: 40, lado: 100));
    });

    test('para na borda direita e de baixo', () {
      final c = controle(400, 200)
        ..definirZoom(2)
        ..mover(const Offset(1000, 1000));
      expect(c.centro, const Offset(350, 150));
      expect(c.quadro, (x: 300, y: 100, lado: 100));
    });

    test('para na borda esquerda e de cima', () {
      final c = controle(400, 200)
        ..definirZoom(2)
        ..mover(const Offset(-1000, -1000));
      expect(c.centro, const Offset(50, 50));
      expect(c.quadro, (x: 0, y: 0, lado: 100));
    });

    test('sem zoom a imagem só anda no eixo mais comprido', () {
      final c = controle(400, 200)..mover(const Offset(30, 30));
      expect(c.quadro, (x: 130, y: 0, lado: 200));
    });

    test('mover para onde já está não avisa', () {
      final c = controle(400, 200);
      expect(avisos(c, () => c.mover(const Offset(0, 50))), 0);
      expect(avisos(c, () => c.mover(Offset.zero)), 0);
    });

    test('mover avisa uma vez', () {
      final c = controle(400, 200)..definirZoom(2);
      expect(avisos(c, () => c.mover(const Offset(5, 0))), 1);
    });
  });

  group('arredondamento', () {
    test('o quadro nunca sai da imagem nem fica sem lado, em qualquer tamanho, zoom e posição', () {
      for (final tamanho in const [
        Size(1, 1),
        Size(3, 2),
        Size(101, 101),
        Size(1000, 333),
        Size(333, 1000),
        Size(7, 640),
      ]) {
        for (var zoom = 1.0; zoom <= 4; zoom += 0.25) {
          for (final deslocamento in const [
            Offset(-5000, -5000),
            Offset(5000, 5000),
            Offset(17.3, -9.1),
            Offset.zero,
          ]) {
            final c = ControleDoRecorte(imagem: tamanho)
              ..definirZoom(zoom)
              ..mover(deslocamento);
            final q = c.quadro;
            final onde = '$tamanho zoom $zoom $deslocamento $q';
            expect(q.lado, greaterThanOrEqualTo(1), reason: onde);
            expect(q.x, greaterThanOrEqualTo(0), reason: onde);
            expect(q.y, greaterThanOrEqualTo(0), reason: onde);
            expect(q.x + q.lado, lessThanOrEqualTo(tamanho.width), reason: onde);
            expect(q.y + q.lado, lessThanOrEqualTo(tamanho.height), reason: onde);
          }
        }
      }
    });

    test('lado fracionário arredonda para o inteiro mais perto', () {
      expect((controle(101, 101)..definirZoom(2)).quadro.lado, 51);
      expect((controle(100, 100)..definirZoom(3)).quadro.lado, 33);
    });

    test('a posição arredonda para o inteiro mais perto, não para baixo', () {
      expect((controle(100, 100)..definirZoom(1.5)).quadro, (x: 17, y: 17, lado: 67));
    });

    test('imagem de um pixel dá um quadro de um pixel mesmo com zoom', () {
      expect((controle(1, 1)..definirZoom(4)).quadro, (x: 0, y: 0, lado: 1));
    });
  });
}
