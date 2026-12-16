import 'package:astra_app/src/rust/api/envio_de_anexos.dart' as nucleo;
import 'package:astra_app/src/rust/api/envio_de_anexos.dart' show EventoDoEnvio;
import 'package:file_selector/file_selector.dart';

class ArquivoEscolhido {
  const ArquivoEscolhido({required this.caminho, required this.nome, required this.tamanho});

  final String caminho;
  final String nome;
  final int tamanho;
}

typedef EnvioComAnexos = Stream<EventoDoEnvio> Function(String texto, String? respondeA, List<String> caminhos);

class EnvioDeAnexos {
  const EnvioDeAnexos({required this.selecionar, required this.enviar});

  final Future<List<ArquivoEscolhido>> Function() selecionar;
  final EnvioComAnexos enviar;
}

Future<List<ArquivoEscolhido>> selecionarArquivos() async => [
  for (final arquivo in await openFiles())
    ArquivoEscolhido(caminho: arquivo.path, nome: arquivo.name, tamanho: await arquivo.length()),
];

class ApiDeAnexos {
  const ApiDeAnexos({
    this.selecionar = selecionarArquivos,
    this.enviarNoCanal = nucleo.enviarMensagemComAnexos,
    this.enviarNoSussurro = nucleo.enviarNoSussurroComAnexos,
  });

  final Future<List<ArquivoEscolhido>> Function() selecionar;
  final Stream<EventoDoEnvio> Function({
    required String canal,
    required String conteudo,
    String? respondeA,
    required List<String> caminhos,
  })
  enviarNoCanal;
  final Stream<EventoDoEnvio> Function({
    required String conversa,
    required String conteudo,
    String? respondeA,
    required List<String> caminhos,
  })
  enviarNoSussurro;

  EnvioDeAnexos paraCanal(String canal) => EnvioDeAnexos(
    selecionar: selecionar,
    enviar: (texto, respondeA, caminhos) =>
        enviarNoCanal(canal: canal, conteudo: texto, respondeA: respondeA, caminhos: caminhos),
  );

  EnvioDeAnexos paraSussurro(String conversa) => EnvioDeAnexos(
    selecionar: selecionar,
    enviar: (texto, respondeA, caminhos) =>
        enviarNoSussurro(conversa: conversa, conteudo: texto, respondeA: respondeA, caminhos: caminhos),
  );
}
