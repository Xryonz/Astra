import 'dart:async';
import 'dart:math';

import 'package:astra_app/ao_vivo.dart';
import 'package:astra_app/api_de_anexos.dart';
import 'package:astra_app/api_de_sussurros.dart';
import 'package:astra_app/api_do_seletor.dart';
import 'package:astra_app/conversa.dart';
import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, TipoDeAviso;
import 'package:astra_app/src/rust/api/mensagens.dart' show PaginaDeMensagens;
import 'package:astra_app/src/rust/api/perfil_ao_vivo.dart' show PerfilAoVivo;
import 'package:astra_app/src/rust/api/sussurros.dart' show Sussurro;
import 'package:astra_app/tela_inicial/coluna.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AreaDosSussurros extends StatefulWidget {
  const AreaDosSussurros({
    super.key,
    required this.api,
    required this.aoVivo,
    required this.novas,
    required this.perfis,
    required this.meuId,
    required this.rascunhos,
    this.inicial,
    this.anexos,
    this.seletor,
  });

  final ApiDeSussurros api;
  final AoVivo aoVivo;
  final Stream<MensagemAoVivo> novas;
  final Stream<PerfilAoVivo> perfis;
  final String meuId;
  final Map<String, String> rascunhos;
  final Sussurro? inicial;
  final ApiDeAnexos? anexos;
  final ApiDoSeletor? seletor;

  @override
  State<AreaDosSussurros> createState() => _AreaDosSussurrosState();
}

class _AreaDosSussurrosState extends State<AreaDosSussurros> {
  List<Sussurro>? _conversas;
  Object? _erro;
  var _leitura = 0;
  var _lendo = false;
  final _perfisChegados = <PerfilAoVivo>[];
  late final StreamSubscription<MensagemAoVivo> _assinatura;
  late final StreamSubscription<PerfilAoVivo> _assinaturaDosPerfis;
  Sussurro? _aberto;
  Future<PaginaDeMensagens>? _mensagens;

  @override
  void initState() {
    super.initState();
    _assinatura = widget.novas.listen(_aoAviso);
    _assinaturaDosPerfis = widget.perfis.listen(_aoPerfil);
    if (widget.inicial case final inicial?) _selecionar(inicial);
    unawaited(_ler());
  }

  @override
  void dispose() {
    unawaited(_assinatura.cancel());
    unawaited(_assinaturaDosPerfis.cancel());
    widget.aoVivo.acompanharSussurro();
    super.dispose();
  }

  List<Sussurro> _comPerfil(List<Sussurro> lista, PerfilAoVivo perfil) =>
      widget.aoVivo.perfilNosSussurros(sussurros: lista, perfil: perfil);

  Future<void> _ler() async {
    final leitura = ++_leitura;
    _lendo = true;
    _perfisChegados.clear();
    try {
      final lista = await widget.api.listar();
      if (!mounted || leitura != _leitura) return;
      setState(() {
        _lendo = false;
        _conversas = _perfisChegados.fold<List<Sussurro>>(lista, _comPerfil);
        _erro = null;
      });
    } catch (erro) {
      if (!mounted || leitura != _leitura) return;
      _lendo = false;
      if (_conversas != null) return;
      setState(() => _erro = erro);
    }
  }

  void _aoPerfil(PerfilAoVivo perfil) {
    if (_lendo) _perfisChegados.add(perfil);
    final conversas = _conversas;
    final aberto = _aberto;
    setState(() {
      if (conversas != null) _conversas = _comPerfil(conversas, perfil);
      if (aberto != null) _aberto = _comPerfil([aberto], perfil).single;
    });
  }

  void _recarregarLista() {
    setState(() {
      _conversas = null;
      _erro = null;
    });
    unawaited(_ler());
  }

  void _aoAviso(MensagemAoVivo aviso) {
    if (aviso.tipo != TipoDeAviso.nova) return;
    final conversas = _conversas ?? const <Sussurro>[];
    final posicao = conversas.indexWhere((sussurro) => sussurro.id == aviso.canal);
    if (posicao < 0) {
      unawaited(_ler());
    } else if (posicao > 0) {
      setState(() {
        _conversas = [conversas[posicao], ...conversas.take(posicao), ...conversas.skip(posicao + 1)];
      });
    }
  }

  void _selecionar(Sussurro sussurro) {
    widget.aoVivo.acompanharSussurro(conversa: sussurro.id);
    _aberto = sussurro;
    _mensagens = widget.api.listarMensagens(conversa: sussurro.id)..ignore();
  }

  void _abrir(Sussurro sussurro) {
    if (sussurro.id == _aberto?.id) return;
    setState(() => _selecionar(sussurro));
  }

  void _recarregarMensagens(Sussurro sussurro) {
    setState(() {
      _mensagens = widget.api.listarMensagens(conversa: sussurro.id)..ignore();
    });
  }

  Widget _coluna() {
    final textos = Textos.of(context);
    if (_erro case final erro?) return Falha(erro: erro, tentarDeNovo: _recarregarLista);
    final lista = _conversas;
    if (lista == null) return Text(textos.sussurrosCarregando, style: context.tema.apoio);
    if (lista.isEmpty) return Text(textos.sussurrosVazio, style: context.tema.apoio);
    return Coluna(
      titulo: textos.sussurrosTitulo,
      filhos: [
        for (final (indice, sussurro) in lista.indexed) ...[
          if (indice > 0) const SizedBox(height: Espacos.rodapeDoDialogo),
          _LinhaDeSussurro(sussurro, selecionado: sussurro.id == _aberto?.id, aoAbrir: () => _abrir(sussurro)),
        ],
      ],
    );
  }

  Widget? _conversa() {
    final sussurro = _aberto;
    final mensagens = _mensagens;
    if (sussurro == null || mensagens == null) return null;
    final api = widget.api;
    return ColunaDaConversa(
      key: ValueKey(sussurro.id),
      canal: sussurro.id,
      nome: sussurro.com,
      sussurro: true,
      mensagens: mensagens,
      anteriores: (cursor) => api.listarMensagens(conversa: sussurro.id, antes: cursor),
      aoVivo: widget.novas,
      tentarDeNovo: () => _recarregarMensagens(sussurro),
      enviar: (texto, respondeA) => api.enviar(conversa: sussurro.id, conteudo: texto, respondeA: respondeA),
      meuId: widget.meuId,
      apagar: (mensagem) => api.apagar(conversa: sussurro.id, mensagem: mensagem),
      rascunho: widget.rascunhos[sussurro.id] ?? '',
      guardarRascunho: (texto) => widget.rascunhos[sussurro.id] = texto,
      anexos: widget.anexos?.paraSussurro(sussurro.id),
      seletor: widget.seletor?.paraSussurro(sussurro.id),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, area) {
      final conversa = _conversa();
      final espaco = conversa == null ? area.maxWidth : (area.maxWidth - Espacos.respiroDoDialogo) / 2;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: min(larguraDaColunaLateral, espaco),
            child: Align(alignment: Alignment.topLeft, child: _coluna()),
          ),
          if (conversa != null) ...[
            const SizedBox(width: Espacos.respiroDoDialogo),
            Expanded(child: conversa),
          ],
        ],
      );
    },
  );
}

class _LinhaDeSussurro extends StatelessWidget {
  const _LinhaDeSussurro(this.sussurro, {required this.selecionado, required this.aoAbrir});

  final Sussurro sussurro;
  final bool selecionado;
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) => ItemDeLista(
    compacto: true,
    selecionado: selecionado,
    aoToque: aoAbrir,
    child: Semantics(
      label: Textos.of(context).sussurrosRotulo(sussurro.com),
      excludeSemantics: true,
      child: Row(
        children: [
          AvatarDeInicial(nome: sussurro.com, foto: sussurro.avatar),
          const SizedBox(width: Espacos.rodapeDoDialogo),
          Expanded(
            child: Text(sussurro.com, style: context.tema.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    ),
  );
}
