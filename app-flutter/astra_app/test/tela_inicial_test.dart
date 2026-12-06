import 'dart:async';

import 'package:astra_app/src/rust/api/sessao.dart' show Canal, Constelacao, ErroDeAcesso, GrupoDeCanais, Usuario;
import 'package:astra_app/tela_inicial.dart';
import 'package:astra_ui/astra_ui.dart' show BarraLateral, Espacos, ItemDaBarra, ItemDeLista;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const pessoa = Usuario(id: 'u1', username: 'pessoa', nomeDeExibicao: 'Pessoa de Teste');

const orbita = Constelacao(
  id: 'c1',
  nome: 'órbita',
  membros: 12,
  online: 3,
  grupos: [
    GrupoDeCanais(
      categoria: null,
      canais: [Canal(id: 'ch1', nome: 'geral', voz: false)],
    ),
    GrupoDeCanais(
      categoria: 'Encontros',
      canais: [Canal(id: 'ch3', nome: 'Sala de estar', voz: true)],
    ),
  ],
);
const sala = Constelacao(
  id: 'c2',
  nome: 'Sala',
  membros: 1,
  online: 0,
  grupos: [
    GrupoDeCanais(
      categoria: null,
      canais: [Canal(id: 'ch9', nome: 'papo', voz: false)],
    ),
  ],
);
const vazia = Constelacao(id: 'c3', nome: 'Vazia', membros: 1, online: 1, grupos: []);

Constelacao numerada(int i) => Constelacao(id: 'c$i', nome: 'Constelação $i', membros: i, online: 0, grupos: const []);

Widget tela({
  required Future<List<Constelacao>> Function() listar,
  VoidCallback? sair,
  Size tamanho = const Size(800, 600),
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(size: tamanho),
    child: FocusScope(
      child: TelaInicial(usuario: pessoa, sair: sair ?? () {}, listarConstelacoes: listar),
    ),
  ),
);

Finder get tiles => find.byType(ItemDaBarra);

Future<void> passarMouse(WidgetTester tester, Finder alvo) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: const Offset(790, 590));
  addTearDown(mouse.removePointer);
  await mouse.moveTo(tester.getCenter(alvo));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
}

void main() {
  testWidgets('enquanto a lista não chega mostra Carregando e depois uma peça na barra por constelação', (
    tester,
  ) async {
    final espera = Completer<List<Constelacao>>();
    await tester.pumpWidget(tela(listar: () => espera.future));

    expect(find.text('Carregando constelações…'), findsOneWidget);
    expect(tiles, findsNWidgets(2));

    espera.complete([orbita, sala]);
    await tester.pumpAndSettle();

    expect(find.text('Carregando constelações…'), findsNothing);
    expect(tiles, findsNWidgets(4));
    expect(find.text('órbita'), findsNothing);
    expect(find.text('12 membros · 3 online'), findsNothing);
  });

  testWidgets('o círculo mostra a inicial em maiúscula, inclusive quando o nome começa com emoji', (tester) async {
    const estrela = Constelacao(id: 'c3', nome: '  ✨ Brilho', membros: 2, online: 1, grupos: []);
    await tester.pumpWidget(tela(listar: () async => [orbita, estrela]));
    await tester.pump();

    expect(find.text('Ó'), findsOneWidget);
    expect(find.text('✨'), findsOneWidget);
  });

  testWidgets('lista vazia diz que a pessoa não participa de nenhuma constelação', (tester) async {
    await tester.pumpWidget(tela(listar: () async => []));
    await tester.pump();

    expect(find.text('Você ainda não participa de nenhuma constelação.'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsNothing);
    expect(tiles, findsNWidgets(2));
    expect(find.text('Sair'), findsOneWidget);
  });

  testWidgets('falha de conexão mostra o motivo e Tentar de novo refaz o pedido sem mostrar o erro velho', (
    tester,
  ) async {
    var pedidos = 0;
    final segunda = Completer<List<Constelacao>>();
    await tester.pumpWidget(
      tela(
        listar: () {
          pedidos++;
          if (pedidos == 1) return Future.error(ErroDeAcesso.semConexao);
          return segunda.future;
        },
      ),
    );
    await tester.pump();

    expect(find.text('Não foi possível alcançar o servidor. Confira a conexão e tente de novo.'), findsOneWidget);
    expect(find.text('Sair'), findsOneWidget);

    await tester.tap(find.text('Tentar de novo'));
    await tester.pump();

    expect(pedidos, 2);
    expect(find.text('Carregando constelações…'), findsOneWidget);
    expect(find.text('Não foi possível alcançar o servidor. Confira a conexão e tente de novo.'), findsNothing);

    segunda.complete([sala]);
    await tester.pumpAndSettle();

    expect(tiles, findsNWidgets(3));
    expect(find.text('# papo'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsNothing);
  });

  testWidgets('erro que não é do tipo conhecido cai na mensagem do servidor', (tester) async {
    await tester.pumpWidget(tela(listar: () => Future.error(StateError('inesperado'))));
    await tester.pump();

    expect(find.text('O servidor não respondeu como esperado. Tente de novo em instantes.'), findsOneWidget);
  });

  testWidgets('a lista é pedida uma vez só, mesmo com a tela reconstruída', (tester) async {
    var pedidos = 0;
    Future<List<Constelacao>> listar() async {
      pedidos++;
      return [sala];
    }

    await tester.pumpWidget(tela(listar: listar));
    await tester.pump();
    await tester.pumpWidget(tela(listar: listar, tamanho: const Size(900, 700)));
    await tester.pump();

    expect(pedidos, 1);
  });

  testWidgets('Sair chama o callback', (tester) async {
    var saidas = 0;
    await tester.pumpWidget(tela(listar: () async => [sala], sair: () => saidas++));
    await tester.pump();

    await tester.tap(find.text('Sair'));

    expect(saidas, 1);
  });

  testWidgets('nome muito longo fica numa linha só no balão, sem passar de 220 dp nem estourar', (tester) async {
    final longo = Constelacao(id: 'c4', nome: 'Constelação ' * 20, membros: 3, online: 1, grupos: const []);
    await tester.pumpWidget(tela(listar: () async => [sala, longo]));
    await tester.pump();

    await passarMouse(tester, tiles.at(1));

    expect(tester.takeException(), isNull);
    expect(find.text('3 membros · 1 online'), findsOneWidget);
    final nome = find.textContaining('Constelação Constelação');
    expect(tester.getSize(nome).width, lessThanOrEqualTo(220));
    expect(tester.renderObject<RenderParagraph>(nome).didExceedMaxLines, isTrue);
  });

  testWidgets('trocar de constelação não move a barra nem o título dos canais', (tester) async {
    final cheia = Constelacao(
      id: 'c6',
      nome: 'Cheia',
      membros: 5,
      online: 2,
      grupos: [
        GrupoDeCanais(
          categoria: null,
          canais: [for (var i = 0; i < 8; i++) Canal(id: 'k$i', nome: 'canal $i', voz: false)],
        ),
      ],
    );
    await tester.pumpWidget(tela(listar: () async => [cheia, vazia]));
    await tester.pump();
    List<Offset> posicoes() => [
      for (var i = 0; i < 4; i++) tester.getTopLeft(tiles.at(i)),
      tester.getTopLeft(find.text('Canais')),
    ];
    final antes = posicoes();

    await tester.tap(tiles.at(1));
    await tester.pump();

    expect(find.text('Esta constelação ainda não tem canais.'), findsOneWidget);
    expect(posicoes(), antes);
  });

  testWidgets('canal de nome muito longo não fica mais alto que o de nome curto', (tester) async {
    final comLongo = Constelacao(
      id: 'c5',
      nome: 'Longa',
      membros: 1,
      online: 0,
      grupos: [
        GrupoDeCanais(
          categoria: null,
          canais: [
            const Canal(id: 'a', nome: 'geral', voz: false),
            Canal(id: 'b', nome: 'canal ' * 30, voz: false),
          ],
        ),
      ],
    );
    await tester.pumpWidget(tela(listar: () async => [comLongo]));
    await tester.pump();

    final canais = find.descendant(of: find.byType(ListView).last, matching: find.byType(ItemDeLista));
    final alturas = tester.widgetList<ItemDeLista>(canais).map((item) => tester.getSize(find.byWidget(item)).height);
    expect(alturas, hasLength(2));
    expect(alturas.toSet(), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('com muitas constelações a barra rola e o rodapé com Sair continua na tela', (tester) async {
    final muitas = [for (var i = 0; i < 40; i++) numerada(i)];
    await tester.pumpWidget(tela(listar: () async => muitas, tamanho: const Size(800, 400)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(tiles.at(39).hitTestable(), findsNothing);
    expect(find.text('Sair').hitTestable(), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -20000));
    await tester.pump();

    expect(tiles.at(39).hitTestable(), findsOneWidget);
    expect(find.text('Sair').hitTestable(), findsOneWidget);
  });

  testWidgets('o leitor de tela lê nome e contagens de cada constelação como um item só', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(tela(listar: () async => [orbita]));
    await tester.pump();

    expect(find.bySemanticsLabel('órbita, 12 membros · 3 online'), findsOneWidget);
    expect(find.bySemanticsLabel('Ó'), findsNothing);
    semantica.dispose();
  });

  testWidgets('o rodapé da barra diz quem está conectado, sem ser botão, e tem o botão Sair', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(tela(listar: () async => [orbita]));
    await tester.pump();

    expect(
      tester.getSemantics(find.bySemanticsLabel('Conectado como Pessoa de Teste')),
      matchesSemantics(label: 'Conectado como Pessoa de Teste'),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Sair')),
      matchesSemantics(
        label: 'Sair',
        isButton: true,
        isFocusable: true,
        hasSelectedState: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantica.dispose();
  });

  testWidgets('passar o mouse numa constelação abre o balão com o nome e as contagens', (tester) async {
    await tester.pumpWidget(tela(listar: () async => [orbita, sala]));
    await tester.pump();

    await passarMouse(tester, tiles.at(1));

    expect(find.text('Sala'), findsOneWidget);
    expect(find.text('1 membro · 0 online'), findsOneWidget);
    expect(find.text('órbita'), findsNothing);
  });

  testWidgets('passar o mouse na inicial da pessoa abre o balão com o nome inteiro e Conectado', (tester) async {
    await tester.pumpWidget(tela(listar: () async => [orbita]));
    await tester.pump();

    await passarMouse(tester, tiles.at(1));

    expect(find.text('Pessoa de Teste'), findsOneWidget);
    expect(find.text('Conectado'), findsOneWidget);
  });

  testWidgets('a barra fica à esquerda dos canais e o rodapé encosta embaixo, na margem da janela', (tester) async {
    await tester.pumpWidget(tela(listar: () async => [orbita, sala], tamanho: const Size(800, 600)));
    await tester.pump();

    final barras = find.byType(BarraLateral);
    final constelacoes = tester.getRect(barras.at(0));
    final rodape = tester.getRect(barras.at(1));
    expect(constelacoes.left, Espacos.margemDaJanela);
    expect(constelacoes.top, Espacos.margemDaJanela);
    expect(rodape.left, Espacos.margemDaJanela);
    expect(rodape.bottom, 600 - Espacos.margemDaJanela);
    expect(tester.getRect(find.text('Canais')).left, constelacoes.right + Espacos.respiroDoDialogo);
  });

  testWidgets('Page Down rola a barra depois de clicar nela, como no aplicativo de verdade', (tester) async {
    final muitas = [for (var i = 0; i < 40; i++) numerada(i)];
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF040404),
        builder: (context, _) => TelaInicial(usuario: pessoa, sair: () {}, listarConstelacoes: () async => muitas),
      ),
    );
    await tester.pump();

    double posicao() => tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
    final antes = posicao();
    await tester.tap(tiles.at(1));
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();

    expect(posicao(), greaterThan(antes));
  });

  testWidgets('a primeira constelação vem escolhida e mostra os canais na ordem recebida, sem os das outras', (
    tester,
  ) async {
    await tester.pumpWidget(tela(listar: () async => [orbita, sala]));
    await tester.pump();

    expect(find.text('# geral'), findsOneWidget);
    expect(find.text('Encontros'), findsOneWidget);
    expect(find.text('voz · Sala de estar'), findsOneWidget);
    expect(find.text('# papo'), findsNothing);
    expect(tester.widgetList<BarraLateral>(find.byType(BarraLateral)).first.selecionado, 0);
    final alturas = [
      for (final texto in ['# geral', 'Encontros', 'voz · Sala de estar']) tester.getTopLeft(find.text(texto)).dy,
    ];
    expect(alturas, orderedEquals([...alturas]..sort()));
    expect(alturas.toSet(), hasLength(3));
  });

  testWidgets('tocar numa constelação troca os canais e passa a seleção e o indicador para ela', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(tela(listar: () async => [orbita, sala]));
    await tester.pump();

    await tester.tap(tiles.at(1));
    await tester.pumpAndSettle();

    expect(find.text('# papo'), findsOneWidget);
    expect(find.text('# geral'), findsNothing);
    expect(tester.widgetList<BarraLateral>(find.byType(BarraLateral)).first.selecionado, 1);
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('^Sala'))),
      matchesSemantics(
        label: 'Sala, 1 membro · 0 online',
        isButton: true,
        isFocusable: true,
        isFocused: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('^órbita'))),
      matchesSemantics(
        label: 'órbita, 12 membros · 3 online',
        isButton: true,
        isFocusable: true,
        hasSelectedState: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantica.dispose();
  });

  testWidgets('constelação sem canais diz que ainda não tem canais', (tester) async {
    await tester.pumpWidget(tela(listar: () async => [vazia]));
    await tester.pump();

    expect(find.text('Esta constelação ainda não tem canais.'), findsOneWidget);
  });

  testWidgets('o leitor de tela diz se o canal é de voz ou de texto', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(tela(listar: () async => [orbita]));
    await tester.pump();

    expect(find.bySemanticsLabel('Canal de texto geral'), findsOneWidget);
    expect(find.bySemanticsLabel('Canal de voz Sala de estar'), findsOneWidget);
    semantica.dispose();
  });

  testWidgets('a barra e os canais cabem em 800 dp e em janela estreita sem estourar', (tester) async {
    for (final largura in [800.0, 480.0]) {
      await tester.pumpWidget(tela(listar: () async => [orbita, sala], tamanho: Size(largura, 600)));
      tester.view.physicalSize = Size(largura, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull, reason: 'largura $largura');
      expect(find.text('# geral'), findsOneWidget);
    }
  });
}
