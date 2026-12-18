import 'package:astra_app/src/rust/api/voz_ao_vivo.dart' as nucleo;
import 'package:astra_app/src/rust/api/voz_ao_vivo.dart' show PessoasNaSalaDeVoz, PresencaDeVoz;

class Voz {
  const Voz({this.lerPresenca = nucleo.lerPresencaDeVoz, this.iniciarPresenca = nucleo.iniciarPresencaDeVoz});

  final Future<List<PessoasNaSalaDeVoz>> Function({required List<String> canais}) lerPresenca;
  final Stream<PresencaDeVoz> Function() iniciarPresenca;
}
