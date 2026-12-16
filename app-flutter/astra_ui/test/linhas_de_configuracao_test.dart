import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app({required Widget filho, double largura = 640}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: largura, child: filho),
    ),
  ),
);

void main() {
  testWidgets('a linha mostra o rótulo à esquerda e o valor à direita', (tester) async {
    await tester.pumpWidget(
      app(
        filho: const LinhaDeConfiguracao(rotulo: 'Nome de usuário', valor: '@ana'),
      ),
    );

    final rotulo = tester.getRect(find.text('Nome de usuário'));
    final valor = tester.getRect(find.text('@ana'));

    final paragrafo = tester.renderObject<RenderParagraph>(find.text('@ana'));
    final caixas = paragrafo.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 4));
    final fimDoTexto = paragrafo.localToGlobal(Offset(caixas.last.right, 0)).dx;

    expect(rotulo.left, Espacos.respiroDoDialogo);
    expect(fimDoTexto, closeTo(640 - Espacos.respiroDoDialogo, 0.5));
    expect(valor.left, greaterThan(rotulo.right));
  });

  testWidgets('a linha tem no mínimo 58 de altura', (tester) async {
    await tester.pumpWidget(
      app(
        filho: const LinhaDeConfiguracao(rotulo: 'Versão', valor: '0.1.0'),
      ),
    );

    expect(tester.getSize(find.byType(LinhaDeConfiguracao)).height, Medidas.alturaDaLinhaDeConfiguracao);
  });

  testWidgets('valor comprido é cortado com reticências sem estourar a linha', (tester) async {
    await tester.pumpWidget(
      app(
        largura: 300,
        filho: LinhaDeConfiguracao(rotulo: 'E-mail', valor: 'uma.pessoa.com.um.nome.bem.comprido@exemplo.test' * 3),
      ),
    );

    expect(tester.takeException(), isNull);
    final texto = tester.widget<Text>(find.byType(Text).last);
    expect(texto.overflow, TextOverflow.ellipsis);
    expect(texto.maxLines, 1);
  });

  testWidgets('o leitor de tela recebe rótulo e valor juntos, numa só linha', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        filho: const LinhaDeConfiguracao(rotulo: 'Nome de usuário', valor: '@ana'),
      ),
    );

    expect(find.bySemanticsLabel('Nome de usuário\n@ana'), findsOneWidget);
    semantica.dispose();
  });

  testWidgets('o grupo guarda as linhas num cartão um degrau acima do painel, com canto de 10', (tester) async {
    await tester.pumpWidget(
      app(
        filho: const GrupoDeConfiguracao(
          children: [
            LinhaDeConfiguracao(rotulo: 'A', valor: '1'),
            LinhaDeConfiguracao(rotulo: 'B', valor: '2'),
          ],
        ),
      ),
    );

    final cartao = tester.widget<Cartao>(find.byType(Cartao));
    expect(cartao.raio, Raios.painelDeMenu);
    expect(find.byType(LinhaDeConfiguracao), findsNWidgets(2));
    final primeira = tester.getRect(find.byType(LinhaDeConfiguracao).first);
    final segunda = tester.getRect(find.byType(LinhaDeConfiguracao).last);
    expect(segunda.top, primeira.bottom);
  });
}
