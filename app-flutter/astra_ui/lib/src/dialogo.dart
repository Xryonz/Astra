import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'botao.dart';
import 'tokens.dart';

const _larguraDoDialogo = 360.0;

Future<bool> pedirConfirmacao(
  BuildContext context, {
  required String titulo,
  required String texto,
  required String rotuloDeConfirmar,
}) {
  final resposta = Completer<bool>();
  late final OverlayEntry entrada;
  void responder(bool valor) {
    if (resposta.isCompleted) return;
    entrada
      ..remove()
      ..dispose();
    resposta.complete(valor);
  }

  entrada = OverlayEntry(
    builder: (_) =>
        _Dialogo(titulo: titulo, texto: texto, rotuloDeConfirmar: rotuloDeConfirmar, aoResponder: responder),
  );
  Overlay.of(context).insert(entrada);
  return resposta.future;
}

class _Dialogo extends StatelessWidget {
  const _Dialogo({
    required this.titulo,
    required this.texto,
    required this.rotuloDeConfirmar,
    required this.aoResponder,
  });

  final String titulo;
  final String texto;
  final String rotuloDeConfirmar;
  final ValueChanged<bool> aoResponder;

  KeyEventResult _aoTecla(FocusNode no, KeyEvent evento) {
    if (evento.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    if (evento is KeyDownEvent) aoResponder(false);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => FocusScope(
    autofocus: true,
    onKeyEvent: _aoTecla,
    child: Stack(
      children: [
        ModalBarrier(color: Cores.veu, onDismiss: () => aoResponder(false)),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(Espacos.margemDaJanela),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _larguraDoDialogo),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: titulo,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Cores.overlay,
                    borderRadius: Raios.padrao,
                    border: Border.all(color: Cores.borderDim, width: Medidas.bordaFina),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(Espacos.respiroDoDialogo),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(titulo, style: Tipos.tituloDoDialogo),
                        const SizedBox(height: Espacos.rodapeDoDialogo),
                        Text(texto, style: Tipos.corpo.copyWith(color: Cores.text2)),
                        const SizedBox(height: Espacos.respiroDoDialogo),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Botao(
                              texto: 'Cancelar',
                              aoToque: () => aoResponder(false),
                              variante: VarianteDeBotao.secundario,
                              autofoco: true,
                            ),
                            const SizedBox(width: Espacos.rodapeDoDialogo),
                            Botao(
                              texto: rotuloDeConfirmar,
                              aoToque: () => aoResponder(true),
                              variante: VarianteDeBotao.perigo,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
