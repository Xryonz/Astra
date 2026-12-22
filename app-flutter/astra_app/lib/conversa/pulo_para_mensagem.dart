import 'dart:async';
import 'dart:math';

import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _passosNoMaximo = 400;

class PedidoDePulo {
  const PedidoDePulo(this.mensagem);

  final String mensagem;
}

class PuloParaMensagem extends ChangeNotifier {
  PuloParaMensagem(this._rolagem);

  final ScrollController _rolagem;
  String? _destacada;
  Timer? _fimDoDestaque;
  var _geracao = 0;

  String? get destacada => _destacada;

  Future<void> ir(String id, {required bool semMovimento}) async {
    final geracao = ++_geracao;
    if (!await _aproximar(id, geracao)) return;
    await _centralizar(id, semMovimento: semMovimento);
    if (geracao != _geracao) return;
    _fimDoDestaque?.cancel();
    _destacada = id;
    notifyListeners();
    _fimDoDestaque = Timer(Duracoes.destaqueDaMensagem, () {
      _destacada = null;
      notifyListeners();
    });
  }

  Future<void> _centralizar(String id, {required bool semMovimento}) {
    final alvo = _contextoDe(id);
    if (alvo == null) return Future.value();
    return Scrollable.ensureVisible(
      alvo,
      alignment: 0.5,
      duration: semMovimento ? Duration.zero : Duracoes.rolagemAteAMensagem,
      curve: Curvas.easeOutStd,
    );
  }

  Future<bool> _aproximar(String id, int geracao) async {
    if (!_rolagem.hasClients) return false;
    final inicio = _rolagem.position.pixels;
    for (var passo = 0; passo < _passosNoMaximo; passo++) {
      if (geracao != _geracao || !_rolagem.hasClients) return false;
      if (_contextoDe(id) != null) return true;
      final posicao = _rolagem.position;
      if (posicao.pixels >= posicao.maxScrollExtent) break;
      posicao.jumpTo(min(posicao.pixels + posicao.viewportDimension, posicao.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
    }
    if (geracao == _geracao && _rolagem.hasClients) _rolagem.jumpTo(inicio);
    return false;
  }

  BuildContext? _contextoDe(String id) {
    final chave = ValueKey(id);
    BuildContext? achado;
    void visitar(Element elemento) {
      if (achado != null) return;
      if (elemento.widget.key == chave) {
        achado = elemento;
        return;
      }
      elemento.visitChildren(visitar);
    }

    _rolagem.position.context.storageContext.visitChildElements(visitar);
    return achado;
  }

  @override
  void dispose() {
    _geracao++;
    _fimDoDestaque?.cancel();
    super.dispose();
  }
}
