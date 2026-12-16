import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/constelacoes.dart' show Constelacao;
import 'package:astra_app/src/rust/api/sessao.dart' show Usuario;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class BarraDeConstelacoes extends StatelessWidget {
  const BarraDeConstelacoes({
    super.key,
    required this.usuario,
    required this.sair,
    required this.lista,
    required this.escolhida,
    required this.dica,
    required this.aoEscolher,
    required this.nosSussurros,
    required this.aoAbrirSussurros,
    required this.aoAbrirConfiguracoes,
  });

  final Usuario usuario;
  final VoidCallback sair;
  final List<Constelacao> lista;
  final Constelacao? escolhida;
  final String? dica;
  final ValueChanged<String> aoEscolher;
  final bool nosSussurros;
  final VoidCallback aoAbrirSussurros;
  final VoidCallback aoAbrirConfiguracoes;

  ItemDaBarra _item(Textos textos, Constelacao constelacao) {
    final contagem = textos.barraMembros(constelacao.membros, constelacao.online);
    final marcada = !nosSussurros && constelacao.id == escolhida?.id;
    final aviso = marcada ? dica : null;
    return ItemDaBarra(
      rotulo: [
        constelacao.nome,
        contagem,
        if (aviso != null) aviso.toLowerCase(),
      ].join(', '),
      selecionado: marcada,
      aoToque: () => aoEscolher(constelacao.id),
      balao: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(constelacao.nome, style: Tipos.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(contagem, style: Tipos.apoio),
          if (aviso != null) Text(aviso, style: Tipos.apoio),
        ],
      ),
      child: Text(inicialDoNome(constelacao.nome), style: Tipos.corpo),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Column(
      children: [
        BarraLateral(
          selecionado: nosSussurros ? 0 : null,
          filhos: [
            ItemDaBarra(
              rotulo: textos.sussurrosTitulo,
              selecionado: nosSussurros,
              aoToque: aoAbrirSussurros,
              balao: Text(textos.sussurrosTitulo, style: Tipos.corpo),
              child: Text(inicialDoNome(textos.sussurrosTitulo), style: Tipos.corpo),
            ),
          ],
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: lista.isEmpty
                ? null
                : BarraLateral(
                    selecionado: nosSussurros ? null : lista.indexWhere((item) => item.id == escolhida?.id),
                    filhos: [for (final constelacao in lista) _item(textos, constelacao)],
                  ),
          ),
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        BarraLateral(
          filhos: [
            ItemDaBarra(
              rotulo: textos.configuracoesTitulo,
              aoToque: aoAbrirConfiguracoes,
              balao: Text(textos.configuracoesTitulo, style: Tipos.corpo),
              child: Text(inicialDoNome(textos.configuracoesTitulo), style: Tipos.corpo),
            ),
            ItemDaBarra(
              rotulo: textos.barraConectadoComo(usuario.nomeDeExibicao),
              balao: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(usuario.nomeDeExibicao, style: Tipos.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(textos.barraConectado, style: Tipos.apoio),
                ],
              ),
              child: Text(inicialDoNome(usuario.nomeDeExibicao), style: Tipos.corpo),
            ),
            ItemDaBarra(
              rotulo: textos.barraSair,
              aoToque: sair,
              child: Text(textos.barraSair, style: Tipos.apoio.copyWith(color: Cores.danger)),
            ),
          ],
        ),
      ],
    );
  }
}
