import 'package:astra_app/src/rust/api/ao_vivo.dart' as nucleo;
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, PresencaAoVivo;

class AoVivo {
  const AoVivo({
    this.iniciar = nucleo.iniciarAoVivo,
    this.iniciarPresenca = nucleo.iniciarPresenca,
    this.parar = nucleo.pararAoVivo,
    this.acompanhar = nucleo.acompanharCanal,
    this.acompanharSussurro = nucleo.acompanharSussurro,
  });

  final Stream<MensagemAoVivo> Function() iniciar;
  final Stream<PresencaAoVivo> Function() iniciarPresenca;
  final void Function() parar;
  final void Function({String? canal}) acompanhar;
  final void Function({String? conversa}) acompanharSussurro;
}
