import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class ListaDeMensagens extends StatelessWidget {
  const ListaDeMensagens({
    super.key,
    required this.rolagem,
    required this.centro,
    required this.historia,
    required this.aoFim,
    required this.aoMudarMetricas,
  });

  final ScrollController rolagem;
  final Key centro;
  final List<Widget> historia;
  final List<Widget> aoFim;
  final VoidCallback aoMudarMetricas;

  @override
  Widget build(BuildContext context) {
    final indicePorChave = {for (final (indice, linha) in historia.indexed) ?linha.key: indice};
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        aoMudarMetricas();
        return false;
      },
      child: CustomScrollView(
        controller: rolagem,
        reverse: true,
        center: centro,
        slivers: [
          SliverList.builder(
            itemCount: aoFim.length,
            itemBuilder: (context, indice) => Padding(
              padding: const EdgeInsets.only(top: Espacos.rodapeDoDialogo),
              child: aoFim[indice],
            ),
          ),
          SliverList.separated(
            key: centro,
            itemCount: historia.length,
            itemBuilder: (context, indice) => historia[indice],
            findItemIndexCallback: (chave) => indicePorChave[chave],
            separatorBuilder: (context, indice) => const SizedBox(height: Espacos.rodapeDoDialogo),
          ),
        ],
      ),
    );
  }
}
