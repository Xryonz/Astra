import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/preferencias.dart';
import 'package:astra_app/src/rust/api/preferencias.dart' show PlanoDeFundo, Preferencias;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AbaDeAparencia extends StatelessWidget {
  const AbaDeAparencia({super.key, required this.preferencias, required this.aoMudar});

  final Preferencias preferencias;
  final ValueChanged<Preferencias> aoMudar;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Espacos.respiroDoDialogo,
      children: [
        GradeDeTemas(
          destaque: preferencias.destaque,
          fundo: preferencias.fundo,
          titulos: (
            neutro: textos.configuracoesAparenciaNeutros,
            quente: textos.configuracoesAparenciaQuentes,
            frio: textos.configuracoesAparenciaFrios,
          ),
          aoEscolher: (tema) => aoMudar(preferencias.com(destaque: tema.destaque, fundo: tema.fundo)),
        ),
        GrupoDeConfiguracao(
          children: [
            LinhaDeOpcoes<PlanoDeFundo>(
              rotulo: textos.configuracoesAparenciaFundo,
              descricao: textos.configuracoesAparenciaFundoDescricao,
              opcoes: [
                (valor: PlanoDeFundo.liso, rotulo: textos.configuracoesFundoLiso),
                (valor: PlanoDeFundo.estrelas, rotulo: textos.configuracoesFundoEstrelas),
              ],
              escolhida: preferencias.planoDeFundo,
              aoEscolher: (valor) => aoMudar(preferencias.com(planoDeFundo: valor)),
            ),
          ],
        ),
      ],
    );
  }
}
