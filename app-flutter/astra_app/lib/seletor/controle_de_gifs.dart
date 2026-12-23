import 'dart:async';

import 'package:astra_app/src/rust/api/gifs.dart' show Gif, PaginaDeGifs;
import 'package:astra_ui/astra_ui.dart' show Duracoes;
import 'package:flutter/foundation.dart';

const termoMaximoDosGifs = 100;

enum EtapaDosGifs { carregando, prontos, vazios, falha }

class ControleDeGifs extends ChangeNotifier {
  ControleDeGifs(this._listar) {
    unawaited(_carregar('', _geracao));
  }

  final Future<PaginaDeGifs> Function({String? termo, String? posicao}) _listar;
  Timer? _espera;
  var _geracao = 0;
  var _etapa = EtapaDosGifs.carregando;
  var _gifs = const <Gif>[];
  var _pedido = '';
  var _termo = '';
  String? _proxima;
  var _buscandoMais = false;
  var _falhouMais = false;
  Object? _erro;

  EtapaDosGifs get etapa => _etapa;
  List<Gif> get gifs => _gifs;
  String get termo => _termo;
  bool get temMais => _proxima != null;
  bool get buscandoMais => _buscandoMais;
  bool get falhouMais => _falhouMais;
  Object? get erro => _erro;

  void mudar(String texto) {
    final termo = texto.trim();
    if (termo == _pedido || termo.length > termoMaximoDosGifs) return;
    _pedido = termo;
    _recomecar(espera: Duracoes.esperaDaBusca);
  }

  void recarregar() => _recomecar();

  void _recomecar({Duration? espera}) {
    _espera?.cancel();
    final geracao = ++_geracao;
    final termo = _pedido;
    _etapa = EtapaDosGifs.carregando;
    _buscandoMais = false;
    _falhouMais = false;
    if (espera == null) {
      unawaited(_carregar(termo, geracao));
    } else {
      _espera = Timer(espera, () => unawaited(_carregar(termo, geracao)));
    }
    notifyListeners();
  }

  Future<void> _carregar(String termo, int geracao) async {
    try {
      final pagina = await _listar(termo: termo.isEmpty ? null : termo);
      if (geracao != _geracao) return;
      _gifs = pagina.gifs;
      _proxima = pagina.gifs.isEmpty ? null : pagina.proxima;
      _termo = termo;
      _etapa = pagina.gifs.isEmpty ? EtapaDosGifs.vazios : EtapaDosGifs.prontos;
    } catch (erro) {
      if (geracao != _geracao) return;
      _erro = erro;
      _gifs = const [];
      _proxima = null;
      _etapa = EtapaDosGifs.falha;
    }
    notifyListeners();
  }

  Future<void> mais() async {
    final posicao = _proxima;
    if (posicao == null || _buscandoMais || _etapa != EtapaDosGifs.prontos) return;
    final geracao = _geracao;
    _buscandoMais = true;
    _falhouMais = false;
    notifyListeners();
    try {
      final pagina = await _listar(termo: _termo.isEmpty ? null : _termo, posicao: posicao);
      if (geracao != _geracao) return;
      final vistos = {for (final gif in _gifs) gif.id};
      _gifs = [
        ..._gifs,
        for (final gif in pagina.gifs)
          if (vistos.add(gif.id)) gif,
      ];
      _proxima = pagina.gifs.isEmpty ? null : pagina.proxima;
    } catch (erro) {
      if (geracao != _geracao) return;
      _erro = erro;
      _falhouMais = true;
    }
    _buscandoMais = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _geracao++;
    _espera?.cancel();
    super.dispose();
  }
}
