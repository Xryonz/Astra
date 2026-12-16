import 'package:flutter/widgets.dart';

import 'botao.dart';
import 'superficie.dart';
import 'tema.dart';
import 'tokens.dart';

class AnexoPendente {
  const AnexoPendente({required this.nome, this.detalhe});

  final String nome;
  final String? detalhe;
}

class AnexosPendentes extends StatelessWidget {
  const AnexosPendentes({super.key, required this.anexos, required this.rotuloDeRemover, required this.aoRemover});

  final List<AnexoPendente> anexos;
  final String rotuloDeRemover;
  final void Function(int indice)? aoRemover;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Espacos.rodapeDoDialogo,
    runSpacing: Espacos.rodapeDoDialogo,
    children: [
      for (final (indice, anexo) in anexos.indexed)
        _Pendente(
          anexo: anexo,
          rotuloDeRemover: rotuloDeRemover,
          aoRemover: aoRemover == null ? null : () => aoRemover!(indice),
        ),
    ],
  );
}

class _Pendente extends StatelessWidget {
  const _Pendente({required this.anexo, required this.rotuloDeRemover, required this.aoRemover});

  final AnexoPendente anexo;
  final String rotuloDeRemover;
  final VoidCallback? aoRemover;

  @override
  Widget build(BuildContext context) => Cartao(
    respiro: const EdgeInsets.fromLTRB(
      Espacos.cartaoX,
      Espacos.respiroDoMenu,
      Espacos.respiroDoMenu,
      Espacos.respiroDoMenu,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Medidas.nomeDeArquivoMaximo),
            child: Text(anexo.nome, style: context.tema.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
        if (anexo.detalhe case final detalhe?) ...[
          const SizedBox(width: Espacos.rodapeDoDialogo),
          Text(detalhe, style: context.tema.apoio),
        ],
        const SizedBox(width: Espacos.rodapeDoDialogo),
        Botao(texto: rotuloDeRemover, aoToque: aoRemover, variante: VarianteDeBotao.secundario),
      ],
    ),
  );
}
