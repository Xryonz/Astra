import 'package:astra_app/banner_do_perfil.dart';
import 'package:astra_app/foto_do_perfil.dart';
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' as nucleo;
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show PerfilEditavel;

class EdicaoDoPerfil {
  const EdicaoDoPerfil({
    this.obter = nucleo.obterPerfilEditavel,
    this.salvar = nucleo.salvarPerfilEditavel,
    this.foto = const FotoDoPerfil(),
    this.banner = const AcoesDoBanner(),
  });

  final Future<PerfilEditavel> Function() obter;
  final Future<PerfilEditavel> Function({required PerfilEditavel original, required PerfilEditavel novo}) salvar;
  final FotoDoPerfil foto;
  final AcoesDoBanner banner;
}
