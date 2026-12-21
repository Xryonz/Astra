import 'dart:async';

import 'package:astra_app/src/rust/api/ao_vivo.dart' show PresencaAoVivo, TipoDePresenca;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros, Membro;
import 'package:astra_app/src/rust/api/voz_ao_vivo.dart' show PresencaDeVoz;
import 'package:astra_app/voz.dart';
import 'package:flutter/foundation.dart';

class PessoaNaSala {
  const PessoaNaSala({required this.id, required this.nome, this.avatar});

  final String id;
  final String? nome;
  final String? avatar;
}

int _porNome(PessoaNaSala a, PessoaNaSala b) {
  final (nomeA, nomeB) = (a.nome, b.nome);
  if (nomeA == null || nomeB == null) {
    return nomeA == nomeB ? a.id.compareTo(b.id) : (nomeA == null ? 1 : -1);
  }
  final comparado = nomeA.toLowerCase().compareTo(nomeB.toLowerCase());
  return comparado != 0 ? comparado : a.id.compareTo(b.id);
}

class PessoasNasSalas extends ChangeNotifier {
  PessoasNasSalas({required Voz voz, required Stream<PresencaAoVivo> presencas}) : _voz = voz {
    _assinaturas = [
      voz.iniciarPresenca().listen(_aoAviso),
      presencas.where((aviso) => aviso.tipo == TipoDePresenca.reconectou).listen((_) => unawaited(_ler())),
    ];
  }

  final Voz _voz;
  late final List<StreamSubscription<Object>> _assinaturas;
  final _durante = <PresencaDeVoz>[];
  var _canais = const <String>[];
  Future<List<GrupoDeMembros>> Function()? _membros;
  var _salas = <String, Set<String>>{};
  var _conhecidos = <String, Membro>{};
  var _leitura = 0;
  int? _nomesDaLeitura;
  var _lendo = false;

  List<PessoaNaSala> de(String canal) => [
    for (final id in _salas[canal] ?? const <String>{})
      PessoaNaSala(id: id, nome: _conhecidos[id]?.nome, avatar: _conhecidos[id]?.avatar),
  ]..sort(_porNome);

  void observar({required List<String> canais, required Future<List<GrupoDeMembros>> Function() membros}) {
    _canais = canais;
    _membros = membros;
    _salas = {};
    _conhecidos = {};
    unawaited(_ler());
  }

  Future<void> _ler() async {
    if (_canais.isEmpty || _membros == null) {
      _leitura++;
      _lendo = false;
      _durante.clear();
      return;
    }
    final leitura = ++_leitura;
    _lendo = true;
    _durante.clear();
    try {
      final salas = await _voz.lerPresenca(canais: _canais);
      if (leitura != _leitura) return;
      _salas = {for (final sala in salas) sala.canal: sala.pessoas.toSet()};
      for (final aviso in _durante) {
        _aplicar(aviso);
      }
      _lendo = false;
      _durante.clear();
      if (_faltaNome()) await _completarNomes();
    } on Object {
      if (leitura != _leitura) return;
    } finally {
      if (leitura == _leitura) {
        _lendo = false;
        _durante.clear();
        notifyListeners();
      }
    }
  }

  bool _faltaNome() => _salas.values.any((sala) => sala.any((id) => !_conhecidos.containsKey(id)));

  Future<void> _completarNomes() async {
    final carregar = _membros;
    final leitura = _leitura;
    if (carregar == null || _nomesDaLeitura == leitura) return;
    _nomesDaLeitura = leitura;
    try {
      final grupos = await carregar();
      if (leitura != _leitura) return;
      _conhecidos = {
        for (final grupo in grupos)
          for (final membro in grupo.membros) membro.id: membro,
      };
      notifyListeners();
    } on Object {
      return;
    } finally {
      if (_nomesDaLeitura == leitura) _nomesDaLeitura = null;
    }
  }

  void _aoAviso(PresencaDeVoz aviso) {
    if (!_canais.contains(aviso.canal)) return;
    if (_lendo) _durante.add(aviso);
    if (_aplicar(aviso)) notifyListeners();
    if (aviso.entrou && !_lendo && !_conhecidos.containsKey(aviso.pessoa)) unawaited(_completarNomes());
  }

  bool _aplicar(PresencaDeVoz aviso) {
    final sala = _salas.putIfAbsent(aviso.canal, () => {});
    return aviso.entrou ? sala.add(aviso.pessoa) : sala.remove(aviso.pessoa);
  }

  @override
  void dispose() {
    _leitura++;
    for (final assinatura in _assinaturas) {
      unawaited(assinatura.cancel());
    }
    super.dispose();
  }
}
