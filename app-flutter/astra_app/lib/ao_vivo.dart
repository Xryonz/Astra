import 'package:astra_app/src/rust/api/ao_vivo.dart' as nucleo;
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, PresencaAoVivo;
import 'package:astra_app/src/rust/api/membros.dart' as membros;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros;
import 'package:astra_app/src/rust/api/perfil_ao_vivo.dart' as perfis;
import 'package:astra_app/src/rust/api/perfil_ao_vivo.dart' show PerfilAoVivo;
import 'package:astra_app/src/rust/api/sussurros.dart' as sussurros;
import 'package:astra_app/src/rust/api/sussurros.dart' show Sussurro;

class AoVivo {
  const AoVivo({
    this.iniciar = nucleo.iniciarAoVivo,
    this.iniciarPresenca = nucleo.iniciarPresenca,
    this.parar = nucleo.pararAoVivo,
    this.acompanhar = nucleo.acompanharCanal,
    this.acompanharSussurro = nucleo.acompanharSussurro,
    this.iniciarPerfis = perfis.iniciarPerfis,
    this.perfilNosMembros = membros.aplicarPerfilNosMembros,
    this.perfilNosSussurros = sussurros.aplicarPerfilNosSussurros,
  });

  final Stream<MensagemAoVivo> Function() iniciar;
  final Stream<PresencaAoVivo> Function() iniciarPresenca;
  final void Function() parar;
  final void Function({String? canal}) acompanhar;
  final void Function({String? conversa}) acompanharSussurro;
  final Stream<PerfilAoVivo> Function() iniciarPerfis;
  final List<GrupoDeMembros> Function({required List<GrupoDeMembros> grupos, required PerfilAoVivo perfil})
  perfilNosMembros;
  final List<Sussurro> Function({required List<Sussurro> sussurros, required PerfilAoVivo perfil}) perfilNosSussurros;
}
