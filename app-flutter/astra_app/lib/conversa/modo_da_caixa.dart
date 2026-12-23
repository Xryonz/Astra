import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;
import 'package:flutter/widgets.dart';

class ModoDaCaixa extends ChangeNotifier {
  ModoDaCaixa(this._texto, this._limparErro);

  final TextEditingController _texto;
  final VoidCallback _limparErro;
  Mensagem? _editando;
  Mensagem? _respondendo;
  var _rascunhoSalvo = '';

  Mensagem? get editando => _editando;
  Mensagem? get respondendo => _respondendo;
  String get rascunho => _editando == null ? _texto.text : _rascunhoSalvo;

  VoidCallback? get aoCancelar => switch ((_editando, _respondendo)) {
    (Mensagem(), _) => cancelarEdicao,
    (_, Mensagem()) => cancelarResposta,
    _ => null,
  };

  void escrever(String conteudo) => _texto.value = TextEditingValue(
    text: conteudo,
    selection: TextSelection.collapsed(offset: conteudo.length),
  );

  void responder(Mensagem mensagem) {
    if (_editando != null) cancelarEdicao();
    _respondendo = mensagem;
    _limparErro();
    notifyListeners();
  }

  void editar(Mensagem mensagem, String conteudo) {
    if (_editando == null) _rascunhoSalvo = _texto.text;
    _editando = mensagem;
    _respondendo = null;
    _limparErro();
    notifyListeners();
    escrever(conteudo);
  }

  void cancelarEdicao() {
    _editando = null;
    _limparErro();
    notifyListeners();
    escrever(_rascunhoSalvo);
  }

  void cancelarResposta() {
    _respondendo = null;
    notifyListeners();
  }

  void terminarEdicao(String id) {
    if (_editando?.id != id) return;
    _editando = null;
    notifyListeners();
    escrever(_rascunhoSalvo);
  }

  void apagou(String id) {
    final editandoEssa = _editando?.id == id;
    if (editandoEssa) _editando = null;
    if (_respondendo?.id == id) _respondendo = null;
    notifyListeners();
    if (editandoEssa) escrever(_rascunhoSalvo);
  }
}
