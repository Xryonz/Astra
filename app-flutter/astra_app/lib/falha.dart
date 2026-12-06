import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class Falha extends StatelessWidget {
  const Falha({super.key, required this.erro, required this.tentarDeNovo});

  final Object erro;
  final VoidCallback tentarDeNovo;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          mensagemDoErro(erro is ErroDeAcesso ? erro as ErroDeAcesso : ErroDeAcesso.servidor),
          style: Tipos.rotulo.copyWith(color: Cores.danger),
        ),
      ),
      const SizedBox(height: Espacos.rodapeDoDialogo),
      Botao(texto: 'Tentar de novo', aoToque: tentarDeNovo, variante: VarianteDeBotao.secundario),
    ],
  );
}
