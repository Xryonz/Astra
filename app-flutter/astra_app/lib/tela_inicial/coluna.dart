import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/titulo_da_coluna.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const larguraDaColunaLateral = 320.0;

class Coluna extends StatelessWidget {
  const Coluna({super.key, required this.titulo, required this.filhos, this.aoVoltar});

  final String titulo;
  final List<Widget> filhos;
  final VoidCallback? aoVoltar;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (aoVoltar case final voltar?)
        Align(
          alignment: Alignment.centerLeft,
          child: BotaoDeVoltar(
            destino: titulo,
            rotulo: Textos.of(context).colunaVoltarPara(titulo),
            aoToque: voltar,
            autofoco: true,
          ),
        )
      else
        TituloDaColuna(titulo: titulo),
      const SizedBox(height: Espacos.rodapeDoDialogo),
      Flexible(
        child: Cartao(
          sobreOFundo: true,
          raio: Raios.colunaDeCanais,
          comBorda: context.tema.comBordaDeRepouso,
          child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: filhos),
        ),
      ),
    ],
  );
}
