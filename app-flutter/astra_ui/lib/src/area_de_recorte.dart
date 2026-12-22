import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'recorte.dart';
import 'tema.dart';
import 'tokens.dart';

final _teclas = <ShortcutActivator, Intent>{
  const SingleActivator(LogicalKeyboardKey.arrowLeft): const _Mover(-1, 0),
  const SingleActivator(LogicalKeyboardKey.arrowRight): const _Mover(1, 0),
  const SingleActivator(LogicalKeyboardKey.arrowUp): const _Mover(0, -1),
  const SingleActivator(LogicalKeyboardKey.arrowDown): const _Mover(0, 1),
  const SingleActivator(LogicalKeyboardKey.equal): const _Aproximar(true),
  const SingleActivator(LogicalKeyboardKey.add): const _Aproximar(true),
  const SingleActivator(LogicalKeyboardKey.numpadAdd): const _Aproximar(true),
  const SingleActivator(LogicalKeyboardKey.minus): const _Aproximar(false),
  const SingleActivator(LogicalKeyboardKey.numpadSubtract): const _Aproximar(false),
};

class _Mover extends Intent {
  const _Mover(this.horizontal, this.vertical);

  final int horizontal;
  final int vertical;
}

class _Aproximar extends Intent {
  const _Aproximar(this.aproximar);

  final bool aproximar;
}

String _valorDoZoom(double zoom) => '${(zoom * 100).round()}%';

class AreaDeRecorte extends StatefulWidget {
  const AreaDeRecorte({
    super.key,
    required this.controle,
    required this.preview,
    required this.rotulo,
    this.autofoco = false,
  });

  final ControleDoRecorte controle;
  final ui.Image preview;
  final String rotulo;
  final bool autofoco;

  @override
  State<AreaDeRecorte> createState() => _AreaDeRecorteState();
}

class _AreaDeRecorteState extends State<AreaDeRecorte> {
  final _no = FocusNode();
  var _foco = false;

  ControleDoRecorte get _controle => widget.controle;

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  void _aoRolar(PointerSignalEvent evento) {
    if (evento is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(evento, (_) {
      _controle.definirZoom(_controle.zoom - evento.scrollDelta.dy / Medidas.rolagemPorZoomInteiro);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controle,
    builder: (context, _) => LayoutBuilder(
      builder: (context, caixa) {
        final lado = caixa.maxWidth;
        final escala = lado / _controle.ladoVisivel;
        final canto = _controle.centro - Offset(_controle.ladoVisivel / 2, _controle.ladoVisivel / 2);
        return Semantics(
          container: true,
          label: widget.rotulo,
          value: _valorDoZoom(_controle.zoom),
          increasedValue: _valorDoZoom(_controle.zoom + passoDoZoomDoRecorte),
          decreasedValue: _valorDoZoom(_controle.zoom - passoDoZoomDoRecorte),
          onIncrease: _controle.podeAproximar ? _controle.aproximar : null,
          onDecrease: _controle.podeAfastar ? _controle.afastar : null,
          child: FocusableActionDetector(
            focusNode: _no,
            autofocus: widget.autofoco,
            mouseCursor: SystemMouseCursors.grab,
            onShowFocusHighlight: (valor) => setState(() => _foco = valor),
            shortcuts: _teclas,
            actions: {
              _Mover: CallbackAction<_Mover>(
                onInvoke: (intencao) => _controle.mover(
                  Offset(intencao.horizontal.toDouble(), intencao.vertical.toDouble()) *
                      (Medidas.passoDoTecladoNoRecorte / escala),
                ),
              ),
              _Aproximar: CallbackAction<_Aproximar>(
                onInvoke: (intencao) => intencao.aproximar ? _controle.aproximar() : _controle.afastar(),
              ),
            },
            child: Listener(
              onPointerSignal: _aoRolar,
              child: GestureDetector(
                onPanDown: (_) => _no.requestFocus(),
                onPanUpdate: (arrasto) => _controle.mover(-arrasto.delta / escala),
                child: SizedBox.square(
                  dimension: lado,
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: Raios.painelDeMenu,
                      border: _foco ? Border.all(color: context.tema.accent, width: Medidas.anelDeFoco) : null,
                    ),
                    child: ClipRRect(
                      borderRadius: Raios.painelDeMenu,
                      child: Stack(
                        children: [
                          Positioned(
                            left: -canto.dx * escala,
                            top: -canto.dy * escala,
                            width: _controle.imagem.width * escala,
                            height: _controle.imagem.height * escala,
                            child: RawImage(
                              image: widget.preview,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.medium,
                            ),
                          ),
                          Positioned.fill(child: CustomPaint(painter: _ForaDoCirculo(context.tema.veu))),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _ForaDoCirculo extends CustomPainter {
  const _ForaDoCirculo(this.cor);

  final Color cor;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final fora = Path.combine(PathOperation.difference, Path()..addRect(area), Path()..addOval(area));
    canvas.drawPath(fora, Paint()..color = cor);
  }

  @override
  bool shouldRepaint(_ForaDoCirculo antigo) => antigo.cor != cor;
}
