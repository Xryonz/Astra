import 'dart:async';

import 'package:astra_app/falha.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, TipoDeAviso;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _larguraDaFalha = 320.0;
const _distanciaParaCarregar = 400.0;
const _folgaDoFim = 8.0;

const _meses = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

String _dois(int valor) => valor.toString().padLeft(2, '0');

bool _mesmoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String horaCurta(DateTime instante) => '${_dois(instante.hour)}:${_dois(instante.minute)}';

String rotuloDoDia(DateTime dia, DateTime hoje) {
  if (_mesmoDia(dia, hoje)) return 'hoje';
  if (_mesmoDia(dia, DateTime(hoje.year, hoje.month, hoje.day - 1))) return 'ontem';
  final dataSemAno = '${dia.day} de ${_meses[dia.month - 1]}';
  return dia.year == hoje.year ? dataSemAno : '$dataSemAno de ${dia.year}';
}

String mensagemDoErroDeEnvio(ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.dadosInvalidos => 'A mensagem está vazia ou passa de 4000 caracteres. Ajuste o texto e tente de novo.',
  ErroDeAcesso.credenciais => 'A sessão terminou. Entre de novo para enviar mensagens.',
  ErroDeAcesso.muitasTentativas => 'Muitas mensagens seguidas. Aguarde alguns segundos e tente de novo.',
  ErroDeAcesso.semConexao || ErroDeAcesso.servidor => mensagemDoErro(erro),
};

String mensagemDoErroDeExclusao(ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.credenciais => 'A sessão terminou. Entre de novo para apagar mensagens.',
  ErroDeAcesso.muitasTentativas => 'Muitas ações seguidas. Aguarde alguns segundos e tente de novo.',
  ErroDeAcesso.semConexao => mensagemDoErro(erro),
  ErroDeAcesso.dadosInvalidos || ErroDeAcesso.servidor => mensagemDoErro(ErroDeAcesso.servidor),
};

List<Mensagem> _porHora(List<Mensagem> mensagens) =>
    mensagens.toList()..sort((a, b) => a.criadaEm.compareTo(b.criadaEm));

({List<Widget> linhas, DateTime? dia}) _linhas(
  List<Mensagem> mensagens,
  DateTime hoje,
  Widget Function(Mensagem mensagem, String hora) cartao, [
  DateTime? diaInicial,
]) {
  final linhas = <Widget>[];
  DateTime? diaAnterior = diaInicial;
  for (final mensagem in mensagens) {
    final instante = DateTime.tryParse(mensagem.criadaEm)?.toLocal();
    if (instante != null && (diaAnterior == null || !_mesmoDia(instante, diaAnterior))) {
      linhas.add(Center(child: Text(rotuloDoDia(instante, hoje), style: Tipos.apoio)));
      diaAnterior = instante;
    }
    linhas.add(cartao(mensagem, instante == null ? '' : horaCurta(instante)));
  }
  return (linhas: linhas, dia: diaAnterior);
}

class ColunaDaConversa extends StatefulWidget {
  const ColunaDaConversa({
    super.key,
    required this.canal,
    required this.nome,
    required this.mensagens,
    required this.anteriores,
    required this.aoVivo,
    required this.tentarDeNovo,
    required this.enviar,
    required this.meuId,
    required this.editar,
    required this.apagar,
    required this.rascunho,
    required this.guardarRascunho,
  });

  final String canal;
  final String nome;
  final Future<PaginaDeMensagens> mensagens;
  final Future<PaginaDeMensagens> Function(String cursor) anteriores;
  final Stream<MensagemAoVivo> aoVivo;
  final VoidCallback tentarDeNovo;
  final Future<Mensagem> Function(String texto) enviar;
  final String meuId;
  final Future<String> Function(String mensagem, String texto) editar;
  final Future<void> Function(String mensagem) apagar;
  final String rascunho;
  final ValueChanged<String> guardarRascunho;

  @override
  State<ColunaDaConversa> createState() => _ColunaDaConversaState();
}

class _ColunaDaConversaState extends State<ColunaDaConversa> {
  late final _texto = TextEditingController();
  final _rolagem = ScrollController();
  final _centro = UniqueKey();
  late final StreamSubscription<MensagemAoVivo> _assinatura;
  var _antigas = <Mensagem>[];
  PaginaDeMensagens? _ultimaAntiga;
  var _carregandoAntes = false;
  Object? _erroAntes;
  var _novas = <Mensagem>[];
  var _pendentes = <Mensagem>[];
  final _entrando = <String>{};
  final _editadas = <String, String>{};
  final _apagadas = <String>{};
  Mensagem? _editando;
  var _rascunhoSalvo = '';
  var _enviando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _escrever(widget.rascunho);
    _assinatura = widget.aoVivo.where((aviso) => aviso.canal == widget.canal).listen(_aoAviso);
  }

  @override
  void dispose() {
    unawaited(_assinatura.cancel());
    widget.guardarRascunho(_editando == null ? _texto.text : _rascunhoSalvo);
    _texto.dispose();
    _rolagem.dispose();
    super.dispose();
  }

  void _escrever(String texto) => _texto.value = TextEditingValue(
    text: texto,
    selection: TextSelection.collapsed(offset: texto.length),
  );

  void _aoAviso(MensagemAoVivo aviso) {
    final mensagem = aviso.mensagem;
    switch (aviso.tipo) {
      case TipoDeAviso.nova:
        _receber(mensagem);
      case TipoDeAviso.editada:
        setState(() => _editadas[mensagem.id] = mensagem.conteudo);
      case TipoDeAviso.apagada:
        _apagou(mensagem.id);
    }
  }

  void _apagou(String id) {
    final editandoEssa = _editando?.id == id;
    setState(() {
      _apagadas.add(id);
      if (editandoEssa) _editando = null;
    });
    if (editandoEssa) _escrever(_rascunhoSalvo);
  }

  void _receber(Mensagem mensagem, {bool propria = false}) {
    if ([..._novas, ..._pendentes].any((existente) => existente.id == mensagem.id)) return;
    final posicao = _rolagem.hasClients ? _rolagem.position : null;
    final noFim = posicao == null || posicao.pixels - posicao.minScrollExtent < _folgaDoFim;
    final aoPe = noFim && _pendentes.isEmpty;
    setState(() {
      if (aoPe) {
        _novas = [..._novas, mensagem];
      } else {
        _pendentes = [..._pendentes, mensagem];
      }
      if (noFim || propria) _entrando.add(mensagem.id);
    });
    if (noFim && !aoPe) _irParaOFim();
  }

  void _irParaOFim() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _rolagem.hasClients) _rolagem.jumpTo(_rolagem.position.minScrollExtent);
  });

  Future<void> _carregarAnteriores(PaginaDeMensagens inicial) async {
    final cursor = (_ultimaAntiga ?? inicial).proxima;
    if (cursor == null || _carregandoAntes || _erroAntes != null) return;
    setState(() => _carregandoAntes = true);
    final PaginaDeMensagens pagina;
    try {
      pagina = await widget.anteriores(cursor);
    } catch (erro) {
      if (mounted) {
        setState(() {
          _erroAntes = erro;
          _carregandoAntes = false;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _antigas = [...pagina.mensagens, ..._antigas];
      _ultimaAntiga = pagina;
      _carregandoAntes = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _verificarTopo(inicial);
    });
  }

  void _verificarTopo(PaginaDeMensagens inicial) {
    if (_rolagem.hasClients && _rolagem.position.extentAfter < _distanciaParaCarregar) {
      unawaited(_carregarAnteriores(inicial));
    }
  }

  void _abrirMenu(Mensagem mensagem, Offset posicao) => abrirMenuDeContexto(
    context,
    posicao: posicao,
    itens: [
      ItemDeMenu(rotulo: 'Editar', aoEscolher: () => _comecarEdicao(mensagem)),
      ItemDeMenu(rotulo: 'Apagar', perigo: true, aoEscolher: () => unawaited(_confirmarExclusao(mensagem))),
    ],
  );

  void _comecarEdicao(Mensagem mensagem) {
    if (!mounted) return;
    if (_editando == null) _rascunhoSalvo = _texto.text;
    setState(() {
      _editando = mensagem;
      _erro = null;
    });
    _escrever(_editadas[mensagem.id] ?? mensagem.conteudo);
  }

  void _cancelarEdicao() {
    setState(() {
      _editando = null;
      _erro = null;
    });
    _escrever(_rascunhoSalvo);
  }

  Future<void> _confirmarExclusao(Mensagem mensagem) async {
    if (!mounted) return;
    final confirmou = await pedirConfirmacao(
      context,
      titulo: 'Apagar mensagem',
      texto: 'Ela some para todos e não pode ser desfeita.',
      rotuloDeConfirmar: 'Apagar',
    );
    if (!confirmou || !mounted) return;
    setState(() => _erro = null);
    try {
      await widget.apagar(mensagem.id);
      if (mounted) _apagou(mensagem.id);
    } catch (erro) {
      if (mounted) {
        setState(() => _erro = mensagemDoErroDeExclusao(erro is ErroDeAcesso ? erro : ErroDeAcesso.servidor));
      }
    }
  }

  Future<void> _enviar() async {
    final editando = _editando;
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      if (editando == null) {
        final enviada = await widget.enviar(_texto.text);
        if (!mounted) return;
        _texto.clear();
        _receber(enviada, propria: true);
        _irParaOFim();
      } else {
        final conteudo = await widget.editar(editando.id, _texto.text);
        if (!mounted) return;
        final continua = _editando?.id == editando.id;
        setState(() {
          _editadas[editando.id] = conteudo;
          if (continua) _editando = null;
        });
        if (continua) _escrever(_rascunhoSalvo);
      }
    } catch (erro) {
      if (mounted) setState(() => _erro = mensagemDoErroDeEnvio(erro is ErroDeAcesso ? erro : ErroDeAcesso.servidor));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Widget _conteudo(AsyncSnapshot<PaginaDeMensagens> resultado) {
    if (resultado.connectionState != ConnectionState.done) {
      return const Text('Carregando mensagens…', style: Tipos.apoio);
    }
    if (resultado.error case final erro?) {
      return Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _larguraDaFalha),
          child: Falha(erro: erro, tentarDeNovo: widget.tentarDeNovo),
        ),
      );
    }
    final pagina = resultado.requireData;
    final vistas = <String>{};
    bool visivel(Mensagem m) => !_apagadas.contains(m.id) && vistas.add(m.id);
    Mensagem ajustada(Mensagem m) => switch (_editadas[m.id]) {
      final texto? => Mensagem(
        id: m.id,
        autor: m.autor,
        autorId: m.autorId,
        conteudo: texto,
        criadaEm: m.criadaEm,
        editada: true,
      ),
      null => m,
    };
    Widget cartao(Mensagem m, String hora) => EntradaDaMensagem(
      key: ValueKey(m.id),
      consumirEntrada: () => _entrando.remove(m.id),
      child: CartaoDeMensagem(
        autor: m.autor,
        hora: hora,
        texto: m.conteudo,
        editada: m.editada,
        aoAbrirMenu: m.autorId == widget.meuId ? (posicao) => _abrirMenu(m, posicao) : null,
      ),
    );
    final principal = [
      ..._antigas,
      ...pagina.mensagens,
      ..._porHora(_novas),
    ].where(visivel).map(ajustada).toList();
    final aoFim = _porHora(_pendentes).where(visivel).map(ajustada).toList();
    final hoje = DateTime.now();
    final base = _linhas(principal, hoje, cartao);
    final fim = _linhas(aoFim, hoje, cartao, base.dia);
    if (base.linhas.isEmpty && fim.linhas.isEmpty) {
      return const Text('Esta conversa ainda não tem mensagens.', style: Tipos.apoio);
    }
    final Widget? topo = switch (_erroAntes) {
      final erro? => Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _larguraDaFalha),
          child: Falha(
            erro: erro,
            tentarDeNovo: () {
              setState(() => _erroAntes = null);
              unawaited(_carregarAnteriores(pagina));
            },
          ),
        ),
      ),
      _ when _carregandoAntes => const Text('Carregando mensagens anteriores…', style: Tipos.apoio),
      _ => null,
    };
    final historia = [...base.linhas.reversed, ?topo];
    final indicePorChave = {for (final (indice, linha) in historia.indexed) ?linha.key: indice};
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _verificarTopo(pagina);
        return false;
      },
      child: CustomScrollView(
        controller: _rolagem,
        reverse: true,
        center: _centro,
        slivers: [
          SliverList.builder(
            itemCount: fim.linhas.length,
            itemBuilder: (context, indice) => Padding(
              padding: const EdgeInsets.only(top: Espacos.rodapeDoDialogo),
              child: fim.linhas[indice],
            ),
          ),
          SliverList.separated(
            key: _centro,
            itemCount: historia.length,
            itemBuilder: (context, indice) => historia[indice],
            findItemIndexCallback: (chave) => indicePorChave[chave],
            separatorBuilder: (context, indice) => const SizedBox(height: Espacos.rodapeDoDialogo),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('# ${widget.nome}', style: Tipos.rotulo, maxLines: 1, overflow: TextOverflow.ellipsis),
      const SizedBox(height: Espacos.rodapeDoDialogo),
      Expanded(
        child: Cartao(
          raio: Raios.listaDeMensagens,
          child: FutureBuilder<PaginaDeMensagens>(
            future: widget.mensagens,
            builder: (context, resultado) => _conteudo(resultado),
          ),
        ),
      ),
      const SizedBox(height: Espacos.rodapeDoDialogo),
      if (_erro case final erro?) ...[
        Semantics(
          liveRegion: true,
          child: Text(erro, style: Tipos.rotulo.copyWith(color: Cores.danger)),
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
      ],
      CaixaDeMensagem(
        dica: 'Escreva em #${widget.nome}…',
        controle: _texto,
        aoEnviar: _enviando ? null : _enviar,
        autofoco: true,
        aoCancelar: _editando == null ? null : _cancelarEdicao,
      ),
    ],
  );
}
