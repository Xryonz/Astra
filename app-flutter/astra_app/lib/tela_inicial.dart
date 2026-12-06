import 'package:astra_app/src/rust/api/sessao.dart' show Constelacao, ErroDeAcesso, Usuario;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _larguraDaColuna = 320.0;

String _inicial(String nome) => nome.trim().characters.firstOrNull?.toUpperCase() ?? '';

String _contagem(Constelacao constelacao) {
  final membros = constelacao.membros;
  return '$membros ${membros == 1 ? 'membro' : 'membros'} · ${constelacao.online} online';
}

class TelaInicial extends StatefulWidget {
  const TelaInicial({super.key, required this.usuario, required this.sair, required this.listarConstelacoes});

  final Usuario usuario;
  final VoidCallback sair;
  final Future<List<Constelacao>> Function() listarConstelacoes;

  @override
  State<TelaInicial> createState() => _TelaInicialState();
}

class _TelaInicialState extends State<TelaInicial> {
  late Future<List<Constelacao>> _constelacoes = widget.listarConstelacoes();

  void _recarregar() {
    setState(() {
      _constelacoes = widget.listarConstelacoes();
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Espacos.margemDaJanela),
    child: Center(
      child: SizedBox(
        width: _larguraDaColuna,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Conectado como ${widget.usuario.nomeDeExibicao}', style: Tipos.corpo),
            const SizedBox(height: Espacos.respiroDoDialogo),
            const Text('Constelações', style: Tipos.rotulo),
            const SizedBox(height: Espacos.rodapeDoDialogo),
            Flexible(
              child: FutureBuilder<List<Constelacao>>(
                future: _constelacoes,
                builder: (context, resultado) {
                  if (resultado.connectionState != ConnectionState.done) {
                    return const Text('Carregando constelações…', style: Tipos.apoio);
                  }
                  if (resultado.error case final erro?) {
                    return _Falha(erro: erro, tentarDeNovo: _recarregar);
                  }
                  final lista = resultado.requireData;
                  if (lista.isEmpty) {
                    return const Text('Você ainda não participa de nenhuma constelação.', style: Tipos.apoio);
                  }
                  return _ListaDeConstelacoes(lista);
                },
              ),
            ),
            const SizedBox(height: Espacos.respiroDoDialogo),
            Botao(texto: 'Sair', aoToque: widget.sair, variante: VarianteDeBotao.secundario),
          ],
        ),
      ),
    ),
  );
}

class _Falha extends StatelessWidget {
  const _Falha({required this.erro, required this.tentarDeNovo});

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

class _ListaDeConstelacoes extends StatelessWidget {
  const _ListaDeConstelacoes(this.constelacoes);

  final List<Constelacao> constelacoes;

  @override
  Widget build(BuildContext context) => Cartao(
    child: ListView.separated(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      itemCount: constelacoes.length,
      separatorBuilder: (context, _) => const SizedBox(height: Espacos.rodapeDoDialogo),
      itemBuilder: (context, posicao) => _ItemDeConstelacao(constelacoes[posicao]),
    ),
  );
}

class _ItemDeConstelacao extends StatelessWidget {
  const _ItemDeConstelacao(this.constelacao);

  final Constelacao constelacao;

  @override
  Widget build(BuildContext context) => ItemDeLista(
    child: Cartao(
      child: Row(
        children: [
          ExcludeSemantics(child: _Inicial(constelacao.nome)),
          const SizedBox(width: Espacos.cartaoX),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(constelacao.nome, style: Tipos.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(_contagem(constelacao), style: Tipos.apoio),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Inicial extends StatelessWidget {
  const _Inicial(this.nome);

  final String nome;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: Medidas.alvoDoIcone,
    child: DecoratedBox(
      decoration: const BoxDecoration(color: Cores.overlay, borderRadius: Raios.pilula),
      child: Center(child: Text(_inicial(nome), style: Tipos.corpo)),
    ),
  );
}
