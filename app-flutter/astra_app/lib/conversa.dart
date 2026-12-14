import 'dart:async';

import 'package:astra_app/conversa/erros_da_conversa.dart';
import 'package:astra_app/conversa/falha_no_canto.dart';
import 'package:astra_app/conversa/linhas_do_dia.dart';
import 'package:astra_app/conversa/lista_de_mensagens.dart';
import 'package:astra_app/conversa/mensagens_visiveis.dart';
import 'package:astra_app/conversa/pulo_para_mensagem.dart';
import 'package:astra_app/conversa/referencia_da_resposta.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, TipoDeAviso;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _distanciaParaCarregar = 400.0;
const _folgaDoFim = 8.0;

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
    required this.apagar,
    required this.rascunho,
    required this.guardarRascunho,
    this.editar,
    this.sussurro = false,
  });

  final String canal;
  final String nome;
  final Future<PaginaDeMensagens> mensagens;
  final Future<PaginaDeMensagens> Function(String cursor) anteriores;
  final Stream<MensagemAoVivo> aoVivo;
  final VoidCallback tentarDeNovo;
  final Future<Mensagem> Function(String texto, String? respondeA) enviar;
  final String meuId;
  final Future<String> Function(String mensagem, String texto)? editar;
  final Future<void> Function(String mensagem) apagar;
  final String rascunho;
  final ValueChanged<String> guardarRascunho;
  final bool sussurro;

  @override
  State<ColunaDaConversa> createState() => _ColunaDaConversaState();
}

class _ColunaDaConversaState extends State<ColunaDaConversa> {
  late final _texto = TextEditingController();
  final _rolagem = ScrollController();
  late final _pulo = PuloParaMensagem(_rolagem)..addListener(() => setState(() {}));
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
  Mensagem? _respondendo;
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
    _pulo.dispose();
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
      if (_respondendo?.id == id) _respondendo = null;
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

  void _irParaOriginal(String id) => unawaited(_pulo.ir(id, semMovimento: MediaQuery.disableAnimationsOf(context)));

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

  void _abrirMenu(Mensagem mensagem, Offset posicao) {
    final textos = Textos.of(context);
    abrirMenuDeContexto(
      context,
      posicao: posicao,
      itens: [
        ItemDeMenu(rotulo: textos.conversaResponder, aoEscolher: () => _comecarResposta(mensagem)),
        if (mensagem.autorId == widget.meuId) ...[
          if (widget.editar != null)
            ItemDeMenu(rotulo: textos.conversaEditar, aoEscolher: () => _comecarEdicao(mensagem)),
          ItemDeMenu(
            rotulo: textos.conversaApagar,
            perigo: true,
            aoEscolher: () => unawaited(_confirmarExclusao(mensagem)),
          ),
        ],
      ],
    );
  }

  void _comecarResposta(Mensagem mensagem) {
    if (!mounted) return;
    if (_editando != null) _cancelarEdicao();
    setState(() {
      _respondendo = mensagem;
      _erro = null;
    });
  }

  void _comecarEdicao(Mensagem mensagem) {
    if (!mounted) return;
    if (_editando == null) _rascunhoSalvo = _texto.text;
    setState(() {
      _editando = mensagem;
      _respondendo = null;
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

  void _cancelarResposta() => setState(() => _respondendo = null);

  VoidCallback? get _aoCancelar => switch ((_editando, _respondendo)) {
    (Mensagem(), _) => _cancelarEdicao,
    (_, Mensagem()) => _cancelarResposta,
    _ => null,
  };

  Future<void> _confirmarExclusao(Mensagem mensagem) async {
    if (!mounted) return;
    final textos = Textos.of(context);
    final confirmou = await pedirConfirmacao(
      context,
      titulo: textos.conversaApagarTitulo,
      texto: textos.conversaApagarTexto,
      rotuloDeConfirmar: textos.conversaApagar,
      rotuloDeCancelar: textos.conversaCancelar,
    );
    if (!confirmou || !mounted) return;
    setState(() => _erro = null);
    try {
      await widget.apagar(mensagem.id);
      if (mounted) _apagou(mensagem.id);
    } catch (erro) {
      if (mounted) {
        setState(() => _erro = mensagemDoErroDeExclusao(textos, erro is ErroDeAcesso ? erro : ErroDeAcesso.servidor));
      }
    }
  }

  Future<void> _enviar() async {
    final textos = Textos.of(context);
    final editando = _editando;
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      if (editando == null) {
        final enviada = await widget.enviar(_texto.text, _respondendo?.id);
        if (!mounted) return;
        _texto.clear();
        setState(() => _respondendo = null);
        _receber(enviada, propria: true);
        _irParaOFim();
      } else if (widget.editar case final editar?) {
        final conteudo = await editar(editando.id, _texto.text);
        if (!mounted) return;
        final continua = _editando?.id == editando.id;
        setState(() {
          _editadas[editando.id] = conteudo;
          if (continua) _editando = null;
        });
        if (continua) _escrever(_rascunhoSalvo);
      }
    } catch (erro) {
      if (mounted) {
        setState(() => _erro = mensagemDoErroDeEnvio(textos, erro is ErroDeAcesso ? erro : ErroDeAcesso.servidor));
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Widget _conteudo(AsyncSnapshot<PaginaDeMensagens> resultado) {
    final textos = Textos.of(context);
    if (resultado.connectionState != ConnectionState.done) {
      return Text(textos.conversaCarregando, style: Tipos.apoio);
    }
    if (resultado.error case final erro?) {
      return FalhaNoCanto(erro: erro, tentarDeNovo: widget.tentarDeNovo);
    }
    final pagina = resultado.requireData;
    final visiveis = mensagensVisiveis(
      anteriores: _antigas,
      carregadas: pagina.mensagens,
      novas: _novas,
      pendentes: _pendentes,
      apagadas: _apagadas,
      editadas: _editadas,
    );
    final carregadas = {
      for (final m in [...visiveis.principal, ...visiveis.aoFim]) m.id,
    };
    Widget cartao(Mensagem m, String hora) => EntradaDaMensagem(
      key: ValueKey(m.id),
      consumirEntrada: () => _entrando.remove(m.id),
      child: CartaoDeMensagem(
        autor: m.autor,
        hora: hora,
        texto: m.conteudo,
        editada: m.editada,
        rotuloDeEditada: textos.conversaEditada,
        destacada: _pulo.destacada == m.id,
        referencia: referenciaDaResposta(
          textos,
          m.respondeA,
          _apagadas,
          carregadas: carregadas,
          irPara: _irParaOriginal,
        ),
        aoAbrirMenu: (posicao) => _abrirMenu(m, posicao),
      ),
    );
    final hoje = DateTime.now();
    final base = linhasPorDia(textos, visiveis.principal, hoje, cartao);
    final fim = linhasPorDia(textos, visiveis.aoFim, hoje, cartao, base.dia);
    if (base.linhas.isEmpty && fim.linhas.isEmpty) {
      return Text(textos.conversaVazia, style: Tipos.apoio);
    }
    final Widget? topo = switch (_erroAntes) {
      final erro? => FalhaNoCanto(
        erro: erro,
        tentarDeNovo: () {
          setState(() => _erroAntes = null);
          unawaited(_carregarAnteriores(pagina));
        },
      ),
      _ when _carregandoAntes => Text(textos.conversaCarregandoAnteriores, style: Tipos.apoio),
      _ => null,
    };
    final historia = [...base.linhas.reversed, ?topo];
    return ListaDeMensagens(
      rolagem: _rolagem,
      centro: _centro,
      historia: historia,
      aoFim: fim.linhas,
      aoMudarMetricas: () => _verificarTopo(pagina),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final titulo = widget.sussurro ? widget.nome : '# ${widget.nome}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(titulo, style: Tipos.rotulo, maxLines: 1, overflow: TextOverflow.ellipsis),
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
          dica: widget.sussurro ? textos.conversaDicaSussurro(widget.nome) : textos.conversaDica(widget.nome),
          rotuloDoBotao: _editando == null ? textos.conversaEnviar : textos.conversaSalvar,
          rotuloDaFaixa: switch ((_editando, _respondendo)) {
            (Mensagem(), _) => textos.conversaEditando,
            (_, final Mensagem alvo) => textos.conversaRespondendoA(alvo.autor),
            _ => null,
          },
          rotuloDeCancelar: textos.conversaCancelar,
          rotuloDoContador: (restante) =>
              restante < 0 ? textos.conversaExcede(-restante) : textos.conversaRestam(restante),
          controle: _texto,
          aoEnviar: _enviando ? null : _enviar,
          autofoco: true,
          aoCancelar: _aoCancelar,
        ),
      ],
    );
  }
}
