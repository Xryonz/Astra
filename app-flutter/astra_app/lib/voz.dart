import 'package:astra_app/src/rust/api/voz.dart' as chamada;
import 'package:astra_app/src/rust/api/voz.dart' show AparelhosDeVoz, EstadoDaVoz;
import 'package:astra_app/src/rust/api/voz_ao_vivo.dart' as nucleo;
import 'package:astra_app/src/rust/api/voz_ao_vivo.dart' show PessoasNaSalaDeVoz, PresencaDeVoz;

class Voz {
  const Voz({
    this.lerPresenca = nucleo.lerPresencaDeVoz,
    this.iniciarPresenca = nucleo.iniciarPresencaDeVoz,
    this.iniciar = chamada.iniciarVoz,
    this.entrar = chamada.entrarNaVoz,
    this.sair = chamada.sairDaVoz,
    this.silenciar = chamada.silenciarMicrofone,
    this.ensurdecer = chamada.ensurdecer,
    this.listarAparelhos = chamada.listarAparelhosDeVoz,
  });

  final Future<List<PessoasNaSalaDeVoz>> Function({required List<String> canais}) lerPresenca;
  final Stream<PresencaDeVoz> Function() iniciarPresenca;
  final Stream<EstadoDaVoz> Function() iniciar;
  final void Function({required String canal}) entrar;
  final void Function() sair;
  final void Function({required bool silenciado}) silenciar;
  final void Function({required bool ensurdecido}) ensurdecer;
  final Future<AparelhosDeVoz> Function() listarAparelhos;
}
