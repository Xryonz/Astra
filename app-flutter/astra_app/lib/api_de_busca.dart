import 'package:astra_app/src/rust/api/busca.dart' as nucleo;
import 'package:astra_app/src/rust/api/busca.dart' show ResultadoDeBusca;

class ApiDeBusca {
  const ApiDeBusca({this.buscar = nucleo.buscarMensagens});

  final Future<List<ResultadoDeBusca>> Function({required String termo}) buscar;
}
