import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

typedef QuadroDoRecorte = ({int x, int y, int lado});

const zoomMinimoDoRecorte = 1.0;
const zoomMaximoDoRecorte = 4.0;
const passoDoZoomDoRecorte = 0.25;

class ControleDoRecorte extends ChangeNotifier {
  ControleDoRecorte({required this.imagem})
    : assert(imagem.width >= 1 && imagem.height >= 1),
      _centro = Offset(imagem.width / 2, imagem.height / 2);

  final Size imagem;
  var _zoom = zoomMinimoDoRecorte;
  Offset _centro;

  double get zoom => _zoom;
  Offset get centro => _centro;
  double get ladoVisivel => math.min(imagem.width, imagem.height) / _zoom;
  bool get podeAproximar => _zoom < zoomMaximoDoRecorte;
  bool get podeAfastar => _zoom > zoomMinimoDoRecorte;

  QuadroDoRecorte get quadro {
    final menorLado = math.min(imagem.width, imagem.height).toInt();
    final lado = ladoVisivel.round().clamp(1, menorLado);
    final x = (_centro.dx - ladoVisivel / 2).round().clamp(0, imagem.width.toInt() - lado);
    final y = (_centro.dy - ladoVisivel / 2).round().clamp(0, imagem.height.toInt() - lado);
    return (x: x, y: y, lado: lado);
  }

  void definirZoom(double valor) {
    final novo = valor.clamp(zoomMinimoDoRecorte, zoomMaximoDoRecorte);
    if (novo == _zoom) return;
    _zoom = novo;
    _centro = _dentroDaImagem(_centro);
    notifyListeners();
  }

  void aproximar() => definirZoom(_zoom + passoDoZoomDoRecorte);

  void afastar() => definirZoom(_zoom - passoDoZoomDoRecorte);

  void mover(Offset emPixelsDaImagem) {
    final novo = _dentroDaImagem(_centro + emPixelsDaImagem);
    if (novo == _centro) return;
    _centro = novo;
    notifyListeners();
  }

  Offset _dentroDaImagem(Offset centro) {
    final meio = ladoVisivel / 2;
    return Offset(centro.dx.clamp(meio, imagem.width - meio), centro.dy.clamp(meio, imagem.height - meio));
  }
}
