import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/sussurros.dart' as nucleo;
import 'package:astra_app/src/rust/api/sussurros.dart' show Sussurro;

class ApiDeSussurros {
  const ApiDeSussurros({
    this.listar = nucleo.listarSussurros,
    this.abrir = nucleo.abrirSussurro,
    this.listarMensagens = nucleo.listarMensagensDoSussurro,
    this.enviar = nucleo.enviarNoSussurro,
    this.apagar = nucleo.apagarNoSussurro,
  });

  final Future<List<Sussurro>> Function() listar;
  final Future<Sussurro> Function({required String pessoa}) abrir;
  final Future<PaginaDeMensagens> Function({required String conversa, String? antes}) listarMensagens;
  final Future<Mensagem> Function({required String conversa, required String conteudo, String? respondeA}) enviar;
  final Future<void> Function({required String conversa, required String mensagem}) apagar;
}
