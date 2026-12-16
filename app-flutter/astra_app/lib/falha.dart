import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class Falha extends StatelessWidget {
  const Falha({super.key, required this.erro, required this.tentarDeNovo});

  final Object erro;
  final VoidCallback tentarDeNovo;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            mensagemDoErro(textos, erro is ErroDeAcesso ? erro as ErroDeAcesso : ErroDeAcesso.servidor),
            style: context.tema.rotulo.copyWith(color: Cores.danger),
          ),
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        Botao(texto: textos.falhaTentarDeNovo, aoToque: tentarDeNovo, variante: VarianteDeBotao.secundario),
      ],
    );
  }
}
