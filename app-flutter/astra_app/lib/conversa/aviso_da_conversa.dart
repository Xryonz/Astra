import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AvisoDaConversa extends StatelessWidget {
  const AvisoDaConversa({super.key, required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(texto, style: context.tema.rotulo.copyWith(color: Cores.danger)),
      ),
      const SizedBox(height: Espacos.rodapeDoDialogo),
    ],
  );
}
