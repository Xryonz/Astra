import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'botao.dart';
import 'tema.dart';
import 'tokens.dart';

const _larguraDoDialogo = 360.0;

Future<bool> pedirConfirmacao(
  BuildContext context, {
  required String titulo,
  required String texto,
  required String rotuloDeConfirmar,
  required String rotuloDeCancelar,
}) {
  final resposta = Completer<bool>();
  late final OverlayEntry entrada;
  var removida = false;
  void remover() {
    if (removida) return;
    removida = true;
    entrada
      ..remove()
      ..dispose();
  }

  void responder(bool valor) {
    if (!resposta.isCompleted) resposta.complete(valor);
  }

  entrada = OverlayEntry(
    builder: (_) => _Dialogo(
      titulo: titulo,
      texto: texto,
      rotuloDeConfirmar: rotuloDeConfirmar,
      rotuloDeCancelar: rotuloDeCancelar,
      aoResponder: responder,
      aoRemover: remover,
    ),
  );
  Overlay.of(context).insert(entrada);
  return resposta.future;
}

class _Dialogo extends StatefulWidget {
  const _Dialogo({
    required this.titulo,
    required this.texto,
    required this.rotuloDeConfirmar,
    required this.rotuloDeCancelar,
    required this.aoResponder,
    required this.aoRemover,
  });

  final String titulo;
  final String texto;
  final String rotuloDeConfirmar;
  final String rotuloDeCancelar;
  final ValueChanged<bool> aoResponder;
  final VoidCallback aoRemover;

  @override
  State<_Dialogo> createState() => _DialogoState();
}

class _DialogoState extends State<_Dialogo> {
  var _saindo = false;

  void _responder(bool valor) {
    if (MediaQuery.disableAnimationsOf(context)) {
      widget.aoRemover();
    } else {
      setState(() => _saindo = true);
    }
    widget.aoResponder(valor);
  }

  KeyEventResult _aoTecla(FocusNode no, KeyEvent evento) {
    if (evento.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    if (evento is KeyDownEvent) _responder(false);
    return KeyEventResult.handled;
  }

  Widget _conteudo(double avanco) {
    final double escala = _saindo
        ? 1
        : Medidas.escalaDaEntradaDoDialogo + (1 - Medidas.escalaDaEntradaDoDialogo) * avanco;
    return Opacity(
      opacity: avanco,
      child: Stack(
        children: [
          ModalBarrier(color: context.tema.veu, onDismiss: () => _responder(false)),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(Espacos.margemDaJanela),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _larguraDoDialogo),
                child: Transform.scale(
                  scale: escala,
                  child: Semantics(
                    scopesRoute: true,
                    namesRoute: true,
                    explicitChildNodes: true,
                    label: widget.titulo,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: context.tema.overlay,
                        borderRadius: Raios.painelDeDialogo,
                        boxShadow: Sombras.dialogo,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(Espacos.respiroDoDialogo),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(widget.titulo, style: context.tema.tituloDoDialogo),
                            const SizedBox(height: Espacos.rodapeDoDialogo),
                            Text(widget.texto, style: context.tema.corpo.copyWith(color: context.tema.text2)),
                            const SizedBox(height: Espacos.respiroDoDialogo),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Botao(
                                  texto: widget.rotuloDeCancelar,
                                  aoToque: () => _responder(false),
                                  variante: VarianteDeBotao.secundario,
                                  autofoco: true,
                                ),
                                const SizedBox(width: Espacos.rodapeDoDialogo),
                                Botao(
                                  texto: widget.rotuloDeConfirmar,
                                  aoToque: () => _responder(true),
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
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FocusScope(
    autofocus: true,
    onKeyEvent: _aoTecla,
    child: ExcludeSemantics(
      excluding: _saindo,
      child: MediaQuery.disableAnimationsOf(context)
          ? _conteudo(1)
          : TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: _saindo ? 0 : 1),
              duration: _saindo ? Duracoes.saidaDoDialogo : Duracoes.entradaDoDialogo,
              curve: Curvas.easeOutStd,
              onEnd: _saindo ? widget.aoRemover : null,
              builder: (_, avanco, _) => _conteudo(avanco),
            ),
    ),
  );
}
