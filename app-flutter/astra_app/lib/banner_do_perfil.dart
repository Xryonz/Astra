import 'dart:math' as math;

import 'package:astra_app/src/rust/api/banner_do_perfil.dart' as nucleo;
import 'package:astra_app/src/rust/api/banner_do_perfil.dart' show BannerDoPerfil;
import 'package:astra_ui/astra_ui.dart' show Medidas;
import 'package:flutter/painting.dart' show Size;

const passoDoBanner = 10;
const zoomMinimoDoBanner = 50;
const zoomMaximoDoBanner = 300;
const posicaoMinimaDoBanner = 0;
const posicaoMaximaDoBanner = 100;
const zoomSemAmpliar = 100;
const posicaoCentral = 50;

typedef AjusteDoBanner = ({int escala, int posicaoY});

AjusteDoBanner ajusteQueCobre(Size imagem) {
  final faixa = Medidas.larguraDoBannerNoCartao / Medidas.faixaDoPerfil;
  final proporcao = imagem.width / imagem.height;
  final cobertura = math.max(faixa / proporcao, proporcao / faixa);
  return (escala: (cobertura * 100).round().clamp(zoomSemAmpliar, zoomMaximoDoBanner), posicaoY: posicaoCentral);
}

class AcoesDoBanner {
  const AcoesDoBanner({
    this.enviar = nucleo.enviarBannerDoPerfil,
    this.ajustar = nucleo.ajustarBannerDoPerfil,
    this.remover = nucleo.removerBannerDoPerfil,
  });

  final Future<BannerDoPerfil> Function({required String caminho, required int escala, required int posicaoY}) enviar;
  final Future<BannerDoPerfil> Function({required int escala, required int posicaoY}) ajustar;
  final Future<void> Function() remover;
}
