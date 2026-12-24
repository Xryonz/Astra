import 'package:astra_app/configuracoes/controle_do_perfil.dart';
import 'package:astra_app/cor_do_perfil.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class CampoDaCor extends StatelessWidget {
  const CampoDaCor({super.key, required this.controle});

  final ControleDoPerfil controle;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return ListenableBuilder(
      listenable: controle.cor,
      builder: (context, _) {
        final texto = controle.cor.text;
        final invalida = texto.trim().isNotEmpty && corDoPerfil(texto) == null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Campo(
              rotulo: textos.configuracoesPerfilCor,
              controle: controle.cor,
              aoEnviar: controle.salvar,
              antes: ExcludeSemantics(
                child: SizedBox.square(
                  dimension: Medidas.alvoDoIcone,
                  child: PlacaDeCor(cor: corDoPerfil(texto)),
                ),
              ),
            ),
            Semantics(
              container: true,
              liveRegion: true,
              child: invalida
                  ? Padding(
                      padding: const EdgeInsets.only(top: Espacos.rodapeDoDialogo),
                      child: Text(
                        textos.configuracoesPerfilCorInvalida,
                        style: context.tema.rotulo.copyWith(color: Cores.danger),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }
}
