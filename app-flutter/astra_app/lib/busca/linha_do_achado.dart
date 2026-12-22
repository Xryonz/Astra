import 'dart:async';

import 'package:astra_app/busca/trecho_do_achado.dart';
import 'package:astra_app/conversa/linhas_do_dia.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/busca.dart' show ResultadoDeBusca;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class LinhaDoAchado extends StatelessWidget {
  const LinhaDoAchado({
    super.key,
    required this.achado,
    required this.termo,
    required this.marcada,
    required this.aoToque,
  });

  final ResultadoDeBusca achado;
  final String termo;
  final bool marcada;
  final VoidCallback aoToque;

  String _quando(Textos textos) {
    final instante = DateTime.tryParse(achado.criadaEm)?.toLocal();
    if (instante == null) return '';
    return textos.buscaQuando(rotuloDoDia(textos, instante, DateTime.now()), horaCurta(instante));
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final quando = _quando(textos);
    final trecho = partesDoTrecho(achado.conteudo, termo).map((parte) => parte.texto).join();
    return _SempreVisivel(
      marcada: marcada,
      child: ItemDeLista(
        aoToque: aoToque,
        selecionado: marcada,
        child: Semantics(
          label: textos.buscaRotuloDoAchado(
            achado.autor,
            achado.nomeDoCanal,
            achado.nomeDaConstelacao,
            quando,
            trecho,
          ),
          excludeSemantics: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AvatarDeInicial(nome: achado.autor, foto: achado.avatar),
              const SizedBox(width: Espacos.rodapeDoDialogo),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            achado.autor,
                            style: context.tema.corpo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: Espacos.rodapeDoDialogo),
                        Text(quando, style: context.tema.apoio),
                      ],
                    ),
                    Text(
                      textos.buscaLocal(achado.nomeDoCanal, achado.nomeDaConstelacao),
                      style: context.tema.apoio,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: Espacos.respiroDoMenu),
                    TrechoDoAchado(conteudo: achado.conteudo, termo: termo),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SempreVisivel extends StatefulWidget {
  const _SempreVisivel({required this.marcada, required this.child});

  final bool marcada;
  final Widget child;

  @override
  State<_SempreVisivel> createState() => _SempreVisivelState();
}

class _SempreVisivelState extends State<_SempreVisivel> {
  @override
  void didUpdateWidget(_SempreVisivel antiga) {
    super.didUpdateWidget(antiga);
    if (!widget.marcada || antiga.marcada) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(Scrollable.ensureVisible(context));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
