import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/anexos.dart' show Anexo;
import 'package:astra_ui/astra_ui.dart';

const _bytesPorKilobyte = 1024;
const _bytesPorMegabyte = 1024 * 1024;

List<AnexoDaMensagem> anexosDaMensagem(Textos textos, List<Anexo> anexos) => [
  for (final anexo in anexos) _anexo(textos, anexo),
];

AnexoDaMensagem _anexo(Textos textos, Anexo anexo) {
  final nome = anexo.nome.isEmpty ? textos.anexoSemNome : anexo.nome;
  final tipo = anexo.tipo.toLowerCase();
  if (!_imagemQueSeDesenha(tipo)) {
    final tamanho = switch (anexo.tamanho) {
      final bytes? => tamanhoDoArquivo(textos, bytes),
      null => null,
    };
    return ArquivoDeAnexo(
      rotulo: tamanho == null ? textos.anexoArquivo(nome) : textos.anexoArquivoComTamanho(nome, tamanho),
      nome: nome,
      detalhe: tamanho,
    );
  }
  final animada = tipo == 'image/gif';
  return ImagemDeAnexo(
    rotulo: animada ? textos.anexoGif(nome) : textos.anexoImagem(nome),
    url: anexo.url,
    miniatura: anexo.miniatura,
    largura: anexo.largura,
    altura: anexo.altura,
    figurinha: anexo.figurinha,
    textoDeFalha: textos.anexoImagemIndisponivel,
    animacao: animada
        ? ControleDeAnimacao(
            selo: textos.anexoGifSelo,
            rotuloDeReproduzir: textos.anexoReproduzir(nome),
            rotuloDeParar: textos.anexoParar(nome),
          )
        : null,
  );
}

bool _imagemQueSeDesenha(String tipo) => tipo.startsWith('image/') && tipo != 'image/svg+xml';

String tamanhoDoArquivo(Textos textos, int bytes) => switch (bytes) {
  < _bytesPorKilobyte => textos.anexoBytes(bytes),
  < _bytesPorMegabyte => textos.anexoKilobytes(bytes / _bytesPorKilobyte),
  _ => textos.anexoMegabytes(bytes / _bytesPorMegabyte),
};
