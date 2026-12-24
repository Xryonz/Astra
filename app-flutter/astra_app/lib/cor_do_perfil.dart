import 'dart:ui' show Color;

const _opaco = 0xFF000000;
final _seisDigitos = RegExp(r'^[0-9a-fA-F]{6}$');

String? hexDoPerfil(String? texto) {
  final aparado = (texto ?? '').trim();
  final digitos = aparado.startsWith('#') ? aparado.substring(1) : aparado;
  return _seisDigitos.hasMatch(digitos) ? '#${digitos.toLowerCase()}' : null;
}

Color? corDoPerfil(String? texto) => switch (hexDoPerfil(texto)) {
  final hex? => Color(_opaco | int.parse(hex.substring(1), radix: 16)),
  null => null,
};
