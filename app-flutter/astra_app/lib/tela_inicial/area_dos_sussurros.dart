import 'dart:async';
import 'dart:math';

import 'package:astra_app/ao_vivo.dart';
import 'package:astra_app/api_de_sussurros.dart';
import 'package:astra_app/conversa.dart';
import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo;
import 'package:astra_app/src/rust/api/mensagens.dart' show PaginaDeMensagens;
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
    required this.meuId,
    required this.rascunhos,
    this.inicial,
  });

  final ApiDeSussurros api;
  final AoVivo aoVivo;
  final Stream<MensagemAoVivo> novas;
  final String meuId;
  final Map<String, String> rascunhos;
  final Sussurro? inicial;

  @override
  State<AreaDosSussurros> createState() => _AreaDosSussurrosState();
}

class _AreaDosSussurrosState extends State<AreaDosSussurros> {
  late Future<List<Sussurro>> _lista = widget.api.listar();
  Sussurro? _aberto;
  Future<PaginaDeMensagens>? _mensagens;

  @override
  void initState() {
    super.initState();
    if (widget.inicial case final inicial?) _selecionar(inicial);
  }

  @override
  void dispose() {
    widget.aoVivo.acompanharSussurro();
    super.dispose();
  }

  void _recarregarLista() {
    setState(() {
      _lista = widget.api.listar()..ignore();
    });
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

  Widget _coluna(AsyncSnapshot<List<Sussurro>> resultado) {
    final textos = Textos.of(context);
    if (resultado.connectionState != ConnectionState.done) {
      return Text(textos.sussurrosCarregando, style: Tipos.apoio);
    }
    if (resultado.error case final erro?) {
      return Falha(erro: erro, tentarDeNovo: _recarregarLista);
    }
    final lista = resultado.requireData;
    if (lista.isEmpty) return Text(textos.sussurrosVazio, style: Tipos.apoio);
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
            child: Align(
              alignment: Alignment.topLeft,
              child: FutureBuilder<List<Sussurro>>(
                future: _lista,
                builder: (context, resultado) => _coluna(resultado),
              ),
            ),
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
          AvatarDeInicial(nome: sussurro.com),
          const SizedBox(width: Espacos.rodapeDoDialogo),
          Expanded(
            child: Text(sussurro.com, style: Tipos.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    ),
  );
}
