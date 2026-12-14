import 'package:astra_app/conversa/anexos_da_mensagem.dart';
import 'package:astra_app/src/rust/api/anexos.dart' show Anexo;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';

Anexo anexo({
  String tipo = 'image/png',
  String nome = 'foto.png',
  String url = 'https://cdn.exemplo/foto.png',
  String? miniatura,
  int? tamanho,
  int? largura,
  int? altura,
  bool figurinha = false,
}) => Anexo(
  url: url,
  miniatura: miniatura,
  tipo: tipo,
  nome: nome,
  tamanho: tamanho,
  largura: largura,
  altura: altura,
  figurinha: figurinha,
);

AnexoDaMensagem unico(Anexo a) => anexosDaMensagem(textosPt, [a]).single;

void main() {
  group('anexosDaMensagem', () {
    test('sem anexos a lista é vazia', () {
      expect(anexosDaMensagem(textosPt, const []), isEmpty);
    });

    test('imagem comum leva endereço, miniatura, medidas e o texto de falha', () {
      final visual = unico(
        anexo(
          miniatura: 'https://cdn.exemplo/foto_t.webp',
          largura: 640,
          altura: 480,
          figurinha: true,
        ),
      ) as ImagemDeAnexo;

      expect(visual.rotulo, 'Imagem foto.png');
      expect(visual.url, 'https://cdn.exemplo/foto.png');
      expect(visual.miniatura, 'https://cdn.exemplo/foto_t.webp');
      expect((visual.largura, visual.altura, visual.figurinha), (640, 480, true));
      expect(visual.textoDeFalha, 'Imagem indisponível');
      expect(visual.animacao, isNull);
    });

    test('GIF vem com selo e rótulos de reproduzir e parar, e se lê como GIF', () {
      final visual = unico(anexo(tipo: 'image/gif', nome: 'g.gif')) as ImagemDeAnexo;

      expect(visual.rotulo, 'GIF g.gif');
      expect(visual.animacao?.selo, 'GIF');
      expect(visual.animacao?.rotuloDeReproduzir, 'Reproduzir g.gif');
      expect(visual.animacao?.rotuloDeParar, 'Parar g.gif');
    });

    test('o tipo em maiúsculas vale igual', () {
      expect(unico(anexo(tipo: 'IMAGE/GIF')), isA<ImagemDeAnexo>().having((i) => i.animacao, 'animacao', isNotNull));
    });

    test('SVG não se desenha: vira arquivo', () {
      expect(unico(anexo(tipo: 'image/svg+xml', nome: 'a.svg')), isA<ArquivoDeAnexo>());
    });

    test('PDF, áudio e tipo desconhecido viram arquivo', () {
      final tipos = ['application/pdf', 'audio/mpeg', ''];

      expect(tipos.map((tipo) => unico(anexo(tipo: tipo))), everyElement(isA<ArquivoDeAnexo>()));
    });

    test('arquivo mostra o nome e o tamanho, e o rótulo leva os dois', () {
      final visual = unico(anexo(tipo: 'application/pdf', nome: 'relatório.pdf', tamanho: 2621440)) as ArquivoDeAnexo;

      expect(visual.nome, 'relatório.pdf');
      expect(visual.detalhe, '2,5 MB');
      expect(visual.rotulo, 'Arquivo relatório.pdf, 2,5 MB');
    });

    test('arquivo sem tamanho fica só com o nome', () {
      final visual = unico(anexo(tipo: 'application/zip', nome: 'a.zip')) as ArquivoDeAnexo;

      expect((visual.detalhe, visual.rotulo), (null, 'Arquivo a.zip'));
    });

    test('o tamanho muda de unidade em 1 KB e em 1 MB', () {
      String detalhe(int bytes) => (unico(anexo(tipo: 'a/b', tamanho: bytes)) as ArquivoDeAnexo).detalhe!;

      expect(detalhe(0), '0 B');
      expect(detalhe(1023), '1.023 B');
      expect(detalhe(1024), '1,0 KB');
      expect(detalhe(1536), '1,5 KB');
      expect(detalhe(1048576), '1,0 MB');
    });

    test('anexo sem nome usa a palavra Anexo', () {
      expect(unico(anexo(nome: '')).rotulo, 'Imagem Anexo');
      expect(unico(anexo(tipo: 'application/pdf', nome: '')).rotulo, 'Arquivo Anexo');
    });

    test('vários anexos saem na mesma ordem', () {
      final lista = anexosDaMensagem(textosPt, [anexo(nome: 'a.png'), anexo(tipo: 'application/pdf', nome: 'b.pdf')]);

      expect(lista.map((a) => a.rotulo), ['Imagem a.png', 'Arquivo b.pdf']);
    });
  });
}
