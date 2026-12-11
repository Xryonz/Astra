import 'dart:async';

import 'package:astra_app/ao_vivo.dart' show AoVivo;
import 'package:astra_app/conversa.dart' show ColunaDaConversa;
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, TipoDeAviso;
import 'package:astra_app/src/rust/api/sessao.dart'
    show Canal, Constelacao, ErroDeAcesso, GrupoDeCanais, Mensagem, PaginaDeMensagens, Usuario;
import 'package:astra_app/tela_inicial.dart';
import 'package:astra_ui/astra_ui.dart' show BarraLateral, Botao, Cartao, Cores, Espacos, ItemDaBarra, ItemDeLista;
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

Future<List<Mensagem>> semMensagens({required String canal}) async => [];

Future<Mensagem> semEnvio({required String canal, required String conteudo}) =>
    throw StateError('enviou "$conteudo" em $canal sem ninguém esperar');

Future<String> semEdicao({required String canal, required String mensagem, required String conteudo}) =>
    throw StateError('editou $mensagem em $canal para "$conteudo" sem ninguém esperar');

Future<void> semExclusao({required String canal, required String mensagem}) =>
    throw StateError('apagou $mensagem em $canal sem ninguém esperar');

const dupla = Constelacao(
  id: 'c4',
  nome: 'Dupla',
  membros: 2,
  online: 1,
  grupos: [
    GrupoDeCanais(
      categoria: null,
      canais: [
        Canal(id: 'chA', nome: 'prosa', voz: false),
        Canal(id: 'chB', nome: 'avisos', voz: false),
      ],
    ),
  ],
);

const semAoVivo = AoVivo(iniciar: _semEventos, parar: _nada, acompanhar: _ninguem);

Stream<MensagemAoVivo> _semEventos() => const Stream.empty();

void _nada() {}

void _ninguem({String? canal}) {}

class AoVivoFalso {
  final eventos = StreamController<MensagemAoVivo>();
  final acompanhados = <String?>[];
  var iniciadas = 0;
  var paradas = 0;

  AoVivo get ao => AoVivo(
    iniciar: () {
      iniciadas++;
      return eventos.stream;
    },
    parar: () => paradas++,
    acompanhar: ({canal}) => acompanhados.add(canal),
  );
}

Mensagem fala(String id, String autor, String texto, {String autorId = ''}) => Mensagem(
  id: id,
  autor: autor,
  autorId: autorId,
  conteudo: texto,
  criadaEm: DateTime.now().toUtc().toIso8601String(),
  editada: false,
);

Finder get conversa => find.byType(ColunaDaConversa);

Finder tituloDaConversa(String nome) => find.descendant(of: conversa, matching: find.text('# $nome'));

Constelacao numerada(int i) => Constelacao(id: 'c$i', nome: 'Constelação $i', membros: i, online: 0, grupos: const []);

Widget tela({
  required Future<List<Constelacao>> Function() listar,
  Future<List<Mensagem>> Function({required String canal}) mensagens = semMensagens,
  Future<PaginaDeMensagens> Function({required String canal, String? antes})? paginas,
  Future<Mensagem> Function({required String canal, required String conteudo}) envio = semEnvio,
  Future<String> Function({required String canal, required String mensagem, required String conteudo}) edicao =
      semEdicao,
  Future<void> Function({required String canal, required String mensagem}) exclusao = semExclusao,
  VoidCallback? sair,
  AoVivo aoVivo = semAoVivo,
  Size tamanho = const Size(800, 600),
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(size: tamanho),
    child: FocusScope(
      child: TelaInicial(
        usuario: pessoa,
        sair: sair ?? () {},
        listarConstelacoes: listar,
        listarMensagens:
            paginas ??
            ({required canal, antes}) =>
                mensagens(canal: canal).then((lista) => PaginaDeMensagens(mensagens: lista))..ignore(),
        enviarMensagem: envio,
        editarMensagem: edicao,
        apagarMensagem: exclusao,
        aoVivo: aoVivo,
      ),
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

  testWidgets('Tentar de novo que falha de imediato mostra o erro sem acusar erro não tratado', (tester) async {
    var pedidos = 0;
    await tester.pumpWidget(
      tela(
        listar: () {
          pedidos++;
          return Future.error(pedidos == 1 ? ErroDeAcesso.semConexao : ErroDeAcesso.muitasTentativas);
        },
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();

    expect(pedidos, 2);
    expect(find.text('Muitas tentativas seguidas. Aguarde 15 minutos e tente de novo.'), findsOneWidget);
    expect(tester.takeException(), isNull);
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
        builder: (context, _) => TelaInicial(
          usuario: pessoa,
          sair: () {},
          listarConstelacoes: () async => muitas,
          listarMensagens: ({required canal, antes}) async => const PaginaDeMensagens(mensagens: []),
          enviarMensagem: semEnvio,
          editarMensagem: semEdicao,
          apagarMensagem: semExclusao,
          aoVivo: semAoVivo,
        ),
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

  testWidgets('a coluna de canais é um cartão de 16 dp e cada canal fica um degrau acima, com 12 dp', (tester) async {
    await tester.pumpWidget(tela(listar: () async => [orbita]));
    await tester.pump();

    final coluna = find.ancestor(of: find.byType(ItemDeLista).first, matching: find.byType(Cartao));
    final canal = find.descendant(of: find.byType(ItemDeLista).first, matching: find.byType(Cartao));
    expect(coluna, findsOneWidget);
    final fundoDaColuna = tester.widget<DecoratedBox>(
      find.descendant(of: coluna, matching: find.byType(DecoratedBox)).first,
    );
    final fundoDoCanal = tester.widget<DecoratedBox>(
      find.descendant(of: canal, matching: find.byType(DecoratedBox)).first,
    );
    expect((fundoDaColuna.decoration as BoxDecoration).borderRadius, BorderRadius.circular(16));
    expect((fundoDoCanal.decoration as BoxDecoration).borderRadius, BorderRadius.circular(12));
    expect((fundoDaColuna.decoration as BoxDecoration).color, Cores.base);
    expect((fundoDoCanal.decoration as BoxDecoration).color, Cores.raised);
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

  testWidgets('tocar num canal de texto pede as mensagens dele e mostra, do mais antigo ao mais novo, autor e texto', (
    tester,
  ) async {
    final pedidos = <String>[];
    final espera = Completer<List<Mensagem>>();
    await tester.pumpWidget(
      tela(
        listar: () async => [orbita],
        mensagens: ({required canal}) {
          pedidos.add(canal);
          return espera.future;
        },
      ),
    );
    await tester.pump();

    expect(conversa, findsNothing);
    expect(pedidos, isEmpty);

    await tester.tap(find.text('# geral'));
    await tester.pump();

    expect(pedidos, ['ch1']);
    expect(find.text('Carregando mensagens…'), findsOneWidget);
    expect(tituloDaConversa('geral'), findsOneWidget);

    espera.complete([fala('m1', 'Ana', 'oi, tudo bem?'), fala('m2', 'Beto', 'tudo!')]);
    await tester.pumpAndSettle();

    expect(find.text('Carregando mensagens…'), findsNothing);
    expect(find.text('oi, tudo bem?'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Ana')).dy, lessThan(tester.getTopLeft(find.text('Beto')).dy));
  });

  testWidgets('canal de voz não vira botão, não abre conversa e continua sem pedir mensagens', (tester) async {
    final semantica = tester.ensureSemantics();
    var pedidos = 0;
    await tester.pumpWidget(
      tela(
        listar: () async => [orbita],
        mensagens: ({required canal}) {
          pedidos++;
          return Future.value(const []);
        },
      ),
    );
    await tester.pump();

    expect(
      tester.getSemantics(find.bySemanticsLabel('Canal de voz Sala de estar')),
      matchesSemantics(label: 'Canal de voz Sala de estar'),
    );

    await tester.tap(find.text('voz · Sala de estar'));
    await tester.pumpAndSettle();

    expect(pedidos, 0);
    expect(conversa, findsNothing);
    semantica.dispose();
  });

  testWidgets('o canal aberto é anunciado como botão selecionado e sem foco, porque o foco vai para a caixa', (
    tester,
  ) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(tela(listar: () async => [dupla]));
    await tester.pump();

    Matcher botao(String rotulo, {required bool selecionado, bool comFoco = false}) => matchesSemantics(
      label: rotulo,
      isButton: true,
      isFocusable: true,
      isFocused: comFoco,
      hasFocusAction: true,
      hasTapAction: true,
      hasSelectedState: true,
      isSelected: selecionado,
    );

    expect(
      tester.getSemantics(find.bySemanticsLabel('Canal de texto prosa')),
      botao('Canal de texto prosa', selecionado: false),
    );

    await tester.tap(find.text('# prosa'));
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.bySemanticsLabel('Canal de texto prosa')),
      botao('Canal de texto prosa', selecionado: true),
    );
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasPrimaryFocus, isTrue);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Canal de texto avisos')),
      botao('Canal de texto avisos', selecionado: false),
    );
    semantica.dispose();
  });

  testWidgets('tocar de novo no canal que já está aberto não repete o pedido nem pisca Carregando', (tester) async {
    var pedidos = 0;
    await tester.pumpWidget(
      tela(
        listar: () async => [dupla],
        mensagens: ({required canal}) {
          pedidos++;
          return Future.value([fala('m1', 'Ana', 'oi')]);
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('# prosa'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('# prosa').first);
    await tester.pump();

    expect(pedidos, 1);
    expect(find.text('Carregando mensagens…'), findsNothing);
    expect(find.text('oi'), findsOneWidget);
  });

  testWidgets('abrir outro canal troca o título e pede as mensagens do outro, sem sobrar as do primeiro', (
    tester,
  ) async {
    final pedidos = <String>[];
    await tester.pumpWidget(
      tela(
        listar: () async => [dupla],
        mensagens: ({required canal}) {
          pedidos.add(canal);
          return Future.value([fala('m-$canal', 'Ana', 'texto de $canal')]);
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('# prosa'));
    await tester.pumpAndSettle();
    expect(find.text('texto de chA'), findsOneWidget);

    await tester.tap(find.text('# avisos'));
    await tester.pumpAndSettle();

    expect(pedidos, ['chA', 'chB']);
    expect(tituloDaConversa('avisos'), findsOneWidget);
    expect(tituloDaConversa('prosa'), findsNothing);
    expect(find.text('texto de chB'), findsOneWidget);
    expect(find.text('texto de chA'), findsNothing);
  });

  testWidgets('a conversa pede a página anterior do próprio canal com o cursor que recebeu', (tester) async {
    final pedidos = <(String, String?)>[];
    await tester.pumpWidget(
      tela(
        listar: () async => [dupla],
        paginas: ({required canal, antes}) async {
          pedidos.add((canal, antes));
          return antes == null
              ? PaginaDeMensagens(mensagens: [fala('2', 'Ana', 'recente')], proxima: 'cursor-1')
              : PaginaDeMensagens(mensagens: [fala('1', 'Ana', 'antiga')]);
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('# avisos'));
    await tester.pumpAndSettle();

    expect(pedidos, [('chB', null), ('chB', 'cursor-1')]);
    expect(find.text('antiga'), findsOneWidget);
    expect(find.text('recente'), findsOneWidget);
  });

  testWidgets('enviar na conversa aberta manda o id do canal e o texto, e a mensagem aparece na conversa', (
    tester,
  ) async {
    final envios = <(String, String)>[];
    await tester.pumpWidget(
      tela(
        listar: () async => [dupla],
        envio: ({required canal, required conteudo}) async {
          envios.add((canal, conteudo));
          return fala('nova', 'Pessoa de Teste', conteudo);
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('# avisos'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(EditableText));
    await tester.enterText(find.byType(EditableText), 'bom dia');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(envios, [('chB', 'bom dia')]);
    expect(find.text('bom dia'), findsOneWidget);
  });

  testWidgets('trocar de canal deixa a caixa vazia e não leva a mensagem enviada para o outro canal', (tester) async {
    await tester.pumpWidget(
      tela(
        listar: () async => [dupla],
        envio: ({required canal, required conteudo}) async => fala('nova', 'Pessoa de Teste', conteudo),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('# prosa'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(EditableText));
    await tester.enterText(find.byType(EditableText), 'só na prosa');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'rascunho');
    await tester.pump();

    await tester.tap(find.text('# avisos'));
    await tester.pumpAndSettle();

    expect(find.text('só na prosa'), findsNothing);
    expect(find.text('rascunho'), findsNothing);
    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, '');
    expect(find.text('Escreva em #avisos…'), findsOneWidget);
  });

  group('editar, apagar e rascunho pela tela inicial', () {
    Future<List<Mensagem>> duas({required String canal}) async => [
      fala('m1', 'Pessoa de Teste', 'minha fala', autorId: 'u1'),
      fala('m2', 'Outra', 'fala dela', autorId: 'u2'),
    ];

    Future<void> abrirCanal(WidgetTester tester, String nome) async {
      await tester.tap(find.text('# $nome'));
      await tester.pumpAndSettle();
    }

    Future<void> botaoDireito(WidgetTester tester, String texto) async {
      await tester.tapAt(tester.getCenter(find.text(texto)), buttons: kSecondaryButton);
      await tester.pump();
    }

    String escrito(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).controller.text;

    testWidgets('editar manda o canal aberto, o id da mensagem e o texto, e a conversa mostra o texto salvo', (
      tester,
    ) async {
      final edicoes = <(String, String, String)>[];
      await tester.pumpWidget(
        tela(
          listar: () async => [dupla],
          mensagens: duas,
          edicao: ({required canal, required mensagem, required conteudo}) async {
            edicoes.add((canal, mensagem, conteudo));
            return conteudo;
          },
        ),
      );
      await tester.pump();
      await abrirCanal(tester, 'avisos');

      await botaoDireito(tester, 'minha fala');
      await tester.tap(find.text('Editar'));
      await tester.pump();
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'fala corrigida');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(edicoes, [('chB', 'm1', 'fala corrigida')]);
      expect(find.text('fala corrigida'), findsOneWidget);
      expect(find.text('editada'), findsOneWidget);
    });

    testWidgets('apagar manda o canal aberto e o id da mensagem só depois da confirmação', (tester) async {
      final exclusoes = <(String, String)>[];
      await tester.pumpWidget(
        tela(
          listar: () async => [dupla],
          mensagens: duas,
          exclusao: ({required canal, required mensagem}) async => exclusoes.add((canal, mensagem)),
        ),
      );
      await tester.pump();
      await abrirCanal(tester, 'prosa');

      await botaoDireito(tester, 'minha fala');
      await tester.tap(find.text('Apagar'));
      await tester.pump();
      await tester.pump();
      expect(exclusoes, isEmpty);
      await tester.tap(find.widgetWithText(Botao, 'Apagar'));
      await tester.pumpAndSettle();

      expect(exclusoes, [('chA', 'm1')]);
      expect(find.text('minha fala'), findsNothing);
      expect(find.text('fala dela'), findsOneWidget);
    });

    testWidgets('só as mensagens do usuário da sessão abrem o menu', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [dupla], mensagens: duas));
      await tester.pump();
      await abrirCanal(tester, 'prosa');

      await botaoDireito(tester, 'fala dela');
      expect(find.text('Editar'), findsNothing);
      await botaoDireito(tester, 'minha fala');
      expect(find.text('Editar'), findsOneWidget);
    });

    testWidgets('o rascunho de cada canal fica guardado enquanto se troca de canal', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [dupla], mensagens: duas));
      await tester.pump();
      await abrirCanal(tester, 'prosa');
      await tester.enterText(find.byType(EditableText), 'a meio na prosa');
      await tester.pump();

      await abrirCanal(tester, 'avisos');
      expect(escrito(tester), '');
      await tester.enterText(find.byType(EditableText), 'a meio nos avisos');
      await tester.pump();

      await abrirCanal(tester, 'prosa');
      expect(escrito(tester), 'a meio na prosa');
      await abrirCanal(tester, 'avisos');
      expect(escrito(tester), 'a meio nos avisos');
    });

    testWidgets('o rascunho sobrevive a trocar de constelação e voltar ao canal', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [dupla, numerada(7)], mensagens: duas));
      await tester.pump();
      await abrirCanal(tester, 'prosa');
      await tester.enterText(find.byType(EditableText), 'guardado');
      await tester.pump();

      await tester.tap(tiles.at(1));
      await tester.pumpAndSettle();
      await tester.tap(tiles.at(0));
      await tester.pumpAndSettle();
      await abrirCanal(tester, 'prosa');

      expect(escrito(tester), 'guardado');
    });

    testWidgets('mensagem enviada limpa o rascunho do canal', (tester) async {
      await tester.pumpWidget(
        tela(
          listar: () async => [dupla],
          mensagens: duas,
          envio: ({required canal, required conteudo}) async => fala('n', 'Pessoa de Teste', conteudo, autorId: 'u1'),
        ),
      );
      await tester.pump();
      await abrirCanal(tester, 'prosa');
      await tester.enterText(find.byType(EditableText), 'enviada');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      await abrirCanal(tester, 'avisos');
      await abrirCanal(tester, 'prosa');

      expect(escrito(tester), '');
    });

    testWidgets('edição ao vivo pelo canal aberto troca o texto na conversa', (tester) async {
      final eventos = StreamController<MensagemAoVivo>.broadcast();
      addTearDown(eventos.close);
      await tester.pumpWidget(
        tela(
          listar: () async => [dupla],
          mensagens: duas,
          aoVivo: AoVivo(iniciar: () => eventos.stream, parar: () {}, acompanhar: ({canal}) {}),
        ),
      );
      await tester.pump();
      await abrirCanal(tester, 'prosa');

      eventos.add(
        const MensagemAoVivo(
          canal: 'chA',
          tipo: TipoDeAviso.editada,
          mensagem: Mensagem(
            id: 'm2',
            autor: '',
            autorId: '',
            conteudo: 'dela, de outro jeito',
            criadaEm: '',
            editada: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('dela, de outro jeito'), findsOneWidget);
      expect(find.text('fala dela'), findsNothing);
    });
  });

  testWidgets('a resposta do canal anterior que chega atrasada não substitui a do canal aberto', (tester) async {
    final esperas = {'chA': Completer<List<Mensagem>>(), 'chB': Completer<List<Mensagem>>()};
    await tester.pumpWidget(tela(listar: () async => [dupla], mensagens: ({required canal}) => esperas[canal]!.future));
    await tester.pump();
    await tester.tap(find.text('# prosa'));
    await tester.pump();
    await tester.tap(find.text('# avisos'));
    await tester.pump();

    esperas['chB']!.complete([fala('b', 'Beto', 'do canal B')]);
    await tester.pumpAndSettle();
    esperas['chA']!.complete([fala('a', 'Ana', 'do canal A')]);
    await tester.pumpAndSettle();

    expect(find.text('do canal B'), findsOneWidget);
    expect(find.text('do canal A'), findsNothing);
    expect(tituloDaConversa('avisos'), findsOneWidget);
  });

  testWidgets('falha ao ler as mensagens aparece na conversa e Tentar de novo refaz só esse pedido', (tester) async {
    var constelacoes = 0;
    final pedidos = <String>[];
    await tester.pumpWidget(
      tela(
        listar: () async {
          constelacoes++;
          return [orbita];
        },
        mensagens: ({required canal}) {
          pedidos.add(canal);
          if (pedidos.length == 1) return Future.error(ErroDeAcesso.semConexao);
          return Future.value([fala('m1', 'Ana', 'voltou')]);
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('# geral'));
    await tester.pumpAndSettle();

    expect(find.text('Não foi possível alcançar o servidor. Confira a conexão e tente de novo.'), findsOneWidget);
    expect(find.text('Encontros'), findsOneWidget);

    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();

    expect(pedidos, ['ch1', 'ch1']);
    expect(constelacoes, 1);
    expect(find.text('voltou'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsNothing);
  });

  testWidgets('trocar de constelação fecha a conversa, e tocar na que já está escolhida não fecha', (tester) async {
    var pedidos = 0;
    await tester.pumpWidget(
      tela(
        listar: () async => [orbita, sala],
        mensagens: ({required canal}) {
          pedidos++;
          return Future.value([fala('m1', 'Ana', 'oi')]);
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('# geral'));
    await tester.pumpAndSettle();
    expect(conversa, findsOneWidget);

    await tester.tap(tiles.at(0));
    await tester.pumpAndSettle();

    expect(conversa, findsOneWidget);
    expect(pedidos, 1);

    await tester.tap(tiles.at(1));
    await tester.pumpAndSettle();

    expect(conversa, findsNothing);
    expect(find.text('# papo'), findsOneWidget);
  });

  testWidgets('a conversa fica 20 dp à direita dos canais e vai do topo às margens de baixo e da direita', (
    tester,
  ) async {
    for (final (largura, canais) in [(800.0, 320.0), (1280.0, 320.0), (480.0, 175.0)]) {
      tester.view.physicalSize = Size(largura, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(tela(listar: () async => [orbita], tamanho: Size(largura, 600)));
      await tester.pump();
      await tester.tap(find.text('# geral'));
      await tester.pumpAndSettle();

      final cartaoDosCanais = tester.getRect(find.byType(Cartao).first);
      final area = tester.getRect(conversa);
      expect(cartaoDosCanais.width, canais, reason: 'largura $largura');
      expect(area.left, cartaoDosCanais.right + Espacos.respiroDoDialogo, reason: 'largura $largura');
      expect(area.right, largura - Espacos.margemDaJanela, reason: 'largura $largura');
      expect(area.top, Espacos.margemDaJanela, reason: 'largura $largura');
      expect(area.bottom, 600 - Espacos.margemDaJanela, reason: 'largura $largura');
      expect(tester.takeException(), isNull);
    }
  });

  group('tempo real', () {
    late AoVivoFalso aoVivo;

    setUp(() => aoVivo = AoVivoFalso());
    tearDown(() => aoVivo.eventos.close());

    MensagemAoVivo aviso(String canal, Mensagem mensagem) =>
        MensagemAoVivo(canal: canal, tipo: TipoDeAviso.nova, mensagem: mensagem);

    testWidgets('liga o fluxo uma vez ao entrar na tela e desliga e deixa de ouvir ao sair dela', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [orbita], aoVivo: aoVivo.ao));
      await tester.pump();

      expect(aoVivo.iniciadas, 1);
      expect(aoVivo.eventos.hasListener, isTrue);
      expect(aoVivo.paradas, 0);

      await tester.pumpWidget(const SizedBox());

      expect(aoVivo.paradas, 1);
      expect(aoVivo.eventos.hasListener, isFalse);
    });

    testWidgets('abrir um canal passa a acompanhá-lo, abrir outro troca e tocar no aberto não repete', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [dupla], aoVivo: aoVivo.ao));
      await tester.pump();
      expect(aoVivo.acompanhados, isEmpty);

      await tester.tap(find.text('# prosa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('# prosa').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('# avisos'));
      await tester.pumpAndSettle();

      expect(aoVivo.acompanhados, ['chA', 'chB']);
    });

    testWidgets('trocar de constelação deixa de acompanhar o canal que estava aberto', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [orbita, sala], aoVivo: aoVivo.ao));
      await tester.pump();
      await tester.tap(find.text('# geral'));
      await tester.pumpAndSettle();

      await tester.tap(tiles.at(1));
      await tester.pumpAndSettle();

      expect(aoVivo.acompanhados, ['ch1', null]);
    });

    testWidgets('mensagem ao vivo do canal aberto aparece na conversa e a de outro canal não', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [dupla], aoVivo: aoVivo.ao));
      await tester.pump();
      await tester.tap(find.text('# prosa'));
      await tester.pumpAndSettle();

      aoVivo.eventos
        ..add(aviso('chA', fala('a1', 'Ana', 'daqui mesmo')))
        ..add(aviso('chB', fala('b1', 'Beto', 'do outro canal')));
      await tester.pumpAndSettle();

      expect(find.text('daqui mesmo'), findsOneWidget);
      expect(find.text('do outro canal'), findsNothing);
    });

    testWidgets('a mensagem ao vivo do canal anterior não aparece depois de abrir outro', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [dupla], aoVivo: aoVivo.ao));
      await tester.pump();
      await tester.tap(find.text('# prosa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('# avisos'));
      await tester.pumpAndSettle();

      aoVivo.eventos
        ..add(aviso('chA', fala('a1', 'Ana', 'atrasada do A')))
        ..add(aviso('chB', fala('b1', 'Beto', 'do B')));
      await tester.pumpAndSettle();

      expect(find.text('atrasada do A'), findsNothing);
      expect(find.text('do B'), findsOneWidget);
    });

    testWidgets('mensagem ao vivo sem nenhuma conversa aberta passa sem erro', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [orbita], aoVivo: aoVivo.ao));
      await tester.pump();

      aoVivo.eventos.add(aviso('ch1', fala('m1', 'Ana', 'ninguém olhando')));
      await tester.pumpAndSettle();

      expect(find.text('ninguém olhando'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('com a conversa aberta a barra e os canais não saem do lugar', (tester) async {
    await tester.pumpWidget(tela(listar: () async => [orbita]));
    await tester.pump();
    final barra = tester.getRect(tiles.first);
    final titulo = tester.getRect(find.text('Canais'));

    await tester.tap(find.text('# geral'));
    await tester.pumpAndSettle();

    expect(tester.getRect(tiles.first), barra);
    expect(tester.getRect(find.text('Canais')), titulo);
  });
}
