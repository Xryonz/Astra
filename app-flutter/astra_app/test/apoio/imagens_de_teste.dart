import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class ImagemDeTeste extends ImageProvider<ImagemDeTeste> {
  const ImagemDeTeste(this.url, this.imagem);

  final String url;
  final ui.Image imagem;

  @override
  Future<ImagemDeTeste> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ImagemDeTeste key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: imagem.clone())));

  @override
  bool operator ==(Object other) => other is ImagemDeTeste && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

class ImagensDeTeste {
  ImagensDeTeste(this.imagem);

  final ui.Image imagem;
  final pedidos = <String>[];

  ImageProvider fabrica(String url) {
    pedidos.add(url);
    return ImagemDeTeste(url, imagem);
  }
}

Future<ImagensDeTeste> prepararImagens(WidgetTester tester) async {
  imageCache.clear();
  addTearDown(imageCache.clear);
  return (await tester.runAsync(() async => ImagensDeTeste(await createTestImage(width: 4, height: 3))))!;
}
