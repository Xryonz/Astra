import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:flutter/foundation.dart';

const _paginasNoMaximo = 50;

class HistoricoDaConversa extends ChangeNotifier {
  HistoricoDaConversa(this._buscar);

  final Future<PaginaDeMensagens> Function(String cursor) _buscar;
  var _mensagens = <Mensagem>[];
  PaginaDeMensagens? _ultima;
  var _carregando = false;
  Future<bool>? _emCurso;
  Object? _erro;
  var _descartado = false;

  List<Mensagem> get mensagens => _mensagens;
  bool get carregando => _carregando;
  Object? get erro => _erro;

  Future<bool> carregar(PaginaDeMensagens inicial) async {
    final cursor = (_ultima ?? inicial).proxima;
    if (cursor == null || _carregando || _erro != null) return false;
    return _emCurso = _ler(cursor);
  }

  Future<bool> carregarAte(PaginaDeMensagens inicial, String mensagem) async {
    for (var pagina = 0; pagina < _paginasNoMaximo && !_tem(inicial, mensagem); pagina++) {
      if (_carregando) {
        await _emCurso;
      } else if (!await carregar(inicial)) {
        break;
      }
    }
    return _tem(inicial, mensagem);
  }

  bool _tem(PaginaDeMensagens inicial, String mensagem) =>
      [...inicial.mensagens, ..._mensagens].any((existente) => existente.id == mensagem);

  Future<bool> _ler(String cursor) async {
    _carregando = true;
    notifyListeners();
    final PaginaDeMensagens pagina;
    try {
      pagina = await _buscar(cursor);
    } catch (erro) {
      if (_descartado) return false;
      _erro = erro;
      _carregando = false;
      notifyListeners();
      return false;
    }
    if (_descartado) return false;
    _mensagens = [...pagina.mensagens, ..._mensagens];
    _ultima = pagina;
    _carregando = false;
    notifyListeners();
    return true;
  }

  void esquecerOErro() {
    _erro = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
