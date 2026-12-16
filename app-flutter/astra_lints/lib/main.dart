import 'package:analysis_server_plugin/plugin.dart';
import 'package:analysis_server_plugin/registry.dart';

import 'src/arquivo_grande.dart';
import 'src/build_grande.dart';
import 'src/cor_fixa.dart';
import 'src/sem_comentario.dart';
import 'src/texto_solto.dart';
import 'src/valor_solto.dart';

final plugin = AstraLints();

class AstraLints extends Plugin {
  @override
  String get name => 'astra_lints';

  @override
  void register(PluginRegistry registry) {
    registry.registerWarningRule(ArquivoGrande());
    registry.registerWarningRule(BuildGrande());
    registry.registerWarningRule(CorFixa());
    registry.registerWarningRule(SemComentario());
    registry.registerWarningRule(TextoSolto());
    registry.registerWarningRule(ValorSolto());
  }
}
