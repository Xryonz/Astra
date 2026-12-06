import 'package:astra_app/src/rust/api/ao_vivo.dart' as nucleo;
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo;

class AoVivo {
  const AoVivo({
    this.iniciar = nucleo.iniciarAoVivo,
    this.parar = nucleo.pararAoVivo,
    this.acompanhar = nucleo.acompanharCanal,
  });

  final Stream<MensagemAoVivo> Function() iniciar;
  final void Function() parar;
  final void Function({String? canal}) acompanhar;
}
