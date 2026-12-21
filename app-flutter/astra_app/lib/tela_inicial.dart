import 'dart:async';
import 'dart:math';

import 'package:astra_app/ao_vivo.dart';
import 'package:astra_app/api_de_anexos.dart';
import 'package:astra_app/api_de_sussurros.dart';
import 'package:astra_app/configuracoes/painel_de_configuracoes.dart';
import 'package:astra_app/conversa.dart';
import 'package:astra_app/edicao_do_perfil.dart';
import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, PresencaAoVivo;
import 'package:astra_app/src/rust/api/constelacoes.dart' show Canal, Constelacao;
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/perfil.dart' show PerfilDaPessoa;
import 'package:astra_app/src/rust/api/preferencias.dart' show Preferencias;
import 'package:astra_app/src/rust/api/sessao.dart' show Usuario;
import 'package:astra_app/src/rust/api/sussurros.dart' show Sussurro;
import 'package:astra_app/src/rust/api/voz.dart' show EstadoDaVoz;
import 'package:astra_app/tela_inicial/area_dos_sussurros.dart';
import 'package:astra_app/tela_inicial/barra_de_constelacoes.dart';
import 'package:astra_app/tela_inicial/barra_de_voz.dart';
import 'package:astra_app/tela_inicial/coluna.dart' show larguraDaColunaLateral;
import 'package:astra_app/tela_inicial/coluna_de_canais.dart';
import 'package:astra_app/tela_inicial/coluna_de_membros.dart';
import 'package:astra_app/tela_inicial/na_chamada.dart';
import 'package:astra_app/voz.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

export 'package:astra_app/tela_inicial/coluna_de_membros.dart' show AplicarPresenca;

const _larguraDaColunaDeMembros = 280.0;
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
  Future<PaginaDeMensagens>? _mensagens;
  final _novas = StreamController<MensagemAoVivo>.broadcast();
  final _presencas = StreamController<PresencaAoVivo>.broadcast();
  final _rascunhos = <String, String>{};
  late final StreamSubscription<MensagemAoVivo> _assinatura;
  late final StreamSubscription<PresencaAoVivo> _assinaturaDaPresenca;
  late final StreamSubscription<EstadoDaVoz> _assinaturaDaVoz;
  final _chamada = ValueNotifier<SituacaoDaChamada?>(null);
  final _naChamada = ValueNotifier<NaChamada>(NaChamada.ninguem);

  @override
  void initState() {
    super.initState();
    _assinatura = widget.aoVivo.iniciar().listen(_novas.add);
    _assinaturaDaPresenca = widget.aoVivo.iniciarPresenca().listen(_presencas.add);
    _assinaturaDaVoz = widget.voz.iniciar().listen((estado) {
      _chamada.value = situacaoDaChamada(estado);
      _naChamada.value = naChamada(estado, meuId: widget.usuario.id);
    });
  }

  @override
  void dispose() {
    unawaited(_assinatura.cancel());
    unawaited(_assinaturaDaPresenca.cancel());
    unawaited(_assinaturaDaVoz.cancel());
    unawaited(_presencas.close());
    widget.aoVivo.parar();
    widget.voz.sair();
    _chamada.dispose();
    _naChamada.dispose();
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
    meuId: widget.usuario.id,
    aoSussurrar: _sussurrarCom,
  );

  ColunaDaConversa? _conversa() {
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
    );
  }

  String _nomeDaSala(List<Constelacao> constelacoes, String canal) =>
      constelacoes
          .expand((constelacao) => constelacao.grupos)
          .expand((grupo) => grupo.canais)
          .where((item) => item.id == canal)
          .firstOrNull
          ?.nome ??
      Textos.of(context).vozSalaDesconhecida;

  Widget _barraDeVoz(List<Constelacao> constelacoes) => ValueListenableBuilder<SituacaoDaChamada?>(
    valueListenable: _chamada,
    builder: (context, situacao, _) => situacao == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: Espacos.rodapeDoDialogo),
            child: BarraDeVoz(
              sala: _nomeDaSala(constelacoes, situacao.canal),
              situacao: situacao,
              aoSilenciar: () => widget.voz.silenciar(silenciado: !situacao.mudo),
              aoEnsurdecer: () => widget.voz.ensurdecer(ensurdecido: !situacao.surdo),
              aoSair: widget.voz.sair,
            ),
          ),
  );

  Widget _colunas(
    AsyncSnapshot<List<Constelacao>> resultado,
    Constelacao? escolhida, {
    required bool larga,
    required bool membrosAbertos,
  }) => LayoutBuilder(
    builder: (context, area) {
      final conversa = _conversa();
      final espaco = conversa == null ? area.maxWidth : (area.maxWidth - Espacos.respiroDoDialogo) / 2;
      final comMembros = escolhida != null && larga;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: min(larguraDaColunaLateral, espaco),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: membrosAbertos && escolhida != null ? _membros(escolhida) : _corpo(resultado, escolhida),
                  ),
                ),
                _barraDeVoz(resultado.data ?? const []),
              ],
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
  );

  @override
  Widget build(BuildContext context) => Overlay.wrap(
    child: Stack(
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
              final escolhida = lista.where((item) => item.id == _escolhida).firstOrNull ?? lista.firstOrNull;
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
                            aoVivo: widget.aoVivo,
                            novas: _novas.stream,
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
            aoSalvarPerfil: widget.aoSalvarPerfil,
            versao: widget.versao,
            preferencias: widget.preferencias,
            aoMudarPreferencias: widget.aoMudarPreferencias,
            aoFechar: () => setState(() => _configuracoes = false),
          ),
      ],
    ),
  );
}
