import 'dart:async';

import 'package:astra_app/api_de_anexos.dart' show EnvioDeAnexos;
import 'package:astra_app/api_de_fixadas.dart';
import 'package:astra_app/api_do_seletor.dart' show EnvioDoSeletor;
import 'package:astra_app/conversa/anexos_a_enviar.dart';
import 'package:astra_app/conversa/anexos_da_mensagem.dart';
import 'package:astra_app/conversa/aviso_da_conversa.dart';
import 'package:astra_app/conversa/caixa_da_conversa.dart';
import 'package:astra_app/conversa/confirmar_exclusao.dart';
import 'package:astra_app/conversa/erros_da_conversa.dart';
import 'package:astra_app/conversa/falha_no_canto.dart';
import 'package:astra_app/conversa/fixacoes_da_conversa.dart';
import 'package:astra_app/conversa/historico_da_conversa.dart';
import 'package:astra_app/conversa/linhas_do_dia.dart';
import 'package:astra_app/conversa/lista_de_mensagens.dart';
import 'package:astra_app/conversa/mensagens_visiveis.dart';
import 'package:astra_app/conversa/menu_da_mensagem.dart';
import 'package:astra_app/conversa/modo_da_caixa.dart';
import 'package:astra_app/conversa/pulo_para_mensagem.dart';
import 'package:astra_app/conversa/referencia_da_resposta.dart';
import 'package:astra_app/conversa/topo_do_historico.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/seletor/dialogo_do_seletor.dart' show abrirSeletor;
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, TipoDeAviso;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/titulo_da_coluna.dart';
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
    this.anexos,
    this.irPara,
    this.fixadas,
    this.seletor,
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
  final EnvioDeAnexos? anexos;
  final PedidoDePulo? irPara;
  final ApiDeFixadas? fixadas;
  final EnvioDoSeletor? seletor;

  @override
  State<ColunaDaConversa> createState() => _ColunaDaConversaState();
}

class _ColunaDaConversaState extends State<ColunaDaConversa> {
  late final _texto = TextEditingController();
  final _rolagem = ScrollController();
  late final _pulo = PuloParaMensagem(_rolagem)..addListener(() => setState(() {}));
  late final _historico = HistoricoDaConversa((cursor) => widget.anteriores(cursor))
    ..addListener(() => setState(() {}));
  final _centro = UniqueKey();
  late final StreamSubscription<MensagemAoVivo> _assinatura;
  var _novas = <Mensagem>[];
  var _pendentes = <Mensagem>[];
  final _entrando = <String>{};
  final _editadas = <String, String>{};
  final _apagadas = <String>{};
  late final _modo = ModoDaCaixa(_texto, () => _erro = null)..addListener(() => setState(() {}));
  late final _anexos = widget.anexos == null ? null : AnexosAEnviar(widget.anexos!);
  late final _fixacoes = widget.fixadas == null
      ? null
      : FixacoesDaConversa(
          api: widget.fixadas!,
          canal: widget.canal,
          aoVivo: widget.aoVivo,
          aoMudar: () => setState(() {}),
          aoFalhar: (texto) => setState(() => _erro = texto),
          irPara: (id) => unawaited(_irAte(PedidoDePulo(id))),
        );
  var _enviando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _modo.escrever(widget.rascunho);
    _assinatura = widget.aoVivo.where((aviso) => aviso.canal == widget.canal).listen(_aoAviso);
    if (widget.irPara case final pedido?) unawaited(_irAte(pedido));
  }

  @override
  void didUpdateWidget(ColunaDaConversa antiga) {
    super.didUpdateWidget(antiga);
    if (widget.irPara case final pedido? when !identical(pedido, antiga.irPara)) unawaited(_irAte(pedido));
  }

  @override
  void dispose() {
    unawaited(_assinatura.cancel());
    _fixacoes?.descartar();
    _pulo.dispose();
    _historico.dispose();
    widget.guardarRascunho(_modo.rascunho);
    _modo.dispose();
    _texto.dispose();
    _anexos?.dispose();
    _rolagem.dispose();
    super.dispose();
  }

  void _aoAviso(MensagemAoVivo aviso) {
    final mensagem = aviso.mensagem;
    switch (aviso.tipo) {
      case TipoDeAviso.nova:
        _receber(mensagem);
      case TipoDeAviso.editada:
        setState(() => _editadas[mensagem.id] = mensagem.conteudo);
      case TipoDeAviso.apagada:
        _apagou(mensagem.id);
      case TipoDeAviso.fixacao:
        _fixacoes?.aoAviso(mensagem.id, fixada: mensagem.fixada);
    }
  }

  void _apagou(String id) {
    setState(() => _apagadas.add(id));
    _modo.apagou(id);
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

  Future<void> _irAte(PedidoDePulo pedido) async {
    final inicial = await widget.mensagens.then<PaginaDeMensagens?>((pagina) => pagina, onError: (_) => null);
    if (inicial == null || !mounted || !await _historico.carregarAte(inicial, pedido.mensagem)) return;
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) _irParaOriginal(pedido.mensagem);
  }

  Future<void> _carregarAnteriores(PaginaDeMensagens inicial) async {
    if (!await _historico.carregar(inicial)) return;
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
    final minha = mensagem.autorId == widget.meuId;
    final fixacoes = _fixacoes;
    abrirMenuDaMensagem(
      context,
      posicao: posicao,
      aoResponder: () => _comecarResposta(mensagem),
      aoEditar: minha && widget.editar != null ? () => _comecarEdicao(mensagem) : null,
      aoApagar: minha ? () => unawaited(_confirmarExclusao(mensagem)) : null,
      aoFixar: fixacoes == null ? null : () => _alternarFixacao(fixacoes, mensagem),
      fixada: fixacoes?.estaFixada(mensagem) ?? false,
    );
  }

  void _alternarFixacao(FixacoesDaConversa fixacoes, Mensagem mensagem) {
    if (mounted) unawaited(fixacoes.alternar(Textos.of(context), mensagem));
  }

  void _comecarResposta(Mensagem mensagem) {
    if (mounted) _modo.responder(mensagem);
  }

  void _comecarEdicao(Mensagem mensagem) {
    if (mounted) _modo.editar(mensagem, _editadas[mensagem.id] ?? mensagem.conteudo);
  }

  Future<void> _confirmarExclusao(Mensagem mensagem) async {
    if (!mounted) return;
    final textos = Textos.of(context);
    final confirmou = await confirmarExclusao(context);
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

  Future<void> _anexar() async {
    final textos = Textos.of(context);
    setState(() => _erro = null);
    try {
      await _anexos?.escolher();
    } catch (_) {
      if (mounted) setState(() => _erro = textos.conversaErroSeletor);
    }
  }

  Future<void> _durante(Future<void> Function() envio) async {
    final textos = Textos.of(context);
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await envio();
    } catch (erro) {
      if (mounted) {
        setState(() => _erro = mensagemDaFalhaNoEnvio(textos, erro));
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _enviar() {
    final editando = _modo.editando;
    return _durante(() async {
      if (editando == null) {
        final enviada = _anexos == null || _anexos.vazio
            ? await widget.enviar(_texto.text, _modo.respondendo?.id)
            : await _anexos.enviar(_texto.text, _modo.respondendo?.id);
        if (!mounted) return;
        _texto.clear();
        _modo.cancelarResposta();
        _receber(enviada, propria: true);
        _irParaOFim();
      } else if (widget.editar case final editar?) {
        final conteudo = await editar(editando.id, _texto.text);
        if (!mounted) return;
        setState(() => _editadas[editando.id] = conteudo);
        _modo.terminarEdicao(editando.id);
      }
    });
  }

  Future<void> _abrirSeletor() async {
    final envio = widget.seletor;
    if (envio == null) return;
    final escolhido = await abrirSeletor(context, envio: envio);
    if (escolhido == null || !mounted) return;
    await _durante(() async {
      final enviada = await escolhido(_modo.respondendo?.id);
      if (!mounted) return;
      _modo.cancelarResposta();
      _receber(enviada, propria: true);
      _irParaOFim();
    });
  }

  Widget _conteudo(AsyncSnapshot<PaginaDeMensagens> resultado) {
    final textos = Textos.of(context);
    if (resultado.connectionState != ConnectionState.done) {
      return Text(textos.conversaCarregando, style: context.tema.apoio);
    }
    if (resultado.error case final erro?) {
      return FalhaNoCanto(erro: erro, tentarDeNovo: widget.tentarDeNovo);
    }
    final pagina = resultado.requireData;
    final visiveis = mensagensVisiveis(
      anteriores: _historico.mensagens,
      carregadas: pagina.mensagens,
      novas: _novas,
      pendentes: _pendentes,
      apagadas: _apagadas,
      editadas: _editadas,
    );
    final carregadas = {
      for (final m in [...visiveis.principal, ...visiveis.aoFim]) m.id,
    };
    Widget cartao(Mensagem m, String hora) => Builder(
      key: ValueKey(m.id),
      builder: (_) => EntradaDaMensagem(
        consumirEntrada: () => _entrando.remove(m.id),
        child: CartaoDeMensagem(
          autor: m.autor,
          foto: m.avatar,
          hora: hora,
          texto: m.conteudo,
          editada: m.editada,
          marca: _fixacoes?.marca(textos, m),
          rotuloDeEditada: textos.conversaEditada,
          destacada: _pulo.destacada == m.id,
          referencia: referenciaDaResposta(
            textos,
            m.respondeA,
            _apagadas,
            carregadas: carregadas,
            irPara: _irParaOriginal,
          ),
          anexos: anexosDaMensagem(textos, m.anexos),
          aoAbrirMenu: (posicao) => _abrirMenu(m, posicao),
        ),
      ),
    );
    final hoje = DateTime.now();
    final base = linhasPorDia(textos, visiveis.principal, hoje, cartao);
    final fim = linhasPorDia(textos, visiveis.aoFim, hoje, cartao, base.dia);
    if (base.linhas.isEmpty && fim.linhas.isEmpty) {
      return Text(textos.conversaVazia, style: context.tema.apoio);
    }
    final topo = topoDoHistorico(context, _historico, () => unawaited(_carregarAnteriores(pagina)));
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
    final titulo = widget.sussurro ? widget.nome : '# ${widget.nome}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TituloDaColuna(titulo: titulo, acao: _fixacoes?.botao(context)),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        Expanded(
          child: Cartao(
            sobreOFundo: true,
            raio: Raios.listaDeMensagens,
            child: FutureBuilder<PaginaDeMensagens>(
              future: widget.mensagens,
              builder: (context, resultado) => _conteudo(resultado),
            ),
          ),
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        if (_erro case final erro?) AvisoDaConversa(texto: erro),
        CaixaDaConversa(
          nome: widget.nome,
          sussurro: widget.sussurro,
          controle: _texto,
          editando: _modo.editando,
          respondendo: _modo.respondendo,
          enviando: _enviando,
          aoEnviar: _enviar,
          aoCancelar: _modo.aoCancelar,
          aoAnexar: _anexar,
          anexos: _anexos,
          aoAbrirSeletor: widget.seletor == null ? null : () => unawaited(_abrirSeletor()),
          emojis: widget.seletor?.emojis,
        ),
      ],
    );
  }
}
