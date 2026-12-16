import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho) => Directionality(
  textDirection: TextDirection.ltr,
  child: Align(alignment: Alignment.topLeft, child: filho),
);

RenderObject pintura(WidgetTester tester) =>
    tester.renderObject(find.descendant(of: find.byType(SinalDePresenca), matching: find.byType(CustomPaint)));

PaintPattern caminhoComCor(Color cor, {List<Offset> dentro = const [], List<Offset> fora = const []}) =>
    paints..something((metodo, argumentos) {
      if (metodo != #drawPath) return false;
      final caminho = argumentos[0] as Path;
      final tinta = argumentos[1] as Paint;
      return tinta.color.toARGB32() == cor.toARGB32() &&
          dentro.every(caminho.contains) &&
          fora.every((ponto) => !caminho.contains(ponto));
    });

const centro = Offset(5, 5);
const baixoAEsquerda = Offset(2, 7.5);
const cimaADireita = Offset(7.5, 2.5);
const topo = Offset(5, 1);

void main() {
  testWidgets('o sinal mede 10 dp por 10 dp', (tester) async {
    await tester.pumpWidget(app(const SinalDePresenca(presenca: Presenca.online, rotulo: 'online')));

    expect(tester.getSize(find.byType(SinalDePresenca)), const Size.square(10));
  });

  for (final presenca in Presenca.values) {
    testWidgets('${presenca.name} se apresenta ao leitor de tela com o rótulo recebido', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app(SinalDePresenca(presenca: presenca, rotulo: 'rótulo de ${presenca.name}')));

      expect(find.bySemanticsLabel('rótulo de ${presenca.name}'), findsOneWidget);
      semantica.dispose();
    });
  }

  testWidgets('online é um disco verde inteiro', (tester) async {
    await tester.pumpWidget(app(const SinalDePresenca(presenca: Presenca.online, rotulo: 'online')));

    expect(pintura(tester), caminhoComCor(Cores.success, dentro: [centro, baixoAEsquerda, cimaADireita, topo]));
  });

  testWidgets('ausente é uma lua amarela: o disco perde o canto de cima à direita', (tester) async {
    await tester.pumpWidget(app(const SinalDePresenca(presenca: Presenca.ausente, rotulo: 'ausente')));

    expect(pintura(tester), caminhoComCor(Cores.warning, dentro: [baixoAEsquerda], fora: [cimaADireita, centro]));
  });

  testWidgets('não perturbe é um disco vermelho com um traço vazado no meio', (tester) async {
    await tester.pumpWidget(app(const SinalDePresenca(presenca: Presenca.naoPerturbe, rotulo: 'não perturbe')));

    expect(pintura(tester), caminhoComCor(Cores.danger, dentro: [topo, baixoAEsquerda], fora: [centro]));
  });

  testWidgets('offline é um anel cinza, de contorno, sem preenchimento', (tester) async {
    await tester.pumpWidget(app(const SinalDePresenca(presenca: Presenca.offline, rotulo: 'offline')));

    expect(pintura(tester), paints..circle(color: Cores.text3, style: PaintingStyle.stroke));
    expect(pintura(tester), isNot(paints..path()));
  });

  testWidgets('offline pinta o anel com o texto do tema e pede repintura quando o tema muda', (tester) async {
    const sinal = SinalDePresenca(presenca: Presenca.offline, rotulo: 'offline');
    CustomPainter pintor() => tester
        .widget<CustomPaint>(find.descendant(of: find.byType(SinalDePresenca), matching: find.byType(CustomPaint)))
        .painter!;

    await tester.pumpWidget(app(const TemaDoAstra(tema: Tema.fabrica, child: sinal)));
    final antes = pintor();
    expect(pintura(tester), paints..circle(color: Cores.text3, style: PaintingStyle.stroke));

    await tester.pumpWidget(app(const TemaDoAstra(tema: Tema.altoContraste, child: sinal)));

    expect(pintura(tester), paints..circle(color: Cores.text3Alto, style: PaintingStyle.stroke));
    expect(pintor().shouldRepaint(antes), isTrue);
  });

  testWidgets('trocar de estado repinta com a cor do novo', (tester) async {
    await tester.pumpWidget(app(const SinalDePresenca(presenca: Presenca.online, rotulo: 'online')));
    await tester.pumpWidget(app(const SinalDePresenca(presenca: Presenca.naoPerturbe, rotulo: 'não perturbe')));

    expect(pintura(tester), caminhoComCor(Cores.danger));
    expect(pintura(tester), isNot(caminhoComCor(Cores.success)));
  });
}
