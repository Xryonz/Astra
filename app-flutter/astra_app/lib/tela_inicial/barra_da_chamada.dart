import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/constelacoes.dart' show Constelacao;
import 'package:astra_app/tela_inicial/barra_de_voz.dart';
import 'package:astra_app/voz.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

class BarraDaChamada extends StatelessWidget {
  const BarraDaChamada({super.key, required this.chamada, required this.constelacoes, required this.voz});

  final ValueListenable<SituacaoDaChamada?> chamada;
  final List<Constelacao> constelacoes;
  final Voz voz;

  String _nomeDaSala(BuildContext context, String canal) =>
      constelacoes
          .expand((constelacao) => constelacao.grupos)
          .expand((grupo) => grupo.canais)
          .where((item) => item.id == canal)
          .firstOrNull
          ?.nome ??
      Textos.of(context).vozSalaDesconhecida;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SituacaoDaChamada?>(
    valueListenable: chamada,
    builder: (context, situacao, _) => situacao == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: Espacos.rodapeDoDialogo),
            child: BarraDeVoz(
              sala: _nomeDaSala(context, situacao.canal),
              situacao: situacao,
              aoSilenciar: () => voz.silenciar(silenciado: !situacao.mudo),
              aoEnsurdecer: () => voz.ensurdecer(ensurdecido: !situacao.surdo),
              aoSair: voz.sair,
            ),
          ),
  );
}
