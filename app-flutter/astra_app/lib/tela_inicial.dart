import 'dart:async';
import 'dart:math';

import 'package:astra_app/ao_vivo.dart';
import 'package:astra_app/conversa.dart';
import 'package:astra_app/falha.dart';
import 'package:astra_app/perfil.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, PresencaAoVivo, TipoDePresenca;
import 'package:astra_app/src/rust/api/constelacoes.dart' show Canal, Constelacao, GrupoDeCanais;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros, Membro;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/perfil.dart' show PerfilDaPessoa;
import 'package:astra_app/src/rust/api/sessao.dart' show Usuario;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

const _larguraDaColuna = 320.0;
const _larguraDaColunaDeMembros = 280.0;
const _larguraDaJanelaComMembros = 1280.0;
const _dicaParaVerMembros = 'Toque de novo para ver os membros';
const _dicaParaVerCanais = 'Toque de novo para ver os canais';

typedef AplicarPresenca = List<GrupoDeMembros> Function({
  required List<GrupoDeMembros> grupos,
  required String pessoa,
  required bool online,
});

String _contagem(Constelacao constelacao) {
  final membros = constelacao.membros;
  return '$membros ${membros == 1 ? 'membro' : 'membros'} · ${constelacao.online} online';
}

class TelaInicial extends StatefulWidget {
  const TelaInicial({
    super.key,
    required this.usuario,
    required this.sair,
    required this.listarConstelacoes,
    required this.listarMembros,
    required this.obterPerfil,
    required this.aplicarPresenca,
    required this.listarMensagens,
    required this.enviarMensagem,
    required this.editarMensagem,
    required this.apagarMensagem,
    required this.aoVivo,
  });

  final Usuario usuario;
  final VoidCallback sair;
  final Future<List<Constelacao>> Function() listarConstelacoes;
  final Future<List<GrupoDeMembros>> Function({required String constelacao}) listarMembros;
  final Future<PerfilDaPessoa> Function({required String pessoa}) obterPerfil;
  final AplicarPresenca aplicarPresenca;
  final Future<PaginaDeMensagens> Function({required String canal, String? antes}) listarMensagens;
  final Future<Mensagem> Function({required String canal, required String conteudo}) enviarMensagem;
  final Future<String> Function({required String canal, required String mensagem, required String conteudo})
  editarMensagem;
  final Future<void> Function({required String canal, required String mensagem}) apagarMensagem;
  final AoVivo aoVivo;

  @override
  State<TelaInicial> createState() => _TelaInicialState();
}

class _TelaInicialState extends State<TelaInicial> {
  late Future<List<Constelacao>> _constelacoes = widget.listarConstelacoes();
  String? _escolhida;
  bool _membrosNoLugarDosCanais = false;
  Canal? _canal;
  Future<PaginaDeMensagens>? _mensagens;
  final _novas = StreamController<MensagemAoVivo>.broadcast();
  final _presencas = StreamController<PresencaAoVivo>.broadcast();
  final _rascunhos = <String, String>{};
  late final StreamSubscription<MensagemAoVivo> _assinatura;
  late final StreamSubscription<PresencaAoVivo> _assinaturaDaPresenca;

  @override
  void initState() {
    super.initState();
    _assinatura = widget.aoVivo.iniciar().listen(_novas.add);
    _assinaturaDaPresenca = widget.aoVivo.iniciarPresenca().listen(_presencas.add);
  }

  @override
  void dispose() {
    unawaited(_assinatura.cancel());
    unawaited(_assinaturaDaPresenca.cancel());
    unawaited(_presencas.close());
    widget.aoVivo.parar();
    super.dispose();
  }

  void _recarregar() {
    setState(() {
      _constelacoes = widget.listarConstelacoes()..ignore();
    });
  }

  void _escolher(String id) {
    widget.aoVivo.acompanhar();
    setState(() {
      _escolhida = id;
      _membrosNoLugarDosCanais = false;
      _canal = null;
      _mensagens = null;
    });
  }

  void _abrir(Canal canal) {
    if (canal.id == _canal?.id) return;
    widget.aoVivo.acompanhar(canal: canal.id);
    setState(() {
      _canal = canal;
      _mensagens = widget.listarMensagens(canal: canal.id)..ignore();
    });
  }

  void _recarregarMensagens(Canal canal) {
    setState(() {
      _mensagens = widget.listarMensagens(canal: canal.id)..ignore();
    });
  }

  Widget _corpo(AsyncSnapshot<List<Constelacao>> resultado, Constelacao? escolhida) {
    if (resultado.connectionState != ConnectionState.done) {
      return const Text('Carregando constelações…', style: Tipos.apoio);
    }
    if (resultado.error case final erro?) {
      return Falha(erro: erro, tentarDeNovo: _recarregar);
    }
    if (escolhida == null) {
      return const Text('Você ainda não participa de nenhuma constelação.', style: Tipos.apoio);
    }
    return _ColunaDeCanais(grupos: escolhida.grupos, aberto: _canal?.id, aoAbrir: _abrir);
  }

  Widget _membros(Constelacao constelacao) => _ColunaDeMembros(
    key: ValueKey(constelacao.id),
    carregar: () => widget.listarMembros(constelacao: constelacao.id),
    carregarPerfil: (pessoa) => widget.obterPerfil(pessoa: pessoa),
    presencas: _presencas.stream,
    aplicarPresenca: widget.aplicarPresenca,
  );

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
          final canal = _canal;
          final mensagens = _mensagens;
          final larga = MediaQuery.sizeOf(context).width >= _larguraDaJanelaComMembros;
          final membrosAbertos = escolhida != null && !larga && _membrosNoLugarDosCanais;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Barra(
                usuario: widget.usuario,
                sair: widget.sair,
                lista: lista,
                escolhida: escolhida,
                dica: escolhida == null || larga
                    ? null
                    : membrosAbertos
                    ? _dicaParaVerCanais
                    : _dicaParaVerMembros,
                aoEscolher: (id) {
                  if (id != escolhida?.id) {
                    _escolher(id);
                  } else if (!larga) {
                    setState(() => _membrosNoLugarDosCanais = !_membrosNoLugarDosCanais);
                  }
                },
              ),
              const SizedBox(width: Espacos.respiroDoDialogo),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, area) {
                    final conversa = canal == null || mensagens == null
                        ? null
                        : ColunaDaConversa(
                            key: ValueKey(canal.id),
                            canal: canal.id,
                            nome: canal.nome,
                            mensagens: mensagens,
                            anteriores: (cursor) => widget.listarMensagens(canal: canal.id, antes: cursor),
                            aoVivo: _novas.stream,
                            tentarDeNovo: () => _recarregarMensagens(canal),
                            enviar: (texto) => widget.enviarMensagem(canal: canal.id, conteudo: texto),
                            meuId: widget.usuario.id,
                            editar: (mensagem, texto) =>
                                widget.editarMensagem(canal: canal.id, mensagem: mensagem, conteudo: texto),
                            apagar: (mensagem) => widget.apagarMensagem(canal: canal.id, mensagem: mensagem),
                            rascunho: _rascunhos[canal.id] ?? '',
                            guardarRascunho: (texto) => _rascunhos[canal.id] = texto,
                          );
                    final espaco = conversa == null ? area.maxWidth : (area.maxWidth - Espacos.respiroDoDialogo) / 2;
                    final comMembros = escolhida != null && larga;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: min(_larguraDaColuna, espaco),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: membrosAbertos ? _membros(escolhida) : _corpo(resultado, escolhida),
                          ),
                        ),
                        if (conversa != null) ...[
                          const SizedBox(width: Espacos.respiroDoDialogo),
                          Expanded(child: conversa),
                        ] else if (comMembros)
                          const Spacer(),
                        if (comMembros) ...[
                          const SizedBox(width: Espacos.respiroDoDialogo),
                          SizedBox(
                            width: _larguraDaColunaDeMembros,
                            child: Align(alignment: Alignment.topLeft, child: _membros(escolhida)),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _Coluna extends StatelessWidget {
  const _Coluna({required this.titulo, required this.filhos, this.aoVoltar});

  final String titulo;
  final List<Widget> filhos;
  final VoidCallback? aoVoltar;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (aoVoltar case final voltar?)
        Align(
          alignment: Alignment.centerLeft,
          child: BotaoDeVoltar(destino: titulo, aoToque: voltar, autofoco: true),
        )
      else
        Text(titulo, style: Tipos.rotulo),
      const SizedBox(height: Espacos.rodapeDoDialogo),
      Flexible(
        child: Cartao(
          raio: Raios.colunaDeCanais,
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

class _ColunaDeCanais extends StatelessWidget {
  const _ColunaDeCanais({required this.grupos, required this.aberto, required this.aoAbrir});

  final List<GrupoDeCanais> grupos;
  final String? aberto;
  final ValueChanged<Canal> aoAbrir;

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
          _ItemDeCanal(canal, selecionado: canal.id == aberto, aoAbrir: () => aoAbrir(canal)),
        ],
      ],
    ],
  );
}

class _ItemDeCanal extends StatelessWidget {
  const _ItemDeCanal(this.canal, {required this.selecionado, required this.aoAbrir});

  final Canal canal;
  final bool selecionado;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) => ItemDeLista(
    aoToque: canal.voz ? null : aoAbrir,
    selecionado: selecionado,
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

class _ColunaDeMembros extends StatefulWidget {
  const _ColunaDeMembros({
    super.key,
    required this.carregar,
    required this.carregarPerfil,
    required this.presencas,
    required this.aplicarPresenca,
  });

  final Future<List<GrupoDeMembros>> Function() carregar;
  final Future<PerfilDaPessoa> Function(String pessoa) carregarPerfil;
  final Stream<PresencaAoVivo> presencas;
  final AplicarPresenca aplicarPresenca;

  @override
  State<_ColunaDeMembros> createState() => _ColunaDeMembrosState();
}

class _ColunaDeMembrosState extends State<_ColunaDeMembros> {
  List<GrupoDeMembros>? _grupos;
  Object? _erro;
  var _leitura = 0;
  var _lendo = false;
  final _chegadas = <PresencaAoVivo>[];
  late final StreamSubscription<PresencaAoVivo> _assinatura;
  Membro? _aberto;
  String? _voltouDe;

  @override
  void initState() {
    super.initState();
    _assinatura = widget.presencas.listen(_aoAviso);
    _ler();
  }

  @override
  void dispose() {
    unawaited(_assinatura.cancel());
    super.dispose();
  }

  void _abrir(Membro membro) {
    setState(() => _aberto = membro);
  }

  void _fechar() {
    setState(() {
      _voltouDe = _aberto?.id;
      _aberto = null;
    });
  }

  KeyEventResult _aoTeclar(FocusNode no, KeyEvent evento) {
    if (evento is! KeyDownEvent || evento.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    _fechar();
    return KeyEventResult.handled;
  }

  List<GrupoDeMembros> _aplicar(List<GrupoDeMembros> grupos, PresencaAoVivo aviso) =>
      widget.aplicarPresenca(grupos: grupos, pessoa: aviso.pessoa, online: aviso.online);

  void _ler() {
    final leitura = ++_leitura;
    _lendo = true;
    _erro = null;
    _chegadas.clear();
    unawaited(
      widget.carregar().then(
        (grupos) {
          if (!mounted || leitura != _leitura) return;
          setState(() {
            _grupos = _chegadas.fold<List<GrupoDeMembros>>(grupos, _aplicar);
            _lendo = false;
          });
        },
        onError: (Object erro) {
          if (!mounted || leitura != _leitura) return;
          setState(() {
            _erro = _grupos == null ? erro : null;
            _lendo = false;
          });
        },
      ),
    );
  }

  void _aoAviso(PresencaAoVivo aviso) {
    switch (aviso.tipo) {
      case TipoDePresenca.reconectou:
        setState(_ler);
      case TipoDePresenca.mudou:
        if (_lendo) _chegadas.add(aviso);
        final grupos = _grupos;
        if (grupos != null) setState(() => _grupos = _aplicar(grupos, aviso));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_erro case final erro?) {
      return Falha(erro: erro, tentarDeNovo: () => setState(_ler));
    }
    final grupos = _grupos;
    if (grupos == null) return const Text('Carregando membros…', style: Tipos.apoio);
    if (_aberto case final aberto?) {
      return Focus(
        canRequestFocus: false,
        onKeyEvent: _aoTeclar,
        child: _Coluna(
          titulo: 'Membros',
          aoVoltar: _fechar,
          filhos: [
            PerfilDoMembro(membro: aberto, carregar: () => widget.carregarPerfil(aberto.id)),
          ],
        ),
      );
    }
    return _Coluna(
      titulo: 'Membros',
      filhos: [
        for (final (posicao, grupo) in grupos.indexed) ...[
          if (posicao > 0) const SizedBox(height: Espacos.respiroDoDialogo),
          if (grupos.length > 1) ...[
            Text('${grupo.titulo} · ${grupo.membros.length}', style: Tipos.apoio),
            const SizedBox(height: Espacos.respiroDoMenu),
          ],
          for (final (indice, membro) in grupo.membros.indexed) ...[
            if (indice > 0) const SizedBox(height: Espacos.rodapeDoDialogo),
            _LinhaDeMembro(membro, aoAbrir: () => _abrir(membro), autofoco: membro.id == _voltouDe),
          ],
        ],
      ],
    );
  }
}

class _LinhaDeMembro extends StatelessWidget {
  const _LinhaDeMembro(this.membro, {required this.aoAbrir, required this.autofoco});

  final Membro membro;
  final VoidCallback aoAbrir;
  final bool autofoco;

  @override
  Widget build(BuildContext context) => ItemDeLista(
    compacto: true,
    autofoco: autofoco,
    aoToque: aoAbrir,
    child: Semantics(
      label: '${membro.nome}, ${membro.online ? 'online' : 'offline'}',
      excludeSemantics: true,
      child: Row(
        children: [
          Opacity(
            opacity: membro.online ? 1 : Medidas.opacidadeDoOffline,
            child: AvatarDeInicial(nome: membro.nome),
          ),
          const SizedBox(width: Espacos.rodapeDoDialogo),
          Expanded(
            child: Text(
              membro.nome,
              style: membro.online ? Tipos.corpo : Tipos.corpo.copyWith(color: Cores.text3),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ),
  );
}
