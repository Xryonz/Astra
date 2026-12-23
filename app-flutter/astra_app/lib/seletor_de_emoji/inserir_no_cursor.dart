import 'package:flutter/widgets.dart';

extension InserirNoCursor on TextEditingController {
  void inserir(String texto) {
    final selecao = value.selection;
    final inicio = selecao.isValid ? selecao.start : text.length;
    final fim = selecao.isValid ? selecao.end : text.length;
    value = value.copyWith(
      text: text.replaceRange(inicio, fim, texto),
      selection: TextSelection.collapsed(offset: inicio + texto.length),
      composing: TextRange.empty,
    );
  }
}
