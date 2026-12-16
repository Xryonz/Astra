import 'package:astra_app/api_de_anexos.dart';
import 'package:astra_app/src/rust/api/envio_de_anexos.dart' show EventoDoEnvio, MotivoDaFalha;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;
import 'package:flutter/foundation.dart';

class FalhaNoEnvioDeAnexo implements Exception {
  const FalhaNoEnvioDeAnexo(this.motivo, this.nome);

  final MotivoDaFalha motivo;
  final String nome;
}

class AnexosAEnviar extends ChangeNotifier {
  AnexosAEnviar(this._envio);

  final EnvioDeAnexos _envio;
  var _arquivos = <ArquivoEscolhido>[];
  var _porcentagens = <int>[];
  var _enviando = false;
  var _descartado = false;

  List<ArquivoEscolhido> get arquivos => _arquivos;
  bool get vazio => _arquivos.isEmpty;
  bool get enviando => _enviando;

  int porcentagem(int indice) => indice < _porcentagens.length ? _porcentagens[indice] : 0;

  Future<void> escolher() async {
    final escolhidos = await _envio.selecionar();
    if (_descartado) return;
    final novos = [
      for (final novo in escolhidos)
        if (_arquivos.every((atual) => atual.caminho != novo.caminho)) novo,
    ];
    if (novos.isEmpty) return;
    _arquivos = [..._arquivos, ...novos];
    notifyListeners();
  }

  void remover(int indice) {
    if (_enviando || indice < 0 || indice >= _arquivos.length) return;
    _arquivos = [..._arquivos]..removeAt(indice);
    notifyListeners();
  }

  Future<Mensagem> enviar(String texto, String? respondeA) async {
    _enviando = true;
    _porcentagens = List.filled(_arquivos.length, 0);
    notifyListeners();
    try {
      final eventos = _envio.enviar(texto, respondeA, [for (final arquivo in _arquivos) arquivo.caminho]);
      await for (final evento in eventos) {
        if (evento.falha case final motivo?) throw FalhaNoEnvioDeAnexo(motivo, _nomeEm(evento.indice));
        if (evento.enviada case final mensagem?) {
          _arquivos = [];
          return mensagem;
        }
        _acompanhar(evento);
      }
      throw const FalhaNoEnvioDeAnexo(MotivoDaFalha.servidor, '');
    } finally {
      _enviando = false;
      if (!_descartado) notifyListeners();
    }
  }

  String _nomeEm(int indice) => indice < _arquivos.length ? _arquivos[indice].nome : '';

  void _acompanhar(EventoDoEnvio evento) {
    final indice = evento.indice;
    if (indice >= _porcentagens.length) return;
    final total = evento.total.toInt();
    final feito = total == 0 ? 0 : evento.enviados.toInt() * 100 ~/ total;
    for (var anterior = 0; anterior < indice; anterior++) {
      _porcentagens[anterior] = 100;
    }
    _porcentagens[indice] = feito.clamp(0, 100);
    if (!_descartado) notifyListeners();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
