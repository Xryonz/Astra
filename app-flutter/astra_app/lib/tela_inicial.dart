import 'package:astra_app/src/rust/api/sessao.dart' show Canal, Constelacao, ErroDeAcesso, GrupoDeCanais, Usuario;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _larguraDaColuna = 320.0;
const _larguraDasColunas = _larguraDaColuna * 2 + Espacos.respiroDoDialogo;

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

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Espacos.margemDaJanela),
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _larguraDasColunas),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Conectado como ${widget.usuario.nomeDeExibicao}', style: Tipos.corpo)),
                Botao(texto: 'Sair', aoToque: widget.sair, variante: VarianteDeBotao.secundario),
              ],
            ),
            const SizedBox(height: Espacos.respiroDoDialogo),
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
                  final escolhida = lista.where((item) => item.id == _escolhida).firstOrNull ?? lista.first;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: _larguraDaColuna),
                          child: _ColunaDeConstelacoes(lista: lista, escolhida: escolhida.id, aoEscolher: _escolher),
                        ),
                      ),
                      const SizedBox(width: Espacos.respiroDoDialogo),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: _larguraDaColuna),
                          child: _ColunaDeCanais(grupos: escolhida.grupos),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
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

class _ColunaDeConstelacoes extends StatelessWidget {
  const _ColunaDeConstelacoes({required this.lista, required this.escolhida, required this.aoEscolher});

  final List<Constelacao> lista;
  final String escolhida;
  final ValueChanged<String> aoEscolher;

  @override
  Widget build(BuildContext context) => _Coluna(
    titulo: 'Constelações',
    filhos: [
      for (final (posicao, constelacao) in lista.indexed) ...[
        if (posicao > 0) const SizedBox(height: Espacos.rodapeDoDialogo),
        _ItemDeConstelacao(
          constelacao,
          selecionada: constelacao.id == escolhida,
          aoEscolher: () => aoEscolher(constelacao.id),
        ),
      ],
    ],
  );
}

class _ItemDeConstelacao extends StatelessWidget {
  const _ItemDeConstelacao(this.constelacao, {required this.selecionada, required this.aoEscolher});

  final Constelacao constelacao;
  final bool selecionada;
  final VoidCallback aoEscolher;

  @override
  Widget build(BuildContext context) => ItemDeLista(
    selecionado: selecionada,
    aoToque: aoEscolher,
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
