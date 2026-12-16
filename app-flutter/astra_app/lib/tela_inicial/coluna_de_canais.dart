import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/constelacoes.dart' show Canal, GrupoDeCanais;
import 'package:astra_app/tela_inicial/coluna.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class ColunaDeCanais extends StatelessWidget {
  const ColunaDeCanais({super.key, required this.grupos, required this.aberto, required this.aoAbrir});

  final List<GrupoDeCanais> grupos;
  final String? aberto;
  final ValueChanged<Canal> aoAbrir;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Coluna(
      titulo: textos.canaisTitulo,
      filhos: [
        if (grupos.isEmpty) Text(textos.canaisVazio, style: context.tema.apoio),
        for (final (posicao, grupo) in grupos.indexed) ...[
          if (posicao > 0) const SizedBox(height: Espacos.respiroDoDialogo),
          if (grupo.categoria case final categoria?) ...[
            Text(categoria, style: context.tema.apoio),
            const SizedBox(height: Espacos.respiroDoMenu),
          ],
          for (final (indice, canal) in grupo.canais.indexed) ...[
            if (indice > 0) const SizedBox(height: Espacos.rodapeDoDialogo),
            _ItemDeCanal(canal, selecionado: canal.id == aberto, aoAbrir: () => aoAbrir(canal)),
          ],
        ],
      ],
    );
  }
}

class _ItemDeCanal extends StatelessWidget {
  const _ItemDeCanal(this.canal, {required this.selecionado, required this.aoAbrir});

  final Canal canal;
  final bool selecionado;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return ItemDeLista(
      aoToque: canal.voz ? null : aoAbrir,
      selecionado: selecionado,
      child: Semantics(
        label: canal.voz ? textos.canaisRotuloDeVoz(canal.nome) : textos.canaisRotuloDeTexto(canal.nome),
        excludeSemantics: true,
        child: Text(
          canal.voz ? textos.canaisItemDeVoz(canal.nome) : '# ${canal.nome}',
          style: context.tema.corpo,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
