import 'package:astra_app/src/rust/api/fixadas.dart' as nucleo;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;

class ApiDeFixadas {
  const ApiDeFixadas({
    this.fixar = nucleo.fixarMensagem,
    this.desafixar = nucleo.desafixarMensagem,
    this.listar = nucleo.listarFixadas,
  });

  final Future<void> Function({required String canal, required String mensagem}) fixar;
  final Future<void> Function({required String canal, required String mensagem}) desafixar;
  final Future<List<Mensagem>> Function({required String canal}) listar;
}
