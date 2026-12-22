import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:astra_app/src/rust/api/foto_de_perfil.dart' as nucleo;
import 'package:astra_app/src/rust/api/foto_de_perfil.dart' show ErroDaFoto, RecorteNaVista;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/painting.dart' show Size;

const ladoMaximoDaPrevia = 1024;

const _extensoesDeImagem = ['jpg', 'jpeg', 'png', 'gif', 'webp'];

class PreviaDaFoto {
  const PreviaDaFoto({required this.imagem, required this.tamanho});

  final ui.Image imagem;
  final Size tamanho;

  void liberar() => imagem.dispose();
}

Future<String?> escolherImagem(String rotuloDoFiltro) async {
  final arquivo = await openFile(
    acceptedTypeGroups: [XTypeGroup(label: rotuloDoFiltro, extensions: _extensoesDeImagem)],
  );
  return arquivo?.path;
}

Future<PreviaDaFoto> decodificarPrevia(String caminho) async {
  final bytes = await File(caminho).readAsBytes();
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descritor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final (largura, altura) = (descritor.width, descritor.height);
      final codec = await descritor.instantiateCodec(
        targetWidth: largura >= altura ? math.min(largura, ladoMaximoDaPrevia) : null,
        targetHeight: largura < altura ? math.min(altura, ladoMaximoDaPrevia) : null,
      );
      try {
        final quadro = await codec.getNextFrame();
        return PreviaDaFoto(imagem: quadro.image, tamanho: Size(largura.toDouble(), altura.toDouble()));
      } finally {
        codec.dispose();
      }
    } finally {
      descritor.dispose();
    }
  } on Object {
    throw ErroDaFoto.imagemRecusada;
  } finally {
    buffer.dispose();
  }
}

class FotoDoPerfil {
  const FotoDoPerfil({
    this.escolher = escolherImagem,
    this.conferir = nucleo.conferirFotoDePerfil,
    this.previa = decodificarPrevia,
    this.enviar = nucleo.enviarFotoDePerfil,
    this.remover = nucleo.removerFotoDePerfil,
  });

  final Future<String?> Function(String rotuloDoFiltro) escolher;
  final Future<void> Function({required String caminho}) conferir;
  final Future<PreviaDaFoto> Function(String caminho) previa;
  final Future<String> Function({required String caminho, required RecorteNaVista vista}) enviar;
  final Future<void> Function() remover;
}
