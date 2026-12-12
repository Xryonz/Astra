import 'package:astra_app/src/rust/api/constelacoes.dart' show Constelacao;
import 'package:astra_app/src/rust/api/sessao.dart' show Usuario;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

String _contagem(Constelacao constelacao) {
  final membros = constelacao.membros;
  return '$membros ${membros == 1 ? 'membro' : 'membros'} · ${constelacao.online} online';
}

class BarraDeConstelacoes extends StatelessWidget {
  const BarraDeConstelacoes({
    super.key,
    required this.usuario,
    required this.sair,
    required this.lista,
    required this.escolhida,
    required this.dica,
    required this.aoEscolher,
  });

  final Usuario usuario;
  final VoidCallback sair;
  final List<Constelacao> lista;
  final Constelacao? escolhida;
  final String? dica;
  final ValueChanged<String> aoEscolher;

  ItemDaBarra _item(Constelacao constelacao) {
    final aviso = constelacao.id == escolhida?.id ? dica : null;
    return ItemDaBarra(
      rotulo: [
        constelacao.nome,
        _contagem(constelacao),
        if (aviso != null) aviso.toLowerCase(),
      ].join(', '),
      selecionado: constelacao.id == escolhida?.id,
      aoToque: () => aoEscolher(constelacao.id),
      balao: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(constelacao.nome, style: Tipos.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(_contagem(constelacao), style: Tipos.apoio),
          if (aviso != null) Text(aviso, style: Tipos.apoio),
        ],
      ),
      child: Text(inicialDoNome(constelacao.nome), style: Tipos.corpo),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: Align(
          alignment: Alignment.topCenter,
          child: lista.isEmpty
              ? null
              : BarraLateral(
                  selecionado: lista.indexWhere((item) => item.id == escolhida?.id),
                  filhos: [for (final constelacao in lista) _item(constelacao)],
                ),
        ),
      ),
      const SizedBox(height: Espacos.rodapeDoDialogo),
      BarraLateral(
        filhos: [
          ItemDaBarra(
            rotulo: 'Conectado como ${usuario.nomeDeExibicao}',
            balao: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(usuario.nomeDeExibicao, style: Tipos.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
                const Text('Conectado', style: Tipos.apoio),
              ],
            ),
            child: Text(inicialDoNome(usuario.nomeDeExibicao), style: Tipos.corpo),
          ),
          ItemDaBarra(
            rotulo: 'Sair',
            aoToque: sair,
            child: Text('Sair', style: Tipos.apoio.copyWith(color: Cores.danger)),
          ),
        ],
      ),
    ],
  );
}
