import 'dart:async';

import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const alvo = Key('alvo');
const tela = Size(800, 600);

Widget app({FocusNode? anterior, Size area = tela, bool reduzir = false, VoidCallback? aoTocarAtras}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(size: area, disableAnimations: reduzir),
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: Overlay.wrap(
          child: Focus(
            focusNode: anterior,
            autofocus: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: aoTocarAtras,
              child: const SizedBox.expand(key: alvo),
            ),
          ),
        ),
      ),
    ),
  ),
);

class Pedido {
  Pedido(WidgetTester tester, {String texto = 'Ela some da conversa para todos, e não há como desfazer.'}) {
    pedirConfirmacao(
      tester.element(find.byKey(alvo)),
      titulo: 'Apagar mensagem',
      texto: texto,
      rotuloDeConfirmar: 'Apagar',
      rotuloDeCancelar: 'Cancelar',
    ).then((valor) => resposta = valor);
  }

  bool? resposta;
}

Future<Pedido> abrir(WidgetTester tester, {String? texto, bool esperar = true}) async {
  final pedido = texto == null ? Pedido(tester) : Pedido(tester, texto: texto);
  await tester.pump();
  if (esperar) await tester.pump(Duracoes.entradaDoDialogo * 2);
  return pedido;
}

Future<void> acabarDeSair(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(Duracoes.saidaDoDialogo * 2);
}

double opacidadeDoDialogo(WidgetTester tester) => tester.widget<Opacity>(find.byType(Opacity).first).opacity;

Finder get painel => find.ancestor(of: find.text('Apagar mensagem'), matching: find.byType(DecoratedBox)).first;

Finder painelDe(String titulo) => find.ancestor(of: find.text(titulo), matching: find.byType(DecoratedBox)).first;

void main() {
  group('pedirConfirmacao', () {
    testWidgets('mostra o título, o texto e os dois botões', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      expect(find.text('Apagar mensagem'), findsOneWidget);
      expect(find.text('Ela some da conversa para todos, e não há como desfazer.'), findsOneWidget);
      expect(find.widgetWithText(Botao, 'Cancelar'), findsOneWidget);
      expect(find.widgetWithText(Botao, 'Apagar'), findsOneWidget);
    });

    testWidgets('o título usa o estilo de título de diálogo e o texto fica em text2', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      expect(tester.widget<Text>(find.text('Apagar mensagem')).style, Tipos.tituloDoDialogo);
      expect(
        tester.widget<Text>(find.text('Ela some da conversa para todos, e não há como desfazer.')).style?.color,
        Cores.text2,
      );
    });

    testWidgets('o painel é overlay, sem borda, com cantos de 10 dp, a sombra do menu e 20 dp por dentro', (
      tester,
    ) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      final forma = tester.widget<DecoratedBox>(painel).decoration as BoxDecoration;
      expect(forma.color, Cores.overlay);
      expect(forma.borderRadius, const BorderRadius.all(Radius.circular(10)));
      expect(forma.border, isNull);
      expect(forma.boxShadow, Sombras.menu);
      final retangulo = tester.getRect(painel);
      expect(tester.getTopLeft(find.text('Apagar mensagem')) - retangulo.topLeft, const Offset(20, 20));
    });

    testWidgets('o painel tem 360 dp de largura e fica no centro da janela', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      final retangulo = tester.getRect(painel);
      expect(retangulo.width, 360);
      expect(retangulo.center.dx, tela.width / 2);
      expect(retangulo.center.dy, tela.height / 2);
    });

    testWidgets('numa janela estreita o painel fica a 24 dp da borda, sem estourar', (tester) async {
      tester.view.physicalSize = const Size(400, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(area: const Size(400, 500)));

      await abrir(tester);

      final retangulo = tester.getRect(painel);
      expect(retangulo.left, Espacos.margemDaJanela);
      expect(retangulo.right, 400 - Espacos.margemDaJanela);
      expect(tester.takeException(), isNull);
    });

    testWidgets('o véu é o void a 72% sobre toda a janela', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      final barreira = tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
      expect(barreira.color, Cores.veu);
      expect(tester.getRect(find.byType(ModalBarrier).last), Offset.zero & tela);
    });

    testWidgets('os botões ficam à direita, a 8 dp um do outro e a 20 dp do texto', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester);

      final cancelar = tester.getRect(find.widgetWithText(Botao, 'Cancelar'));
      final apagar = tester.getRect(find.widgetWithText(Botao, 'Apagar'));
      final texto = tester.getRect(find.text('Ela some da conversa para todos, e não há como desfazer.'));
      expect(apagar.left, cancelar.right + Espacos.rodapeDoDialogo);
      expect(tester.getRect(painel).right - apagar.right, Espacos.respiroDoDialogo);
      expect(cancelar.top, texto.bottom + Espacos.respiroDoDialogo);
    });

    testWidgets('abre com o foco em Cancelar, e Enter responde que não', (tester) async {
      await tester.pumpWidget(app());
      final pedido = await abrir(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await acabarDeSair(tester);

      expect(pedido.resposta, isFalse);
      expect(find.text('Apagar mensagem'), findsNothing);
    });

    testWidgets('Tab leva ao botão de confirmar e Enter responde que sim', (tester) async {
      await tester.pumpWidget(app());
      final pedido = await abrir(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(pedido.resposta, isTrue);
    });

    testWidgets('tocar em Apagar responde que sim e fecha o diálogo', (tester) async {
      await tester.pumpWidget(app());
      final pedido = await abrir(tester);

      await tester.tap(find.widgetWithText(Botao, 'Apagar'));
      await acabarDeSair(tester);

      expect(pedido.resposta, isTrue);
      expect(find.text('Apagar mensagem'), findsNothing);
    });

    testWidgets('tocar em Cancelar responde que não', (tester) async {
      await tester.pumpWidget(app());
      final pedido = await abrir(tester);

      await tester.tap(find.widgetWithText(Botao, 'Cancelar'));
      await tester.pump();

      expect(pedido.resposta, isFalse);
    });

    testWidgets('Esc responde que não e fecha', (tester) async {
      await tester.pumpWidget(app());
      final pedido = await abrir(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await acabarDeSair(tester);

      expect(pedido.resposta, isFalse);
      expect(find.text('Apagar mensagem'), findsNothing);
    });

    testWidgets('tocar no véu, fora do painel, responde que não', (tester) async {
      await tester.pumpWidget(app());
      final pedido = await abrir(tester);

      await tester.tapAt(const Offset(10, 10));
      await acabarDeSair(tester);

      expect(pedido.resposta, isFalse);
      expect(find.text('Apagar mensagem'), findsNothing);
    });

    testWidgets('tocar no painel, fora dos botões, não fecha', (tester) async {
      await tester.pumpWidget(app());
      final pedido = await abrir(tester);

      await tester.tap(find.text('Apagar mensagem'));
      await tester.pump();

      expect(pedido.resposta, isNull);
      expect(find.text('Apagar mensagem'), findsOneWidget);
    });

    testWidgets('Tab não escapa do diálogo para o que está por trás', (tester) async {
      final anterior = FocusNode();
      addTearDown(anterior.dispose);
      await tester.pumpWidget(app(anterior: anterior));
      await abrir(tester);

      for (var i = 0; i < 5; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      }

      expect(anterior.hasPrimaryFocus, isFalse);
    });

    testWidgets('ao fechar o foco volta para quem o tinha antes', (tester) async {
      final anterior = FocusNode();
      addTearDown(anterior.dispose);
      await tester.pumpWidget(app(anterior: anterior));
      expect(anterior.hasPrimaryFocus, isTrue);

      await abrir(tester);
      expect(anterior.hasPrimaryFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await acabarDeSair(tester);

      expect(anterior.hasPrimaryFocus, isTrue);
    });

    testWidgets('só a primeira resposta vale: Esc seguido de toque não responde duas vezes', (tester) async {
      var respostas = 0;
      await tester.pumpWidget(app());
      unawaited(
        pedirConfirmacao(
          tester.element(find.byKey(alvo)),
          titulo: 'Apagar mensagem',
          texto: 't',
          rotuloDeConfirmar: 'Apagar',
          rotuloDeCancelar: 'Cancelar',
        ).then((_) => respostas++),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(respostas, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('o leitor de tela encontra o diálogo pelo título e os botões pelos rótulos', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app());

      await abrir(tester);
      await tester.pump();

      expect(find.bySemanticsLabel('Apagar mensagem'), findsWidgets);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Cancelar')),
        matchesSemantics(
          label: 'Cancelar',
          isButton: true,
          isFocusable: true,
          isFocused: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      semantica.dispose();
    });

    testWidgets('texto comprido quebra em linhas dentro do painel', (tester) async {
      await tester.pumpWidget(app());

      await abrir(tester, texto: 'uma explicação bem comprida ${'que continua ' * 12}e termina aqui');

      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.textContaining('uma explicação')).right,
        lessThanOrEqualTo(tester.getRect(painel).right),
      );
    });

    testWidgets('entra em 160 ms: véu e painel de 0 a 1 de opacidade e o painel de 0,96 a 1 de escala, do centro', (
      tester,
    ) async {
      await tester.pumpWidget(app());

      await abrir(tester, esperar: false);
      expect(opacidadeDoDialogo(tester), 0);
      expect(find.descendant(of: find.byType(Opacity).first, matching: find.byType(ModalBarrier)), findsOneWidget);
      final inicial = tester.getRect(painel);
      expect(inicial.width, closeTo(360 * Medidas.escalaDaEntradaDoDialogo, 0.01));
      await tester.pump(Duracoes.entradaDoDialogo ~/ 2);
      expect(opacidadeDoDialogo(tester), inExclusiveRange(0, 1));
      expect(tester.getRect(painel).width, inExclusiveRange(inicial.width, 360));
      expect(tester.getRect(painel).center, inicial.center);
      await tester.pump(Duracoes.entradaDoDialogo);

      expect(opacidadeDoDialogo(tester), 1);
      expect(tester.getRect(painel).width, 360);
    });

    testWidgets('sai em 90 ms só com opacidade e entrega a resposta na hora', (tester) async {
      await tester.pumpWidget(app());
      final pedido = await abrir(tester);
      final retangulo = tester.getRect(painel);

      await tester.tap(find.widgetWithText(Botao, 'Apagar'));
      await tester.pump();

      expect(pedido.resposta, isTrue);
      expect(find.text('Apagar mensagem'), findsOneWidget);
      await tester.pump(Duracoes.saidaDoDialogo ~/ 2);
      expect(opacidadeDoDialogo(tester), inExclusiveRange(0, 1));
      expect(tester.getRect(painel), retangulo);
      await tester.pump(Duracoes.saidaDoDialogo);

      expect(find.text('Apagar mensagem'), findsNothing);
    });

    testWidgets('com o diálogo saindo, tocar de novo não responde outra vez', (tester) async {
      var respostas = 0;
      await tester.pumpWidget(app());
      unawaited(
        pedirConfirmacao(
          tester.element(find.byKey(alvo)),
          titulo: 'Apagar mensagem',
          texto: 't',
          rotuloDeConfirmar: 'Apagar',
          rotuloDeCancelar: 'Cancelar',
        ).then((_) => respostas++),
      );
      await tester.pump(Duracoes.entradaDoDialogo * 2);

      await tester.tap(find.widgetWithText(Botao, 'Apagar'));
      await tester.pump();
      await tester.tap(find.widgetWithText(Botao, 'Cancelar'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(respostas, 1);
    });

    testWidgets('durante a saída o véu ainda segura o toque, que não chega ao que está por trás', (tester) async {
      var toques = 0;
      await tester.pumpWidget(app(aoTocarAtras: () => toques++));
      await abrir(tester);

      await tester.tap(find.widgetWithText(Botao, 'Cancelar'));
      await tester.pump();
      await tester.pump(Duracoes.saidaDoDialogo ~/ 2);
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(Duracoes.saidaDoDialogo * 2);

      expect(toques, 0);
    });

    testWidgets('fechar no meio da entrada começa a saída de onde ela estava, sem erro', (tester) async {
      await tester.pumpWidget(app());
      final pedido = await abrir(tester, esperar: false);
      await tester.pump(Duracoes.entradaDoDialogo ~/ 2);
      final noMeio = opacidadeDoDialogo(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(Duracoes.saidaDoDialogo ~/ 4);

      expect(opacidadeDoDialogo(tester), lessThan(noMeio));
      await tester.pump(Duracoes.saidaDoDialogo * 2);
      expect(pedido.resposta, isFalse);
      expect(find.text('Apagar mensagem'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('saindo, o diálogo deixa de existir para o leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(app());
      await abrir(tester);
      expect(find.semantics.byLabel('Apagar mensagem'), findsWidgets);

      await tester.tap(find.widgetWithText(Botao, 'Cancelar'));
      await tester.pump();
      await tester.pump(Duracoes.saidaDoDialogo ~/ 2);

      expect(find.semantics.byLabel('Apagar mensagem'), findsNothing);
      await tester.pump(Duracoes.saidaDoDialogo * 2);
      semantica.dispose();
    });

    testWidgets('com movimento reduzido o diálogo aparece inteiro e some na hora', (tester) async {
      await tester.pumpWidget(app(reduzir: true));

      final pedido = await abrir(tester, esperar: false);
      expect(tester.getRect(painel).width, 360);
      await tester.tap(find.widgetWithText(Botao, 'Cancelar'));
      await tester.pump();

      expect(pedido.resposta, isFalse);
      expect(find.text('Apagar mensagem'), findsNothing);
    });
  });

  group('abrirDialogo', () {
    const corpoDoPedido = Key('corpo');

    PedidoGenerico<int> pedir(WidgetTester tester) => PedidoGenerico<int>(tester, corpoDoPedido);

    testWidgets('mostra o título e o corpo do chamador, com o mesmo painel e o mesmo respiro', (tester) async {
      await tester.pumpWidget(app());

      pedir(tester);
      await tester.pump();
      await tester.pump(Duracoes.entradaDoDialogo * 2);

      expect(find.text('Escolher'), findsOneWidget);
      expect(find.byKey(corpoDoPedido), findsOneWidget);
      final retangulo = tester.getRect(painelDe('Escolher'));
      expect(retangulo.width, 360);
      expect(tester.getTopLeft(find.text('Escolher')) - retangulo.topLeft, const Offset(20, 20));
      expect(
        tester.getTopLeft(find.byKey(corpoDoPedido)).dy - tester.getBottomLeft(find.text('Escolher')).dy,
        Espacos.rodapeDoDialogo,
      );
      expect(tester.getTopLeft(find.byKey(corpoDoPedido)).dx - retangulo.left, Espacos.respiroDoDialogo);
    });

    testWidgets('com largura pedida o painel usa essa largura e mantém o respiro de dentro', (tester) async {
      await tester.pumpWidget(app());
      unawaited(
        abrirDialogo<int>(
          tester.element(find.byKey(alvo)),
          titulo: 'Escolher',
          largura: Medidas.larguraDoDialogoMedio,
          corpo: (_, _) => const SizedBox(key: corpoDoPedido, width: 1000, height: 40),
        ),
      );
      await tester.pump();
      await tester.pump(Duracoes.entradaDoDialogo * 2);

      final retangulo = tester.getRect(painelDe('Escolher'));
      expect(retangulo.width, Medidas.larguraDoDialogoMedio);
      expect(retangulo.center.dx, tela.width / 2);
      expect(tester.getTopLeft(find.byKey(corpoDoPedido)).dx - retangulo.left, Espacos.respiroDoDialogo);
    });

    testWidgets('numa janela mais estreita que a largura pedida o painel cabe com a margem da janela', (tester) async {
      await tester.pumpWidget(app(area: const Size(400, 600)));
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      unawaited(
        abrirDialogo<int>(
          tester.element(find.byKey(alvo)),
          titulo: 'Escolher',
          largura: Medidas.larguraDoDialogoMedio,
          corpo: (_, _) => const SizedBox(width: 1000, height: 40),
        ),
      );
      await tester.pump();
      await tester.pump(Duracoes.entradaDoDialogo * 2);

      expect(tester.getRect(painelDe('Escolher')).width, 400 - 2 * Espacos.margemDaJanela);
    });

    testWidgets('o valor que o corpo responde é o valor do futuro', (tester) async {
      await tester.pumpWidget(app());
      final pedido = pedir(tester);
      await tester.pump();
      await tester.pump(Duracoes.entradaDoDialogo * 2);

      pedido.responder!(7);
      await tester.pump();

      expect(pedido.valor, 7);
      expect(pedido.respondeu, isTrue);
    });

    testWidgets('só a primeira resposta vale', (tester) async {
      await tester.pumpWidget(app());
      final pedido = pedir(tester);
      await tester.pump();
      await tester.pump(Duracoes.entradaDoDialogo * 2);

      pedido.responder!(7);
      pedido.responder!(9);
      await tester.pump();

      expect(pedido.valor, 7);
    });

    testWidgets('Esc fecha e responde nulo', (tester) async {
      await tester.pumpWidget(app());
      final pedido = pedir(tester);
      await tester.pump();
      await tester.pump(Duracoes.entradaDoDialogo * 2);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect((pedido.respondeu, pedido.valor), (true, null));
      await acabarDeSair(tester);
      expect(find.text('Escolher'), findsNothing);
    });

    testWidgets('tocar no véu responde nulo', (tester) async {
      await tester.pumpWidget(app());
      final pedido = pedir(tester);
      await tester.pump();
      await tester.pump(Duracoes.entradaDoDialogo * 2);

      await tester.tapAt(const Offset(5, 5));
      await tester.pump();

      expect((pedido.respondeu, pedido.valor), (true, null));
      await acabarDeSair(tester);
    });

    testWidgets('o corpo enxerga o tema do aplicativo', (tester) async {
      await tester.pumpWidget(app());
      final pedido = pedir(tester);
      await tester.pump();
      await tester.pump(Duracoes.entradaDoDialogo * 2);

      expect(pedido.tema, Tema.fabrica);
    });
  });
}

class PedidoGenerico<T> {
  PedidoGenerico(WidgetTester tester, Key chave) {
    abrirDialogo<T>(
      tester.element(find.byKey(alvo)),
      titulo: 'Escolher',
      corpo: (contexto, responder) {
        this.responder = responder;
        tema = contexto.tema;
        return Focus(autofocus: true, child: SizedBox(key: chave, width: 1000, height: 40));
      },
    ).then((resposta) {
      respondeu = true;
      valor = resposta;
    });
  }

  ValueChanged<T?>? responder;
  Tema? tema;
  var respondeu = false;
  T? valor;
}
