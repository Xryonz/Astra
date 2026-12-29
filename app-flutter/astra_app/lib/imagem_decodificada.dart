import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/painting.dart';

class ImagemDecodificada extends ImageProvider<ImagemDecodificada> {
  const ImagemDecodificada(this.imagem);

  final ui.Image imagem;

  @override
  Future<ImagemDecodificada> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ImagemDecodificada key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: imagem.clone())));
}
