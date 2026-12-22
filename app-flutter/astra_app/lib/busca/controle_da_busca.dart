import 'dart:async';

import 'package:astra_app/src/rust/api/busca.dart' show ResultadoDeBusca;
import 'package:astra_ui/astra_ui.dart' show Duracoes;
import 'package:flutter/foundation.dart';

const termoMinimoDaBusca = 2;
const termoMaximoDaBusca = 100;

enum EtapaDaBusca { ociosa, longa, buscando, achados, vazia, falha }

class ControleDaBusca extends ChangeNotifier {
  ControleDaBusca(this._buscar);

  final Future<List<ResultadoDeBusca>> Function({required String termo}) _buscar;
  Timer? _espera;
  var _geracao = 0;
  var _etapa = EtapaDaBusca.ociosa;
  var _achados = const <ResultadoDeBusca>[];
  var _termo = '';
  Object? _erro;

  EtapaDaBusca get etapa => _etapa;
  List<ResultadoDeBusca> get achados => _achados;
  String get termo => _termo;
  Object? get erro => _erro;

  void mudar(String texto) {
    final termo = texto.trim();
    _espera?.cancel();
    final geracao = ++_geracao;
    if (termo.length < termoMinimoDaBusca || termo.length > termoMaximoDaBusca) {
      _etapa = termo.length < termoMinimoDaBusca ? EtapaDaBusca.ociosa : EtapaDaBusca.longa;
      _achados = const [];
    } else {
      _etapa = EtapaDaBusca.buscando;
      _espera = Timer(Duracoes.esperaDaBusca, () => unawaited(_executar(termo, geracao)));
    }
    notifyListeners();
  }

  Future<void> _executar(String termo, int geracao) async {
    try {
      final achados = await _buscar(termo: termo);
      if (geracao != _geracao) return;
      _termo = termo;
      _achados = achados;
      _etapa = achados.isEmpty ? EtapaDaBusca.vazia : EtapaDaBusca.achados;
    } catch (erro) {
      if (geracao != _geracao) return;
      _erro = erro;
      _achados = const [];
      _etapa = EtapaDaBusca.falha;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _geracao++;
    _espera?.cancel();
    super.dispose();
  }
}
