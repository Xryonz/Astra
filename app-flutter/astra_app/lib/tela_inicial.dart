import 'package:astra_app/src/rust/api/sessao.dart' show Usuario;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class TelaInicial extends StatelessWidget {
  const TelaInicial({super.key, required this.usuario, required this.sair});

  final Usuario usuario;
  final VoidCallback sair;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Conectado como ${usuario.nomeDeExibicao}', style: Tipos.corpo),
        const SizedBox(height: Espacos.respiroDoDialogo),
        Botao(texto: 'Sair', aoToque: sair, variante: VarianteDeBotao.secundario),
      ],
    ),
  );
}
