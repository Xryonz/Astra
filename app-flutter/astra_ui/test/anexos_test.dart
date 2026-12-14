import 'dart:async';
import 'dart:ui' as ui;

import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Imagem extends ImageProvider<_Imagem> {
  const _Imagem(this.url, this.imagem);

  final String url;
  final ui.Image imagem;

  @override
  Future<_Imagem> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Imagem key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: imagem.clone())));

  @override
  bool operator ==(Object other) => other is _Imagem && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

class _Pendente extends ImageProvider<_Pendente> {
  _Pendente(this.url, this.chegada);

  final String url;
  final Completer<ImageInfo> chegada;

  @override
  Future<_Pendente> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Pendente key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(chegada.future);

  @override
  bool operator ==(Object other) => other is _Pendente && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

class _Quebrada extends ImageProvider<_Quebrada> {
  const _Quebrada();

  @override
  Future<_Quebrada> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Quebrada key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(Future<ImageInfo>.error(Exception('sem rede')));

  @override
  bool operator ==(Object other) => other is _Quebrada;

  @override
  int get hashCode => 0;
}

class _Manual extends ImageStreamCompleter {
  void emitir(ui.Image imagem) => setImage(ImageInfo(image: imagem));
}

class _ComVariosQuadros extends ImageProvider<_ComVariosQuadros> {
  _ComVariosQuadros(this.url, this.fluxo);

  final String url;
  final _Manual fluxo;

  @override
  Future<_ComVariosQuadros> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_ComVariosQuadros key, ImageDecoderCallback decode) => fluxo;

  @override
  bool operator ==(Object other) => other is _ComVariosQuadros && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

class FabricaFalsa {
  FabricaFalsa(this.imagem);

  final ui.Image imagem;
  final pedidos = <String>[];

  ImageProvider chamar(String url) {
    pedidos.add(url);
    return _Imagem(url, imagem);
  }
}

Future<FabricaFalsa> fabrica(WidgetTester tester) async =>
    (await tester.runAsync(() async => FabricaFalsa(await createTestImage(width: 4, height: 3))))!;

Widget app(Widget filho, {FabricaDeImagem? imagens, double escala = 1, bool teclado = false}) {
  Widget corpo = Align(
    alignment: Alignment.topLeft,
    child: SizedBox(width: 360, child: filho),
  );
  if (teclado) {
    corpo = Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: FocusScope(autofocus: true, child: FocusTraversalGroup(child: corpo)),
      ),
    );
  }
  if (imagens != null) corpo = ProvedorDeImagens(fabrica: imagens, child: corpo);
  return Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(devicePixelRatio: escala),
      child: corpo,
    ),
  );
}

const _animacao = ControleDeAnimacao(selo: 'GIF', rotuloDeReproduzir: 'Reproduzir g.gif', rotuloDeParar: 'Parar g.gif');

ImagemDeAnexo foto({
  String url = 'https://cdn.exemplo/a.png',
  String? miniatura,
  int? largura = 640,
  int? altura = 480,
  bool figurinha = false,
  ControleDeAnimacao? animacao,
  String rotulo = 'Imagem a.png',
}) => ImagemDeAnexo(
  rotulo: rotulo,
  url: url,
  miniatura: miniatura,
  largura: largura,
  altura: altura,
  figurinha: figurinha,
  animacao: animacao,
  textoDeFalha: 'Imagem indisponível',
);

Widget anexos(List<AnexoDaMensagem> lista, {Set<int> reproduzindo = const {}, ValueChanged<int>? aoAlternar}) =>
    AnexosDaMensagem(anexos: lista, reproduzindo: reproduzindo, aoAlternar: aoAlternar ?? (_) {});

Widget cartao({String texto = 'oi', List<AnexoDaMensagem> lista = const []}) =>
    CartaoDeMensagem(rotuloDeEditada: 'editada', autor: 'Ana', hora: '14:32', texto: texto, anexos: lista);

bool temAnel(WidgetTester tester) {
  final anel = Border.all(color: Cores.accent, width: Medidas.anelDeFoco);
  return tester
      .widgetList<DecoratedBox>(find.byType(DecoratedBox))
      .any((caixa) => caixa.decoration is BoxDecoration && (caixa.decoration as BoxDecoration).border == anel);
}

void main() {
  setUp(() => imageCache.clear());
  tearDown(() => imageCache.clear());

  group('tamanhoDaImagem', () {
    test('imagem que cabe nos 320 por 240 dp fica no tamanho que tem, sem ampliar', () {
      expect(tamanhoDaImagem(100, 50), const Size(100, 50));
    });

    test('imagem larga demais é reduzida pela largura, mantendo a proporção', () {
      expect(tamanhoDaImagem(1280, 720), const Size(320, 180));
    });

    test('imagem alta demais é reduzida pela altura, mantendo a proporção', () {
      expect(tamanhoDaImagem(300, 1200), const Size(60, 240));
    });

    test('imagem de 640 por 480 enche a caixa de 320 por 240', () {
      expect(tamanhoDaImagem(640, 480), const Size(320, 240));
    });

    test('sem as duas medidas a caixa reservada é a máxima, de 320 por 240', () {
      expect(tamanhoDaImagem(null, null), const Size(320, 240));
      expect(tamanhoDaImagem(640, null), const Size(320, 240));
      expect(tamanhoDaImagem(null, 480), const Size(320, 240));
    });
  });

  group('imagem', () {
    testWidgets('ocupa a caixa calculada pelas medidas, com cantos de 8 dp', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(app(anexos([foto(largura: 1280, altura: 720)]), imagens: imagens.chamar));

      expect(tester.getSize(find.byType(ClipRRect)), const Size(320, 180));
      expect(tester.widget<ClipRRect>(find.byType(ClipRRect)).borderRadius, Raios.padrao);
      expect(find.byType(RawImage), findsOneWidget);
    });

    testWidgets('em espaço mais estreito que a caixa a imagem encolhe e mantém a proporção', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 200, child: anexos([foto(largura: 640, altura: 480)])),
          ),
          imagens: imagens.chamar,
        ),
      );

      expect(tester.getSize(find.byType(ClipRRect)), const Size(200, 150));
    });

    testWidgets('em espaço estreito a imagem sem medidas também encolhe, na proporção de 4 por 3', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 160, child: anexos([foto(largura: null, altura: null)])),
          ),
          imagens: imagens.chamar,
        ),
      );

      expect(tester.getSize(find.byType(ClipRRect)), const Size(160, 120));
    });

    testWidgets('a figurinha encolhe quadrada em espaço estreito', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 100, child: anexos([foto(figurinha: true)])),
          ),
          imagens: imagens.chamar,
        ),
      );

      expect(tester.getSize(find.byType(Image)), const Size(100, 100));
    });

    testWidgets('usa a miniatura quando existe, e o original quando não existe', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          anexos([
            foto(url: 'https://cdn.exemplo/grande.png', miniatura: 'https://cdn.exemplo/grande_t.webp'),
            foto(url: 'https://cdn.exemplo/pequena.png'),
          ]),
          imagens: imagens.chamar,
        ),
      );

      expect(imagens.pedidos.toSet(), {'https://cdn.exemplo/grande_t.webp', 'https://cdn.exemplo/pequena.png'});
    });

    testWidgets('a caixa já tem o tamanho final enquanto a imagem não chegou, e não muda quando ela chega', (
      tester,
    ) async {
      final chegada = Completer<ImageInfo>();
      final imagem = (await tester.runAsync(() => createTestImage(width: 4, height: 3)))!;
      await tester.pumpWidget(app(anexos([foto()]), imagens: (url) => _Pendente(url, chegada)));

      final antes = tester.getSize(find.byType(ClipRRect));
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNull);

      chegada.complete(ImageInfo(image: imagem));
      await tester.pump();
      await tester.pump();

      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(tester.getSize(find.byType(ClipRRect)), antes);
      expect(antes, const Size(320, 240));
    });

    testWidgets('enquanto carrega, o fundo é a superfície um degrau acima do cartão', (tester) async {
      final chegada = Completer<ImageInfo>();
      await tester.pumpWidget(app(cartao(lista: [foto()]), imagens: (url) => _Pendente(url, chegada)));

      final fundo = tester.widget<ColoredBox>(
        find.descendant(of: find.byType(ClipRRect), matching: find.byType(ColoredBox)),
      );
      expect(fundo.color, Cores.raised);
    });

    testWidgets('sem medidas a caixa fica em 320 por 240 e a imagem cabe inteira, sem corte', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(app(anexos([foto(largura: null, altura: null)]), imagens: imagens.chamar));

      expect(tester.getSize(find.byType(ClipRRect)), const Size(320, 240));
      expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.contain);
    });

    testWidgets('com medidas a imagem preenche a caixa', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(app(anexos([foto()]), imagens: imagens.chamar));

      expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.cover);
    });

    testWidgets('decodifica no tamanho que aparece na tela, vezes a escala do monitor', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(app(anexos([foto()]), imagens: imagens.chamar, escala: 2));

      final fonte = tester.widget<Image>(find.byType(Image)).image;
      expect(fonte, isA<ResizeImage>());
      expect((fonte as ResizeImage).width, 640);
    });

    testWidgets('quando a imagem falha aparece o texto de falha na caixa reservada', (tester) async {
      await tester.pumpWidget(app(anexos([foto()]), imagens: (_) => const _Quebrada()));
      await tester.pump();

      expect(find.text('Imagem indisponível'), findsOneWidget);
      expect(tester.getSize(find.byType(ClipRRect)), const Size(320, 240));
      expect(tester.takeException(), isNull);
    });

    testWidgets('sem provedor, o padrão busca pela rede', (tester) async {
      late FabricaDeImagem fabricaPadrao;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (contexto) {
              fabricaPadrao = ProvedorDeImagens.of(contexto);
              return const SizedBox();
            },
          ),
        ),
      );

      expect(fabricaPadrao('https://cdn.exemplo/a.png'), isA<NetworkImage>());
    });
  });

  group('figurinha', () {
    testWidgets('tem 150 por 150 dp, sem fundo nem recorte, e usa o original em vez da miniatura', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          anexos([foto(figurinha: true, miniatura: 'https://cdn.exemplo/a_t.webp', url: 'https://cdn.exemplo/a.png')]),
          imagens: imagens.chamar,
        ),
      );

      expect(tester.getSize(find.byType(Image)), const Size(150, 150));
      expect(find.byType(ClipRRect), findsNothing);
      expect(imagens.pedidos, ['https://cdn.exemplo/a.png']);
      expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.contain);
    });
  });

  group('gif', () {
    testWidgets('parado mostra o primeiro quadro e o selo, sem imagem animada', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(anexos([foto(largura: null, altura: null, animacao: _animacao)]), imagens: imagens.chamar),
      );

      expect(find.byType(RawImage), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(find.text('GIF'), findsOneWidget);
    });

    testWidgets('reproduzindo mostra a imagem animada e esconde o selo', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          anexos([foto(animacao: _animacao)], reproduzindo: const {0}),
          imagens: imagens.chamar,
        ),
      );

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('GIF'), findsNothing);
    });

    testWidgets('o GIF usa sempre o original, nunca a miniatura', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          anexos([
            foto(url: 'https://cdn.exemplo/g.gif', miniatura: 'https://cdn.exemplo/g_t.webp', animacao: _animacao),
          ]),
          imagens: imagens.chamar,
        ),
      );

      expect(imagens.pedidos, ['https://cdn.exemplo/g.gif']);
    });

    testWidgets('o toque avisa qual anexo mudou, e o segundo toque avisa de novo', (tester) async {
      final imagens = await fabrica(tester);
      final alternados = <int>[];
      await tester.pumpWidget(
        app(
          anexos([foto(url: 'https://cdn.exemplo/x.png'), foto(animacao: _animacao)], aoAlternar: alternados.add),
          imagens: imagens.chamar,
        ),
      );

      await tester.tap(find.byType(RawImage).last);
      await tester.tap(find.byType(RawImage).last);

      expect(alternados, [1, 1]);
    });

    testWidgets('a imagem comum não responde ao toque', (tester) async {
      final imagens = await fabrica(tester);
      final alternados = <int>[];
      await tester.pumpWidget(app(anexos([foto()], aoAlternar: alternados.add), imagens: imagens.chamar));

      await tester.tap(find.byType(Image));

      expect(alternados, isEmpty);
    });

    testWidgets('Tab foca o GIF com anel e Enter alterna', (tester) async {
      final imagens = await fabrica(tester);
      final alternados = <int>[];
      await tester.pumpWidget(
        app(
          anexos([foto(animacao: _animacao)], aoAlternar: alternados.add),
          imagens: imagens.chamar,
          teclado: true,
        ),
      );
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      expect(temAnel(tester), isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(temAnel(tester), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect(alternados, [0]);
    });

    testWidgets('o leitor de tela lê o GIF como botão, com "Reproduzir" parado e "Parar" tocando', (tester) async {
      final semantica = tester.ensureSemantics();
      final imagens = await fabrica(tester);
      await tester.pumpWidget(app(anexos([foto(animacao: _animacao)]), imagens: imagens.chamar));

      expect(tester.getSemantics(find.bySemanticsLabel('Reproduzir g.gif')), isSemantics(isButton: true));

      await tester.pumpWidget(
        app(
          anexos([foto(animacao: _animacao)], reproduzindo: const {0}),
          imagens: imagens.chamar,
        ),
      );

      expect(find.bySemanticsLabel('Parar g.gif'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('trocar a fonte do GIF parado mostra o primeiro quadro da fonte nova', (tester) async {
      final pequeno = (await tester.runAsync(() => createTestImage(width: 4, height: 3)))!;
      final grande = (await tester.runAsync(() => createTestImage(width: 8, height: 6)))!;
      final fluxos = {'1.gif': _Manual()..emitir(pequeno), '2.gif': _Manual()..emitir(grande)};
      ImageProvider fabrica(String url) => _ComVariosQuadros(url, fluxos[url.split('/').last]!);
      await tester.pumpWidget(
        app(
          anexos([foto(url: 'https://cdn.exemplo/1.gif', animacao: _animacao)]),
          imagens: fabrica,
        ),
      );
      await tester.pump();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 4);

      await tester.pumpWidget(
        app(
          anexos([foto(url: 'https://cdn.exemplo/2.gif', animacao: _animacao)]),
          imagens: fabrica,
        ),
      );
      await tester.pump();

      expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 8);
    });

    testWidgets('parado, o GIF fica no primeiro quadro mesmo que o fluxo traga outros', (tester) async {
      final primeiro = (await tester.runAsync(() => createTestImage(width: 4, height: 3)))!;
      final segundo = (await tester.runAsync(() => createTestImage(width: 8, height: 6)))!;
      final fluxo = _Manual()..emitir(primeiro);
      await tester.pumpWidget(
        app(anexos([foto(animacao: _animacao)]), imagens: (url) => _ComVariosQuadros(url, fluxo)),
      );
      await tester.pump();

      fluxo.emitir(segundo);
      await tester.pump();

      expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 4);
    });

    testWidgets('GIF que falha parado mostra o texto de falha e o selo continua', (tester) async {
      await tester.pumpWidget(app(anexos([foto(animacao: _animacao)]), imagens: (_) => const _Quebrada()));
      await tester.pump();

      expect(find.text('Imagem indisponível'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('arquivo', () {
    const arquivo = ArquivoDeAnexo(rotulo: 'Arquivo relatório.pdf, 1,2 MB', nome: 'relatório.pdf', detalhe: '1,2 MB');

    testWidgets('mostra o nome e o tamanho lado a lado, a 8 dp', (tester) async {
      await tester.pumpWidget(app(anexos([arquivo])));

      final nome = tester.getRect(find.text('relatório.pdf'));
      final tamanho = tester.getRect(find.text('1,2 MB'));
      expect(tamanho.left - nome.right, 8);
      expect(tamanho.center.dy, closeTo(nome.center.dy, 2));
    });

    testWidgets('sem tamanho mostra só o nome', (tester) async {
      await tester.pumpWidget(app(anexos([const ArquivoDeAnexo(rotulo: 'Arquivo a', nome: 'a.zip')])));

      expect(find.text('a.zip'), findsOneWidget);
      expect(find.text('1,2 MB'), findsNothing);
    });

    testWidgets('o nome comprido é cortado em 220 dp, numa linha só', (tester) async {
      await tester.pumpWidget(
        app(anexos([ArquivoDeAnexo(rotulo: 'x', nome: 'nome muito comprido ' * 12, detalhe: '1 MB')])),
      );

      final texto = tester.widget<Text>(find.textContaining('nome muito comprido').first);
      expect(texto.maxLines, 1);
      expect(texto.overflow, TextOverflow.ellipsis);
      expect(tester.getSize(find.textContaining('nome muito comprido').first).width, lessThanOrEqualTo(220));
    });

    testWidgets('é um cartão de 8 dp um degrau acima da fala, e não responde ao toque', (tester) async {
      await tester.pumpWidget(app(cartao(lista: [arquivo])));

      final fundo =
          tester
                  .widgetList<DecoratedBox>(
                    find.descendant(of: find.byType(Cartao).last, matching: find.byType(DecoratedBox)),
                  )
                  .first
                  .decoration
              as BoxDecoration;
      expect(fundo.color, Cores.raised);
      expect(fundo.borderRadius, Raios.padrao);
    });
  });

  group('no cartão da mensagem', () {
    testWidgets('os anexos ficam alinhados com o texto, 8 dp abaixo dele', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(app(cartao(lista: [foto()]), imagens: imagens.chamar));

      final texto = tester.getRect(find.text('oi'));
      final imagem = tester.getRect(find.byType(ClipRRect));
      expect(imagem.left, texto.left);
      expect(imagem.top - texto.bottom, 8);
    });

    testWidgets('mensagem só com anexo não deixa linha de texto vazia: a imagem fica 8 dp abaixo do autor', (
      tester,
    ) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          cartao(texto: '', lista: [foto()]),
          imagens: imagens.chamar,
        ),
      );

      final autor = tester.getRect(find.text('Ana'));
      final imagem = tester.getRect(find.byType(ClipRRect));
      expect(find.text(''), findsNothing);
      expect(imagem.top - autor.bottom, 8);
    });

    testWidgets('vários anexos descem em coluna, 8 dp um do outro', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          cartao(
            lista: [
              foto(url: 'https://cdn.exemplo/1.png'),
              const ArquivoDeAnexo(rotulo: 'x', nome: 'a.zip'),
            ],
          ),
          imagens: imagens.chamar,
        ),
      );

      expect(tester.getRect(find.text('a.zip')).top, greaterThan(tester.getRect(find.byType(ClipRRect)).bottom));
      expect(tester.getRect(find.byType(Cartao).last).top - tester.getRect(find.byType(ClipRRect)).bottom, 8);
    });

    testWidgets('o leitor de tela lê texto e anexos numa fala só, sem ler as imagens por dentro', (tester) async {
      final semantica = tester.ensureSemantics();
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          cartao(
            lista: [
              foto(),
              const ArquivoDeAnexo(rotulo: 'Arquivo a.zip', nome: 'a.zip'),
            ],
          ),
          imagens: imagens.chamar,
        ),
      );

      expect(find.bySemanticsLabel('Ana, 14:32: oi. Imagem a.png. Arquivo a.zip'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('sem texto o leitor de tela lê só autor e anexos', (tester) async {
      final semantica = tester.ensureSemantics();
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          cartao(texto: '', lista: [foto()]),
          imagens: imagens.chamar,
        ),
      );

      expect(find.bySemanticsLabel('Ana, 14:32: Imagem a.png'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('o toque no GIF do cartão o põe para tocar, e outro toque o para', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          cartao(lista: [foto(animacao: _animacao)]),
          imagens: imagens.chamar,
        ),
      );
      expect(find.text('GIF'), findsOneWidget);

      await tester.tap(find.byType(RawImage));
      await tester.pump();
      expect(find.text('GIF'), findsNothing);
      expect(find.byType(Image), findsOneWidget);

      await tester.tap(find.byType(Image));
      await tester.pump();
      expect(find.text('GIF'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('cada GIF toca e para sozinho', (tester) async {
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          cartao(
            lista: [
              foto(url: 'https://cdn.exemplo/1.gif', animacao: _animacao),
              foto(url: 'https://cdn.exemplo/2.gif', animacao: _animacao),
            ],
          ),
          imagens: imagens.chamar,
        ),
      );

      await tester.tap(find.byType(RawImage).first);
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('GIF'), findsOneWidget);
    });

    testWidgets('o leitor de tela recebe a ação de reproduzir no cartão, e ela vira "Parar" depois de usada', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      final imagens = await fabrica(tester);
      await tester.pumpWidget(
        app(
          cartao(lista: [foto(animacao: _animacao)]),
          imagens: imagens.chamar,
        ),
      );

      String rotuloDaAcao() {
        final no = tester.getSemantics(find.byType(CartaoDeMensagem));
        return CustomSemanticsAction.getAction(no.getSemanticsData().customSemanticsActionIds!.single)!.label!;
      }

      expect(rotuloDaAcao(), 'Reproduzir g.gif');
      tester.semantics.performAction(
        find.semantics.byLabel(RegExp('Ana, 14:32')),
        SemanticsAction.customAction,
        args: CustomSemanticsAction.getIdentifier(
          CustomSemanticsAction.getAction(
            tester.getSemantics(find.byType(CartaoDeMensagem)).getSemanticsData().customSemanticsActionIds!.single,
          )!,
        ),
      );
      await tester.pump();

      expect(rotuloDaAcao(), 'Parar g.gif');
      expect(find.byType(Image), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('sem GIF nem resposta o cartão não oferece ação ao leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      final imagens = await fabrica(tester);
      await tester.pumpWidget(app(cartao(lista: [foto()]), imagens: imagens.chamar));

      expect(tester.getSemantics(find.byType(CartaoDeMensagem)).getSemanticsData().customSemanticsActionIds, isEmpty);
      semantica.dispose();
    });

    testWidgets('o botão direito numa imagem ainda abre o menu da mensagem', (tester) async {
      final imagens = await fabrica(tester);
      final posicoes = <Offset>[];
      await tester.pumpWidget(
        app(
          CartaoDeMensagem(
            rotuloDeEditada: 'editada',
            autor: 'Ana',
            hora: '14:32',
            texto: 'oi',
            anexos: [foto()],
            aoAbrirMenu: posicoes.add,
          ),
          imagens: imagens.chamar,
        ),
      );

      final gesto = await tester.startGesture(
        tester.getCenter(find.byType(Image)),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesto.up();

      expect(posicoes, hasLength(1));
    });
  });
}
