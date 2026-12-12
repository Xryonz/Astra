import 'package:flutter/widgets.dart';

import 'tokens.dart';

enum Presenca {
  online('online'),
  ausente('ausente'),
  naoPerturbe('não perturbe'),
  offline('offline');

  const Presenca(this.rotulo);

  final String rotulo;
}

const _recuoDaMordida = 0.35;
const _raioDaMordida = 0.9;
const _larguraDoTraco = 0.7;
const _alturaDoTraco = 0.3;
const _espessuraDoAnel = 0.3;

class SinalDePresenca extends StatelessWidget {
  const SinalDePresenca({super.key, required this.presenca});

  final Presenca presenca;

  @override
  Widget build(BuildContext context) => Semantics(
    label: presenca.rotulo,
    child: CustomPaint(size: const Size.square(Medidas.sinalDePresenca), painter: _Pintor(presenca)),
  );
}

class _Pintor extends CustomPainter {
  const _Pintor(this.presenca);

  final Presenca presenca;

  @override
  void paint(Canvas canvas, Size size) {
    final centro = size.center(Offset.zero);
    final raio = size.shortestSide / 2;
    final disco = Path()..addOval(Rect.fromCircle(center: centro, radius: raio));
    switch (presenca) {
      case Presenca.online:
        canvas.drawPath(disco, Paint()..color = Cores.success);
      case Presenca.ausente:
        final mordida = Path()
          ..addOval(
            Rect.fromCircle(
              center: centro + Offset(raio * _recuoDaMordida, -raio * _recuoDaMordida),
              radius: raio * _raioDaMordida,
            ),
          );
        canvas.drawPath(Path.combine(PathOperation.difference, disco, mordida), Paint()..color = Cores.warning);
      case Presenca.naoPerturbe:
        final traco = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: centro, width: raio * 2 * _larguraDoTraco, height: raio * 2 * _alturaDoTraco),
              Radius.circular(raio * _alturaDoTraco),
            ),
          );
        canvas.drawPath(Path.combine(PathOperation.difference, disco, traco), Paint()..color = Cores.danger);
      case Presenca.offline:
        final espessura = raio * 2 * _espessuraDoAnel;
        canvas.drawCircle(
          centro,
          raio - espessura / 2,
          Paint()
            ..color = Cores.text3
            ..style = PaintingStyle.stroke
            ..strokeWidth = espessura,
        );
    }
  }

  @override
  bool shouldRepaint(_Pintor antigo) => antigo.presenca != presenca;
}
