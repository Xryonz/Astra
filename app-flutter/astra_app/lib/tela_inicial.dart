import 'package:astra_app/src/rust/api/sessao.dart' show Canal, Constelacao, ErroDeAcesso, GrupoDeCanais, Usuario;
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
  String? _escolhida;

  void _recarregar() {
    setState(() {
      _constelacoes = widget.listarConstelacoes();
    });
  }

  void _escolher(String id) {
    setState(() {
      _escolhida = id;
    });
  }

  Widget _corpo(AsyncSnapshot<List<Constelacao>> resultado, Constelacao? escolhida) {
    if (resultado.connectionState != ConnectionState.done) {
      return const Text('Carregando constelações…', style: Tipos.apoio);
    }
    if (resultado.error case final erro?) {
      return _Falha(erro: erro, tentarDeNovo: _recarregar);
    }
    if (escolhida == null) {
      return const Text('Você ainda não participa de nenhuma constelação.', style: Tipos.apoio);
    }
    return _ColunaDeCanais(grupos: escolhida.grupos);
  }

  @override
  Widget build(BuildContext context) => Overlay.wrap(
    child: Padding(
      padding: const EdgeInsets.all(Espacos.margemDaJanela),
      child: FutureBuilder<List<Constelacao>>(
        future: _constelacoes,
        builder: (context, resultado) {
          final pronta = resultado.connectionState == ConnectionState.done && resultado.error == null;
          final lista = pronta ? resultado.requireData : const <Constelacao>[];
          final escolhida = lista.where((item) => item.id == _escolhida).firstOrNull ?? lista.firstOrNull;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Barra(
                usuario: widget.usuario,
                sair: widget.sair,
                lista: lista,
                escolhida: escolhida,
                aoEscolher: _escolher,
              ),
              const SizedBox(width: Espacos.respiroDoDialogo),
              Expanded(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _larguraDaColuna),
                    child: _corpo(resultado, escolhida),
                  ),
                ),
              ),
            ],
          );
        },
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

class _Coluna extends StatelessWidget {
  const _Coluna({required this.titulo, required this.filhos});

  final String titulo;
  final List<Widget> filhos;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(titulo, style: Tipos.rotulo),
      const SizedBox(height: Espacos.rodapeDoDialogo),
      Flexible(
        child: Cartao(
          child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: filhos),
        ),
      ),
    ],
  );
}

class _Barra extends StatelessWidget {
  const _Barra({
    required this.usuario,
    required this.sair,
    required this.lista,
    required this.escolhida,
    required this.aoEscolher,
  });

  final Usuario usuario;
  final VoidCallback sair;
  final List<Constelacao> lista;
  final Constelacao? escolhida;
  final ValueChanged<String> aoEscolher;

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
                  filhos: [
                    for (final constelacao in lista)
                      ItemDaBarra(
                        rotulo: '${constelacao.nome}, ${_contagem(constelacao)}',
                        selecionado: constelacao.id == escolhida?.id,
                        aoToque: () => aoEscolher(constelacao.id),
                        balao: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(constelacao.nome, style: Tipos.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(_contagem(constelacao), style: Tipos.apoio),
                          ],
                        ),
                        child: Text(_inicial(constelacao.nome), style: Tipos.corpo),
                      ),
                  ],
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
            child: Text(_inicial(usuario.nomeDeExibicao), style: Tipos.corpo),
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

class _ColunaDeCanais extends StatelessWidget {
  const _ColunaDeCanais({required this.grupos});

  final List<GrupoDeCanais> grupos;

  @override
  Widget build(BuildContext context) => _Coluna(
    titulo: 'Canais',
    filhos: [
      if (grupos.isEmpty) const Text('Esta constelação ainda não tem canais.', style: Tipos.apoio),
      for (final (posicao, grupo) in grupos.indexed) ...[
        if (posicao > 0) const SizedBox(height: Espacos.respiroDoDialogo),
        if (grupo.categoria case final categoria?) ...[
          Text(categoria, style: Tipos.apoio),
          const SizedBox(height: Espacos.respiroDoMenu),
        ],
        for (final (indice, canal) in grupo.canais.indexed) ...[
          if (indice > 0) const SizedBox(height: Espacos.rodapeDoDialogo),
          _ItemDeCanal(canal),
        ],
      ],
    ],
  );
}

class _ItemDeCanal extends StatelessWidget {
  const _ItemDeCanal(this.canal);

  final Canal canal;

  @override
  Widget build(BuildContext context) => ItemDeLista(
    child: Semantics(
      label: '${canal.voz ? 'Canal de voz' : 'Canal de texto'} ${canal.nome}',
      excludeSemantics: true,
      child: Text(
        canal.voz ? 'voz · ${canal.nome}' : '# ${canal.nome}',
        style: Tipos.corpo,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}
