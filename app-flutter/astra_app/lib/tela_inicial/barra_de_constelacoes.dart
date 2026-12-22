import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/constelacoes.dart' show Constelacao;
import 'package:astra_app/src/rust/api/sessao.dart' show Usuario;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
    required this.aoBuscar,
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
  final VoidCallback aoBuscar;
  final VoidCallback aoAbrirConfiguracoes;

  ItemDaBarra _item(BuildContext context, Textos textos, Constelacao constelacao) {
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
          Text(constelacao.nome, style: context.tema.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(contagem, style: context.tema.apoio),
          if (aviso != null) Text(aviso, style: context.tema.apoio),
        ],
      ),
      child: Text(inicialDoNome(constelacao.nome), style: context.tema.corpo),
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
              balao: Text(textos.sussurrosTitulo, style: context.tema.corpo),
              child: Text(inicialDoNome(textos.sussurrosTitulo), style: context.tema.corpo),
            ),
            ItemDaBarra(
              rotulo: textos.buscaTitulo,
              aoToque: aoBuscar,
              balao: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(textos.buscaTitulo, style: context.tema.corpo),
                  Text(textos.buscaAtalho, style: context.tema.apoio),
                ],
              ),
              child: Icon(LucideIcons.search, size: Medidas.icone, color: context.tema.text1),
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
                    filhos: [for (final constelacao in lista) _item(context, textos, constelacao)],
                  ),
          ),
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        BarraLateral(
          filhos: [
            ItemDaBarra(
              rotulo: textos.configuracoesTitulo,
              aoToque: aoAbrirConfiguracoes,
              balao: Text(textos.configuracoesTitulo, style: context.tema.corpo),
              child: Text(inicialDoNome(textos.configuracoesTitulo), style: context.tema.corpo),
            ),
            ItemDaBarra(
              rotulo: textos.barraConectadoComo(usuario.nomeDeExibicao),
              balao: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(usuario.nomeDeExibicao, style: context.tema.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(textos.barraConectado, style: context.tema.apoio),
                ],
              ),
              child: Text(inicialDoNome(usuario.nomeDeExibicao), style: context.tema.corpo),
            ),
            ItemDaBarra(
              rotulo: textos.barraSair,
              aoToque: sair,
              child: Text(textos.barraSair, style: context.tema.apoio.copyWith(color: Cores.danger)),
            ),
          ],
        ),
      ],
    );
  }
}
