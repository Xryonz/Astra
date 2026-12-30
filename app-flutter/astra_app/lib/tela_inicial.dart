import 'dart:async';

import 'package:astra_app/ao_vivo.dart';
import 'package:astra_app/api_de_anexos.dart';
import 'package:astra_app/api_de_busca.dart';
import 'package:astra_app/api_de_fixadas.dart';
import 'package:astra_app/api_de_sussurros.dart';
import 'package:astra_app/api_do_seletor.dart';
import 'package:astra_app/busca/dialogo_da_busca.dart';
import 'package:astra_app/configuracoes/painel_de_configuracoes.dart';
import 'package:astra_app/conversa.dart';
import 'package:astra_app/conversa/pulo_para_mensagem.dart' show PedidoDePulo;
import 'package:astra_app/edicao_do_perfil.dart';
import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, PresencaAoVivo;
import 'package:astra_app/src/rust/api/busca.dart' show ResultadoDeBusca;
import 'package:astra_app/src/rust/api/constelacoes.dart' show Canal, Constelacao;
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/perfil.dart' show PerfilDaPessoa;
import 'package:astra_app/src/rust/api/perfil_ao_vivo.dart' show PerfilAoVivo;
import 'package:astra_app/src/rust/api/preferencias.dart' show Preferencias;
import 'package:astra_app/src/rust/api/sessao.dart' show Usuario;
import 'package:astra_app/src/rust/api/sussurros.dart' show Sussurro;
import 'package:astra_app/src/rust/api/voz.dart' show EstadoDaVoz;
import 'package:astra_app/tela_inicial/area_dos_sussurros.dart';
import 'package:astra_app/tela_inicial/barra_da_chamada.dart';
import 'package:astra_app/tela_inicial/barra_de_constelacoes.dart';
import 'package:astra_app/tela_inicial/barra_de_voz.dart';
import 'package:astra_app/tela_inicial/coluna_de_canais.dart';
import 'package:astra_app/tela_inicial/coluna_de_membros.dart';
import 'package:astra_app/tela_inicial/colunas_da_casca.dart';
import 'package:astra_app/tela_inicial/na_chamada.dart';
import 'package:astra_app/voz.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

export 'package:astra_app/tela_inicial/coluna_de_membros.dart' show AplicarPresenca;

const _larguraDaJanelaComMembros = 1280.0;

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
    required this.voz,
    required this.sussurros,
    required this.obterConta,
    required this.edicaoDoPerfil,
    required this.aoSalvarPerfil,
    required this.versao,
    required this.preferencias,
    required this.aoMudarPreferencias,
    this.anexos,
    this.busca = const ApiDeBusca(),
    this.fixadas = const ApiDeFixadas(),
    this.seletor,
  });

  final Usuario usuario;
  final VoidCallback sair;
  final Future<List<Constelacao>> Function() listarConstelacoes;
  final Future<List<GrupoDeMembros>> Function({required String constelacao}) listarMembros;
  final Future<PerfilDaPessoa> Function({required String pessoa}) obterPerfil;
  final AplicarPresenca aplicarPresenca;
  final Future<PaginaDeMensagens> Function({required String canal, String? antes}) listarMensagens;
  final Future<Mensagem> Function({required String canal, required String conteudo, String? respondeA}) enviarMensagem;
  final Future<String> Function({required String canal, required String mensagem, required String conteudo})
  editarMensagem;
  final Future<void> Function({required String canal, required String mensagem}) apagarMensagem;
  final AoVivo aoVivo;
  final Voz voz;
  final ApiDeSussurros sussurros;
  final Future<DadosDaConta> Function() obterConta;
  final EdicaoDoPerfil edicaoDoPerfil;
  final VoidCallback aoSalvarPerfil;
  final String Function() versao;
  final ValueListenable<Preferencias> preferencias;
  final ValueChanged<Preferencias> aoMudarPreferencias;
  final ApiDeAnexos? anexos;
  final ApiDeBusca busca;
  final ApiDeFixadas fixadas;
  final ApiDoSeletor? seletor;

  @override
  State<TelaInicial> createState() => _TelaInicialState();
}

class _TelaInicialState extends State<TelaInicial> {
  late Future<List<Constelacao>> _constelacoes = widget.listarConstelacoes();
  String? _escolhida;
  bool _membrosNoLugarDosCanais = false;
  bool _nosSussurros = false;
  bool _configuracoes = false;
  Sussurro? _sussurroInicial;
  Canal? _canal;
  PedidoDePulo? _pedido;
  var _buscando = false;
  final _conteudo = GlobalKey();
  Future<PaginaDeMensagens>? _mensagens;
  final _novas = StreamController<MensagemAoVivo>.broadcast();
  final _presencas = StreamController<PresencaAoVivo>.broadcast();
  final _perfis = StreamController<PerfilAoVivo>.broadcast();
  final _rascunhos = <String, String>{};
  late final StreamSubscription<MensagemAoVivo> _assinatura;
  late final StreamSubscription<PresencaAoVivo> _assinaturaDaPresenca;
  late final StreamSubscription<PerfilAoVivo> _assinaturaDosPerfis;
  late final StreamSubscription<EstadoDaVoz> _assinaturaDaVoz;
  final _chamada = ValueNotifier<SituacaoDaChamada?>(null);
  final _naChamada = ValueNotifier<NaChamada>(NaChamada.ninguem);

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_aoTecla);
    _assinatura = widget.aoVivo.iniciar().listen(_novas.add);
    _assinaturaDaPresenca = widget.aoVivo.iniciarPresenca().listen(_presencas.add);
    _assinaturaDosPerfis = widget.aoVivo.iniciarPerfis().listen(_aoPerfil);
    _assinaturaDaVoz = widget.voz.iniciar().listen((estado) {
      _chamada.value = situacaoDaChamada(estado);
      _naChamada.value = naChamada(estado, meuId: widget.usuario.id);
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_aoTecla);
    unawaited(_assinatura.cancel());
    unawaited(_assinaturaDaPresenca.cancel());
    unawaited(_assinaturaDosPerfis.cancel());
    unawaited(_assinaturaDaVoz.cancel());
    unawaited(_presencas.close());
    unawaited(_perfis.close());
    widget.aoVivo.parar();
    widget.voz.sair();
    _chamada.dispose();
    _naChamada.dispose();
    super.dispose();
  }

  bool _aoTecla(KeyEvent evento) {
    final ctrlF =
        evento is KeyDownEvent &&
        evento.logicalKey == LogicalKeyboardKey.keyF &&
        HardwareKeyboard.instance.isControlPressed;
    if (ctrlF) unawaited(_buscar());
    return ctrlF;
  }

  Future<void> _buscar() async {
    if (_buscando || _configuracoes) return;
    _buscando = true;
    final achado = await abrirBusca(_conteudo.currentContext!, api: widget.busca);
    _buscando = false;
    if (achado != null && mounted) await _irParaOAchado(achado);
  }

  Constelacao? _atual(List<Constelacao> lista) =>
      lista.where((item) => item.id == _escolhida).firstOrNull ?? lista.firstOrNull;

  Future<void> _irParaOAchado(ResultadoDeBusca achado) async {
    final lista = await _constelacoes.catchError((_) => const <Constelacao>[]);
    final constelacao = lista.where((item) => item.id == achado.constelacao).firstOrNull;
    final canais = constelacao?.grupos.expand((grupo) => grupo.canais);
    final canal = canais?.where((item) => item.id == achado.canal).firstOrNull;
    if (!mounted || constelacao == null || canal == null) return;
    if (_nosSussurros || _atual(lista)?.id != constelacao.id) _escolher(constelacao.id);
    _abrir(canal);
    setState(() => _pedido = PedidoDePulo(achado.mensagem));
  }

  void _aoPerfil(PerfilAoVivo perfil) {
    if (perfil.pessoa == widget.usuario.id) widget.aoSalvarPerfil();
    _perfis.add(perfil);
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
      _nosSussurros = false;
      _canal = null;
      _mensagens = null;
    });
  }

  void _abrirSussurros({Sussurro? com}) {
    if (_nosSussurros) return;
    widget.aoVivo.acompanhar();
    setState(() {
      _nosSussurros = true;
      _sussurroInicial = com;
      _membrosNoLugarDosCanais = false;
      _canal = null;
      _mensagens = null;
    });
  }

  Future<void> _sussurrarCom(String pessoa) async {
    final sussurro = await widget.sussurros.abrir(pessoa: pessoa);
    if (mounted) _abrirSussurros(com: sussurro);
  }

  void _abrir(Canal canal) {
    if (canal.id == _canal?.id) return;
    widget.aoVivo.acompanhar(canal: canal.id);
    setState(() {
      _canal = canal;
      _pedido = null;
      _mensagens = widget.listarMensagens(canal: canal.id)..ignore();
    });
  }

  void _recarregarMensagens(Canal canal) {
    setState(() {
      _mensagens = widget.listarMensagens(canal: canal.id)..ignore();
    });
  }

  Widget _corpo(AsyncSnapshot<List<Constelacao>> resultado, Constelacao? escolhida) {
    final textos = Textos.of(context);
    if (resultado.connectionState != ConnectionState.done) {
      return Text(textos.telaInicialCarregando, style: context.tema.apoio);
    }
    if (resultado.error case final erro?) {
      return Falha(erro: erro, tentarDeNovo: _recarregar);
    }
    if (escolhida == null) {
      return Text(textos.telaInicialVazia, style: context.tema.apoio);
    }
    return ColunaDeCanais(
      key: ValueKey(escolhida.id),
      grupos: escolhida.grupos,
      aberto: _canal?.id,
      aoAbrir: _abrir,
      aoEntrarNaVoz: (canal) => widget.voz.entrar(canal: canal.id),
      voz: widget.voz,
      naChamada: _naChamada,
      presencas: _presencas.stream,
      carregarMembros: () => widget.listarMembros(constelacao: escolhida.id),
    );
  }

  Widget _membros(Constelacao constelacao) => ColunaDeMembros(
    key: ValueKey(constelacao.id),
    carregar: () => widget.listarMembros(constelacao: constelacao.id),
    carregarPerfil: (pessoa) => widget.obterPerfil(pessoa: pessoa),
    presencas: _presencas.stream,
    aplicarPresenca: widget.aplicarPresenca,
    perfis: _perfis.stream,
    aplicarPerfil: widget.aoVivo.perfilNosMembros,
    meuId: widget.usuario.id,
    aoSussurrar: _sussurrarCom,
  );

  ColunaDaConversa? _conversa(String? constelacao) {
    final canal = _canal;
    final mensagens = _mensagens;
    if (canal == null || mensagens == null) return null;
    return ColunaDaConversa(
      key: ValueKey(canal.id),
      canal: canal.id,
      nome: canal.nome,
      mensagens: mensagens,
      anteriores: (cursor) => widget.listarMensagens(canal: canal.id, antes: cursor),
      aoVivo: _novas.stream,
      tentarDeNovo: () => _recarregarMensagens(canal),
      enviar: (texto, respondeA) => widget.enviarMensagem(canal: canal.id, conteudo: texto, respondeA: respondeA),
      meuId: widget.usuario.id,
      editar: (mensagem, texto) => widget.editarMensagem(canal: canal.id, mensagem: mensagem, conteudo: texto),
      apagar: (mensagem) => widget.apagarMensagem(canal: canal.id, mensagem: mensagem),
      rascunho: _rascunhos[canal.id] ?? '',
      guardarRascunho: (texto) => _rascunhos[canal.id] = texto,
      anexos: widget.anexos?.paraCanal(canal.id),
      irPara: _pedido,
      fixadas: widget.fixadas,
      seletor: constelacao == null ? null : widget.seletor?.paraCanal(canal: canal.id, constelacao: constelacao),
    );
  }

  Widget _colunas(
    AsyncSnapshot<List<Constelacao>> resultado,
    Constelacao? escolhida, {
    required bool larga,
    required bool membrosAbertos,
  }) => ColunasDaCasca(
    lateral: membrosAbertos && escolhida != null ? _membros(escolhida) : _corpo(resultado, escolhida),
    barraDeVoz: BarraDaChamada(chamada: _chamada, constelacoes: resultado.data ?? const [], voz: widget.voz),
    conversa: _conversa(escolhida?.id),
    membros: escolhida != null && larga ? _membros(escolhida) : null,
  );

  @override
  Widget build(BuildContext context) => Overlay.wrap(
    child: Stack(
      key: _conteudo,
      fit: StackFit.expand,
      children: [
        Padding(
          padding: const EdgeInsets.all(Espacos.margemDaJanela),
          child: FutureBuilder<List<Constelacao>>(
            future: _constelacoes,
            builder: (context, resultado) {
              final textos = Textos.of(context);
              final pronta = resultado.connectionState == ConnectionState.done && resultado.error == null;
              final lista = pronta ? resultado.requireData : const <Constelacao>[];
              final escolhida = _atual(lista);
              final larga = MediaQuery.sizeOf(context).width >= _larguraDaJanelaComMembros;
              final membrosAbertos = escolhida != null && !larga && _membrosNoLugarDosCanais;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BarraDeConstelacoes(
                    usuario: widget.usuario,
                    sair: widget.sair,
                    lista: lista,
                    escolhida: escolhida,
                    dica: escolhida == null || larga
                        ? null
                        : membrosAbertos
                        ? textos.telaInicialDicaCanais
                        : textos.telaInicialDicaMembros,
                    nosSussurros: _nosSussurros,
                    aoAbrirSussurros: _abrirSussurros,
                    aoBuscar: _buscar,
                    aoAbrirConfiguracoes: () => setState(() => _configuracoes = true),
                    aoEscolher: (id) {
                      if (_nosSussurros || id != escolhida?.id) {
                        _escolher(id);
                      } else if (!larga) {
                        setState(() => _membrosNoLugarDosCanais = !_membrosNoLugarDosCanais);
                      }
                    },
                  ),
                  const SizedBox(width: Espacos.respiroDoDialogo),
                  Expanded(
                    child: _nosSussurros
                        ? AreaDosSussurros(
                            api: widget.sussurros,
                            anexos: widget.anexos,
                            seletor: widget.seletor,
                            aoVivo: widget.aoVivo,
                            novas: _novas.stream,
                            perfis: _perfis.stream,
                            meuId: widget.usuario.id,
                            rascunhos: _rascunhos,
                            inicial: _sussurroInicial,
                          )
                        : _colunas(resultado, escolhida, larga: larga, membrosAbertos: membrosAbertos),
                  ),
                ],
              );
            },
          ),
        ),
        if (_configuracoes)
          PainelDeConfiguracoes(
            obterConta: widget.obterConta,
            edicaoDoPerfil: widget.edicaoDoPerfil,
            emojis: widget.seletor?.emojis,
            aoSalvarPerfil: widget.aoSalvarPerfil,
            versao: widget.versao,
            preferencias: widget.preferencias,
            aoMudarPreferencias: widget.aoMudarPreferencias,
            listarAparelhos: widget.voz.listarAparelhos,
            aoFechar: () => setState(() => _configuracoes = false),
          ),
      ],
    ),
  );
}
