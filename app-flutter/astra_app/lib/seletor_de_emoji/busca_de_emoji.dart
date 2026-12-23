import 'package:astra_app/seletor_de_emoji/apelidos_de_emoji.dart';
import 'package:astra_app/seletor_de_emoji/catalogo_de_emoji.dart';

final _indice = _montarIndice();

Map<String, String> _montarIndice() {
  final textos = <String, String>{};
  for (final categoria in CategoriaDeEmoji.values) {
    for (final (:emoji, :nome) in categoria.entradas) {
      textos.update(
        emoji,
        (atual) => '$atual ${categoria.palavras}',
        ifAbsent: () => '$nome ${categoria.palavras}',
      );
    }
  }
  for (final MapEntry(key: apelido, value: emojis) in apelidosDeEmoji.entries) {
    for (final emoji in emojis.split(' ')) {
      if (textos[emoji] case final atual?) textos[emoji] = '$atual $apelido';
    }
  }
  return textos;
}

List<String> buscarEmojis(String termo) {
  final procurado = termo.trim().toLowerCase();
  if (procurado.isEmpty) return const [];
  final comecam = <String>[];
  final contem = <String>[];
  for (final MapEntry(key: emoji, value: texto) in _indice.entries) {
    if (texto.split(' ').any((palavra) => palavra.startsWith(procurado))) {
      comecam.add(emoji);
    } else if (texto.contains(procurado)) {
      contem.add(emoji);
    }
  }
  return [...comecam, ...contem];
}
