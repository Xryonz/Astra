import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astra_app/api_de_anexos.dart' show ApiDeAnexos, ArquivoEscolhido;
import 'package:astra_app/aplicativo.dart';
import 'package:astra_app/busca/dialogo_da_busca.dart' show CorpoDaBusca;
import 'package:astra_app/conversa.dart' show ColunaDaConversa;
import 'package:astra_app/edicao_do_perfil.dart' show EdicaoDoPerfil;
import 'package:astra_app/fixadas/linha_da_fixada.dart' show LinhaDaFixada;
import 'package:astra_app/foto_do_perfil.dart' show FotoDoPerfil;
import 'package:astra_app/l10n/textos.dart' show lookupTextos;
import 'package:astra_app/preferencias.dart' show AjustesDePreferencias, preferenciasPadrao;
import 'package:astra_app/seletor/dialogo_do_seletor.dart' show AbaDoSeletor;
import 'package:astra_app/src/rust/api/anexos.dart' show AnexoDoOriginal;
import 'package:astra_app/src/rust/api/busca.dart' show buscarMensagens;
import 'package:astra_app/src/rust/api/constelacoes.dart';
import 'package:astra_app/src/rust/api/conta.dart';
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show obterPerfilEditavel;
import 'package:astra_app/src/rust/api/emojis_recentes.dart' show listarEmojisRecentes, registrarEmojiRecente;
import 'package:astra_app/src/rust/api/fixadas.dart' show desafixarMensagem, fixarMensagem, listarFixadas;
import 'package:astra_app/src/rust/api/gifs.dart'
    show Gif, enviarGifNoCanal, enviarGifNoSussurro, gifsDisponiveis, listarGifs;
import 'package:astra_app/src/rust/api/inicio.dart' show versaoDoAplicativo;
import 'package:astra_app/src/rust/api/membros.dart';
import 'package:astra_app/src/rust/api/mensagens.dart';
import 'package:astra_app/src/rust/api/preferencias.dart';
import 'package:astra_app/src/rust/api/sessao.dart';
import 'package:astra_app/src/rust/api/sussurros.dart';
import 'package:astra_app/src/rust/api/tema_da_conta.dart' show enviarTemaParaAConta;
import 'package:astra_app/src/rust/frb_generated.dart';
import 'package:astra_app/tela_de_entrada.dart';
import 'package:astra_ui/astra_ui.dart'
    show
        AreaDeRecorte,
        Botao,
        BotaoIcone,
        Cartao,
        CartaoDeMensagem,
        CelulaDeImagem,
        Cores,
        FaixaDoPerfil,
        ItemDaBarra,
        ItemDeLista,
        LinhaDeChave,
        Medidas,
        MiniCartaoDeReferencia,
        PainelDeAbas,
        PlacaDeCor,
        Segmentos,
        Tema,
        TemaNoContexto;
import 'package:flutter/foundation.dart' show consolidateHttpClientResponseBytes;
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _limite = Duration(seconds: 30);
const _paraVencerOAcesso = Duration(seconds: 4);
const _paraTerminarASaida = Duration(seconds: 2);
const _paraConectarAoVivo = Duration(seconds: 3);
const _paraOServidorDerrubar = Duration(milliseconds: 150);

Future<void> aguardar(WidgetTester tester, Finder procurado) async {
  final fim = DateTime.now().add(_limite);
  while (DateTime.now().isBefore(fim)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (procurado.evaluate().isNotEmpty) return;
  }
  final naTela = tester.widgetList<Text>(find.byType(Text)).map((texto) => texto.data).toList();
  fail('Não apareceu em ${_limite.inSeconds} s: $procurado. Na tela: $naTela');
}

Future<void> aguardarAusente(WidgetTester tester, Finder procurado) async {
  final fim = DateTime.now().add(_limite);
  while (DateTime.now().isBefore(fim)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (procurado.evaluate().isEmpty) return;
  }
  fail('Continuou na tela por ${_limite.inSeconds} s: $procurado');
}

Future<void> abrirMenuDaMensagem(WidgetTester tester, String texto) async {
  await tester.tapAt(tester.getCenter(find.text(texto)), buttons: kSecondaryMouseButton);
  await tester.pump();
}

Future<void> abrirGeral(WidgetTester tester) async {
  await tester.pumpWidget(const Aplicativo());
  await aguardar(tester, find.text('E-mail'));
  await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
  await aguardar(tester, find.text('# geral'));
  await tester.tap(find.text('# geral'));
  await tester.pump();
  await aguardarAusente(tester, find.text('Carregando mensagens…'));
}

Future<void> ctrlF(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
  await tester.pump();
}

Finder get campoDaBusca => find.descendant(of: find.byType(CorpoDaBusca), matching: find.byType(EditableText));

Future<void> enviarPelaCaixa(WidgetTester tester, String texto) async {
  await tester.tap(find.byType(EditableText));
  await tester.enterText(find.byType(EditableText), '  $texto  ');
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await aguardar(tester, find.text(texto));
}

Future<Canal> canalGeral(WidgetTester tester) async {
  final constelacoes = await tester.runAsync(listarConstelacoes);
  return constelacoes!.first.grupos.expand((grupo) => grupo.canais).firstWhere((canal) => canal.nome == 'geral');
}

Future<List<Mensagem>> ultimasDoGeral(WidgetTester tester) async {
  final geral = await canalGeral(tester);
  return (await tester.runAsync(() => listarMensagens(canal: geral.id)))!.mensagens;
}

Future<void> preencherEEntrar(WidgetTester tester, {required String email, required String senha}) async {
  await tester.enterText(find.byType(EditableText).first, email);
  await tester.enterText(find.byType(EditableText).last, senha);
  await tester.pump();
  await tester.tap(find.text('Entrar'));
}

String identificadorDoAparelho(String vaga) {
  final casa = Platform.environment['HOME'] ?? '';
  final base = Platform.environment['XDG_DATA_HOME'] ?? '$casa/.local/share';
  return File('$base/astra-flutter-teste$vaga/aparelho').readAsStringSync().trim();
}

Future<String> guardadoNoCofre(String vaga) async {
  final resultado = await Process.run('secret-tool', ['lookup', 'service', 'astra', 'account', 'teste$vaga']);
  return (resultado.stdout as String).trim();
}

Future<int> postar(String url, {Map<String, String> cabecalhos = const {}, Object? corpo}) async {
  final cliente = HttpClient();
  try {
    final pedido = await cliente.postUrl(Uri.parse(url));
    pedido.headers.contentType = ContentType.json;
    cabecalhos.forEach(pedido.headers.set);
    if (corpo != null) pedido.write(jsonEncode(corpo));
    final resposta = await pedido.close();
    await resposta.drain<void>();
    return resposta.statusCode;
  } finally {
    cliente.close();
  }
}

Future<Object?> pedirJson(String metodo, String url, {String? token, Object? corpo}) async {
  final cliente = HttpClient();
  try {
    final pedido = await cliente.openUrl(metodo, Uri.parse(url));
    pedido.headers.contentType = ContentType.json;
    pedido.headers.set('x-device-id', 'aparelho-da-outra-pessoa');
    if (token != null) pedido.headers.set('authorization', 'Bearer $token');
    if (corpo != null) pedido.write(jsonEncode(corpo));
    final resposta = await pedido.close();
    return jsonDecode(await utf8.decoder.bind(resposta).join());
  } finally {
    cliente.close();
  }
}

Future<String> acessoDe(String email, String servidor) async {
  final entrada = await pedirJson(
    'POST',
    '$servidor/api/auth/login',
    corpo: {'email': email, 'password': 'Senha1234'},
  ) as Map<String, dynamic>;
  return (entrada['data'] as Map<String, dynamic>)['accessToken'] as String;
}

Future<String> acessoDaOutra(String servidor) => acessoDe('outra@exemplo.com', servidor);

Future<Object?> comoOutra(String metodo, {String? mensagem, String sufixo = '', Object? corpo}) async {
  final servidor = Platform.environment['ASTRA_API']!;
  final acesso = await acessoDaOutra(servidor);
  final constelacoes = (await pedirJson('GET', '$servidor/api/servers', token: acesso) as Map<String, dynamic>)['data'];
  final geral = [
    for (final constelacao in constelacoes as List<dynamic>)
      for (final canal in (constelacao as Map<String, dynamic>)['channels'] as List<dynamic>)
        if ((canal as Map<String, dynamic>)['name'] == 'geral') canal['id'] as String,
  ].first;
  final fim = mensagem == null ? '' : '/$mensagem';
  return pedirJson(metodo, '$servidor/api/channels/$geral/messages$fim$sufixo', token: acesso, corpo: corpo);
}

Future<Object?> noSussurroDe(String email, String metodo, {String? mensagem, Object? corpo}) async {
  final servidor = Platform.environment['ASTRA_API']!;
  final acesso = await acessoDe(email, servidor);
  final conversas = (await pedirJson('GET', '$servidor/api/dm', token: acesso) as Map<String, dynamic>)['data'];
  final comPessoa = [
    for (final conversa in conversas as List<dynamic>)
      if (((conversa as Map<String, dynamic>)['otherUser'] as Map<String, dynamic>)['username'] == 'pessoa')
        conversa['id'] as String,
  ].first;
  final fim = mensagem == null ? '' : '/$mensagem';
  return pedirJson(metodo, '$servidor/api/dm/$comPessoa/messages$fim', token: acesso, corpo: corpo);
}

Future<Object?> noSussurroComoOutra(String metodo, {String? mensagem, Object? corpo}) =>
    noSussurroDe('outra@exemplo.com', metodo, mensagem: mensagem, corpo: corpo);

Future<void> sussurrarComoTerceira(String texto) async {
  await noSussurroDe('terceira@exemplo.com', 'POST', corpo: {'content': texto});
}

Future<String> sussurrarComoOutra(String texto, {List<Map<String, Object>> anexos = const []}) async {
  final resposta = await noSussurroComoOutra(
    'POST',
    corpo: {'content': texto, if (anexos.isNotEmpty) 'attachments': anexos},
  ) as Map<String, dynamic>;
  return (resposta['data'] as Map<String, dynamic>)['id'] as String;
}

Future<void> apagarSussurroComoOutra(String mensagem) async {
  await noSussurroComoOutra('DELETE', mensagem: mensagem);
}

Future<void> mudarPerfilDaOutra(Map<String, Object?> corpo) async {
  final servidor = Platform.environment['ASTRA_API']!;
  final acesso = await acessoDaOutra(servidor);
  await pedirJson('PATCH', '$servidor/api/profile', token: acesso, corpo: corpo);
}

Future<void> trocarFotoDaOutra(String arquivo) async {
  final servidor = Platform.environment['ASTRA_API']!;
  final acesso = await acessoDaOutra(servidor);
  final enviada = await pedirJson(
    'POST',
    '$servidor/api/profile/foto',
    token: acesso,
    corpo: {
      'imagem': 'data:image/jpeg;base64,${base64Encode(File(arquivo).readAsBytesSync())}',
      'recorte': {'x': 0, 'y': 0, 'lado': 20},
    },
  ) as Map<String, dynamic>;
  await mudarPerfilDaOutra({'avatarUrl': (enviada['data'] as Map<String, dynamic>)['url']});
}

Future<void> devolverPerfilDaOutra() => mudarPerfilDaOutra({
  'displayName': 'Outra Pessoa',
  'avatarUrl': null,
  'bannerUrl': null,
  'bannerColor': null,
  'bannerScale': 100,
  'bannerPositionY': 50,
});

Finder get botaoDosSussurros =>
    find.byWidgetPredicate((widget) => widget is ItemDaBarra && widget.rotulo == 'Sussurros');

Future<void> abrirSussurros(WidgetTester tester) async {
  await tester.pumpWidget(const Aplicativo());
  await aguardar(tester, find.text('E-mail'));
  await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
  await aguardar(tester, find.text('# geral'));
  await tester.tap(botaoDosSussurros);
  await aguardar(tester, find.text('Outra Pessoa'));
}

Future<List<Mensagem>> mensagensDoSussurro(WidgetTester tester, String com) async {
  final conversa = (await tester.runAsync(listarSussurros))!.firstWhere((sussurro) => sussurro.com == com);
  return (await tester.runAsync(() => listarMensagensDoSussurro(conversa: conversa.id)))!.mensagens;
}

Finder naLista(String texto) => find.descendant(of: find.byType(CartaoDeMensagem), matching: find.text(texto));

File arquivoTemporario(String nome, String conteudo) {
  final pasta = Directory.systemTemp.createTempSync('astra-e2e-anexo');
  addTearDown(() => pasta.deleteSync(recursive: true));
  return File('${pasta.path}/$nome')..writeAsStringSync(conteudo);
}

String fixtura(String nome) => '${Platform.environment['ASTRA_FIXTURAS']}/$nome';

Future<ui.Image> baixarImagem(String url) async {
  final cliente = HttpClient();
  try {
    final resposta = await (await cliente.getUrl(Uri.parse(url))).close();
    expect(resposta.statusCode, 200);
    final codec = await ui.instantiateImageCodec(await consolidateHttpClientResponseBytes(resposta));
    return (await codec.getNextFrame()).image;
  } finally {
    cliente.close();
  }
}

Future<List<List<int>>> coresDaFoto(String url, List<(double, double)> pontos) async {
  final imagem = await baixarImagem(url);
  expect(imagem.width, imagem.height);
  final dados = (await imagem.toByteData())!;
  return [
    for (final (x, y) in pontos)
      [
        for (var canal = 0; canal < 3; canal++)
          dados.getUint8(((y * imagem.height).floor() * imagem.width + (x * imagem.width).floor()) * 4 + canal),
      ],
  ];
}

bool ehAzul(List<int> cor) => cor[2] > 150 && cor[0] < 90 && cor[1] < 90;

bool ehVermelho(List<int> cor) => cor[0] > 150 && cor[2] < 90 && cor[1] < 90;

Future<void> entrarNoPerfilComFoto(WidgetTester tester, FotoDoPerfil foto) async {
  final textos = lookupTextos(const Locale('pt'));
  await tester.pumpWidget(Aplicativo(edicaoDoPerfil: EdicaoDoPerfil(foto: foto)));
  await aguardar(tester, find.text('E-mail'));
  await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
  await aguardar(tester, find.text('# geral'));
  await tester.tap(find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == textos.configuracoesTitulo));
  await aguardar(
    tester,
    find.byWidgetPredicate(
      (item) => item is Botao && item.texto == textos.configuracoesPerfilTrocarFoto && item.aoToque != null,
    ),
  );
}

Future<void> escolherEEnquadrar(WidgetTester tester, {Offset arrasto = Offset.zero}) async {
  final textos = lookupTextos(const Locale('pt'));
  await tester.tap(find.widgetWithText(Botao, textos.configuracoesPerfilTrocarFoto));
  await aguardar(tester, find.byType(AreaDeRecorte));
  await tester.pump(const Duration(milliseconds: 500));
  if (arrasto != Offset.zero) {
    await tester.drag(find.byType(AreaDeRecorte), arrasto);
    await tester.pump();
  }
  await tester.tap(find.widgetWithText(Botao, textos.configuracoesPerfilSalvar).last);
  await aguardarAusente(tester, find.byType(AreaDeRecorte));
  await aguardar(tester, find.widgetWithText(Botao, textos.configuracoesPerfilRemoverFoto));
}

Future<void> removerFotoESair(WidgetTester tester) async {
  final textos = lookupTextos(const Locale('pt'));
  await tester.tap(find.widgetWithText(Botao, textos.configuracoesPerfilRemoverFoto));
  await aguardarAusente(tester, find.widgetWithText(Botao, textos.configuracoesPerfilRemoverFoto));
  expect((await tester.runAsync(obterPerfilEditavel))!.avatar, isNull);
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await aguardarAusente(tester, find.byType(PainelDeAbas));
  await tester.tap(find.text('Sair'));
  await aguardar(tester, find.text('E-mail'));
}

Aplicativo aplicativoQueEscolhe(List<File> arquivos) => Aplicativo(
  anexos: ApiDeAnexos(
    selecionar: () async => [
      for (final arquivo in arquivos)
        ArquivoEscolhido(
          caminho: arquivo.path,
          nome: arquivo.path.split('/').last,
          tamanho: arquivo.lengthSync(),
        ),
    ],
  ),
);

Future<void> entrarNoGeralComArquivos(WidgetTester tester, List<File> arquivos) async {
  await tester.pumpWidget(aplicativoQueEscolhe(arquivos));
  await aguardar(tester, find.text('E-mail'));
  await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
  await aguardar(tester, find.text('# geral'));
  await tester.tap(find.text('# geral'));
  await aguardar(tester, find.text('Escreva em #geral…'));
}

Future<void> anexarEEnviar(WidgetTester tester, String texto) async {
  await tester.tap(find.widgetWithText(Botao, 'Anexar'));
  await tester.pump();
  await tester.enterText(find.byType(EditableText), texto);
  await tester.pump();
  await tester.tap(find.widgetWithText(Botao, 'Enviar'));
}

String arquivoDoServidor(String nome) => '${Platform.environment['ASTRA_API']}/arquivos/$nome';

Map<String, Object> imagemDoServidor() => {
  'url': arquivoDoServidor('e2e.png'),
  'thumbUrl': arquivoDoServidor('e2e.png'),
  'type': 'image/png',
  'name': 'e2e.png',
  'size': 80,
  'width': 16,
  'height': 12,
};

Map<String, Object> gifDoServidor() => {
  'url': arquivoDoServidor('e2e.gif'),
  'type': 'image/gif',
  'name': 'e2e.gif',
  'size': 43,
};

Map<String, Object> relatorioDoServidor() => {
  'url': arquivoDoServidor('relatorio.pdf'),
  'type': 'application/pdf',
  'name': 'relatorio.pdf',
  'size': 2048,
};

Future<String> falarComoOutra(String texto, {List<Map<String, Object>> anexos = const []}) async {
  final resposta = await comoOutra(
    'POST',
    corpo: {'content': texto, if (anexos.isNotEmpty) 'attachments': anexos},
  ) as Map<String, dynamic>;
  return (resposta['data'] as Map<String, dynamic>)['id'] as String;
}

Future<void> editarComoOutra(String mensagem, String texto) async {
  await comoOutra('PATCH', mensagem: mensagem, corpo: {'content': texto});
}

Future<void> apagarComoOutra(String mensagem) async {
  await comoOutra('DELETE', mensagem: mensagem);
}

Future<void> pedirParaDerrubarAsConexoes(String gatilho) async {
  File(gatilho).writeAsStringSync('');
  while (File(gatilho).existsSync()) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  await Future<void>.delayed(_paraOServidorDerrubar);
}

Future<void> pedirParaMudarAPresenca(String gatilho, String estado) async {
  File(gatilho).writeAsStringSync(estado);
  while (File(gatilho).existsSync()) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

List<String> ordemDosMembros(
  WidgetTester tester, {
  List<String> nomes = const ['Pessoa de Teste', 'Outra Pessoa', 'Terceira Pessoa'],
}) {
  final topos = {for (final nome in nomes) nome: tester.getRect(find.text(nome)).top};
  return topos.keys.toList()..sort((a, b) => topos[a]!.compareTo(topos[b]!));
}

Future<int> entrarDeOutroLugar({required String servidor, required String aparelho}) => postar(
  '$servidor/api/auth/login',
  cabecalhos: {'x-device-id': aparelho},
  corpo: {'email': 'pessoa@exemplo.com', 'password': 'Senha1234'},
);

Future<int> renovarComEsteToken({required String servidor, required String token}) =>
    postar('$servidor/api/auth/refresh', cabecalhos: {'authorization': 'Bearer $token'});

Future<ErroDeAcesso?> erroAoAtualizarOPerfil() async {
  try {
    await atualizarPerfil();
    return null;
  } on ErroDeAcesso catch (erro) {
    return erro;
  }
}

Future<ErroDeAcesso?> erroAoEnviar(String canal, String conteudo) async {
  try {
    await enviarMensagem(canal: canal, conteudo: conteudo);
    return null;
  } on ErroDeAcesso catch (erro) {
    return erro;
  }
}

Future<ErroDeAcesso?> erroAoEditar(String canal, String mensagem, String conteudo) async {
  try {
    await editarMensagem(canal: canal, mensagem: mensagem, conteudo: conteudo);
    return null;
  } on ErroDeAcesso catch (erro) {
    return erro;
  }
}

Future<ErroDeAcesso?> erroAoApagar(String canal, String mensagem) async {
  try {
    await apagarMensagem(canal: canal, mensagem: mensagem);
    return null;
  } on ErroDeAcesso catch (erro) {
    return erro;
  }
}

List<String> textosDosMiniCartoes(WidgetTester tester) => [
  for (final linha in tester.widgetList<RichText>(
    find.descendant(of: find.byType(MiniCartaoDeReferencia), matching: find.byType(RichText)),
  ))
    linha.text.toPlainText(),
];

String miniCartaoDa(WidgetTester tester, String texto) => tester
    .widget<RichText>(
      find.descendant(
        of: find.descendant(of: cartaoDaMensagem(texto), matching: find.byType(MiniCartaoDeReferencia)),
        matching: find.byType(RichText),
      ),
    )
    .text
    .toPlainText();

Finder cartaoDaMensagem(String texto) => find.ancestor(of: find.text(texto), matching: find.byType(CartaoDeMensagem));

Color? fundoDoCartao(WidgetTester tester, String texto) {
  final cartao = find.descendant(of: cartaoDaMensagem(texto), matching: find.byType(Cartao)).first;
  final caixa = tester.widget<DecoratedBox>(find.descendant(of: cartao, matching: find.byType(DecoratedBox)).first);
  return (caixa.decoration as BoxDecoration).color;
}

Future<void> aguardarFundo(WidgetTester tester, String texto, Color esperado) async {
  final fim = DateTime.now().add(_limite);
  while (fundoDoCartao(tester, texto) != esperado) {
    if (!DateTime.now().isBefore(fim)) fail('O cartão de "$texto" não ficou em $esperado em ${_limite.inSeconds} s');
    await tester.pump(const Duration(milliseconds: 50));
  }
}

bool imagemDesenhada(WidgetTester tester, Finder dentro) => tester
    .widgetList<RawImage>(find.descendant(of: dentro, matching: find.byType(RawImage)))
    .any((desenho) => desenho.image != null);

bool figurinhaDesenhada(WidgetTester tester) => find
    .descendant(of: find.byType(ColunaDaConversa), matching: find.byType(RawImage))
    .evaluate()
    .any(
      (elemento) =>
          (elemento.widget as RawImage).image != null &&
          (elemento.renderObject! as RenderBox).size == const Size.square(Medidas.figurinha),
    );

Future<void> aguardarFigurinha(WidgetTester tester) async {
  final fim = DateTime.now().add(_limite);
  while (!figurinhaDesenhada(tester)) {
    if (!DateTime.now().isBefore(fim)) fail('A figurinha não foi desenhada em ${_limite.inSeconds} s');
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> aguardarImagem(WidgetTester tester, Finder dentro) async {
  final fim = DateTime.now().add(_limite);
  while (!imagemDesenhada(tester, dentro)) {
    if (!DateTime.now().isBefore(fim)) fail('A imagem não foi desenhada em ${_limite.inSeconds} s: $dentro');
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<String> criarFigurinhaDaConstelacao(String constelacao, String nome) async {
  final servidor = Platform.environment['ASTRA_API']!;
  final acesso = await acessoDe('pessoa@exemplo.com', servidor);
  final criada = await pedirJson(
    'POST',
    '$servidor/api/stickers/$constelacao',
    token: acesso,
    corpo: {'name': nome, 'url': arquivoDoServidor('e2e.png'), 'width': 16, 'height': 12},
  ) as Map<String, dynamic>;
  return criada['id'] as String;
}

Future<void> removerFigurinhaDaConstelacao(String constelacao, String figurinha) async {
  final servidor = Platform.environment['ASTRA_API']!;
  final acesso = await acessoDe('pessoa@exemplo.com', servidor);
  await pedirJson('DELETE', '$servidor/api/stickers/$constelacao/$figurinha', token: acesso);
}

Future<ErroDeAcesso?> erroAoListarGifs() async {
  try {
    await listarGifs();
    return null;
  } on ErroDeAcesso catch (erro) {
    return erro;
  }
}

Future<ErroDeAcesso?> erroAoEnviarGif(String canal, Gif gif) async {
  try {
    await enviarGifNoCanal(canal: canal, gif: gif);
    return null;
  } on ErroDeAcesso catch (erro) {
    return erro;
  }
}

Gif gifDoGiphy({String url = 'https://media.giphy.com/media/e2e/giphy.gif'}) => Gif(
  id: 'e2e',
  titulo: 'gato dançando',
  miniatura: 'https://media.giphy.com/media/e2e/200.gif',
  url: url,
  largura: 480,
  altura: 270,
  tamanho: BigInt.from(12345),
);

Finder get alfineteDasFixadas =>
    find.byWidgetPredicate((widget) => widget is BotaoIcone && widget.rotulo == 'Mensagens fixadas');

Finder get botaoDoSeletor =>
    find.byWidgetPredicate((widget) => widget is BotaoIcone && widget.rotulo == 'GIF e figurinhas');

Finder botaoDoKit(String rotulo) => find.byWidgetPredicate((widget) => widget is BotaoIcone && widget.rotulo == rotulo);

Finder get botaoDeEmoji => botaoDoKit('Emojis');

Finder celulaDoSeletor(String rotulo) =>
    find.byWidgetPredicate((widget) => widget is CelulaDeImagem && widget.rotulo == rotulo);

Future<ErroDeAcesso?> erroAoListarMensagens(String canal) async {
  try {
    await listarMensagens(canal: canal);
    return null;
  } on ErroDeAcesso catch (erro) {
    return erro;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final servidor = Platform.environment['ASTRA_API'] ?? '';
    final vaga = Platform.environment['ASTRA_MULTI'] ?? '';
    if (!servidor.startsWith('http://127.0.0.1') || vaga.isEmpty) {
      fail(
        'Este teste só roda contra uma API local e numa vaga de teste: ASTRA_API=http://127.0.0.1:<porta> ASTRA_MULTI=<vaga>',
      );
    }
    await RustLib.init();
    await initializeDateFormatting('pt');
  });

  testWidgets('entrar, restaurar a sessão guardada no cofre e sair, com a API real', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    expect(usuarioAtual(), isNull);

    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'senha-errada');
    await aguardar(tester, find.text(mensagemDoErro(lookupTextos(const Locale('pt')), ErroDeAcesso.credenciais)));
    expect(usuarioAtual(), isNull);

    await tester.tap(find.byType(EditableText).last);
    await tester.pump();
    await tester.enterText(find.byType(EditableText).last, 'Senha1234');
    await tester.pump();
    await tester.tap(find.text('Entrar'));
    await aguardar(tester, find.bySemanticsLabel('Conectado como Pessoa de Teste'));
    expect(usuarioAtual()?.username, 'pessoa');

    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.bySemanticsLabel('Conectado como Pessoa de Teste'));

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
    expect(usuarioAtual(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    expect(find.bySemanticsLabel('Conectado como Pessoa de Teste'), findsNothing);
    semantica.dispose();
  });

  testWidgets('depois de entrar a tela mostra as constelações reais da pessoa, na ordem da API', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.bySemanticsLabel('Órbita, 3 membros · 1 online'));

    final orbita = find.bySemanticsLabel('Órbita, 3 membros · 1 online');
    final sala = find.bySemanticsLabel('sala dos três, 1 membro · 0 online');
    expect(find.text('Carregando constelações…'), findsNothing);
    expect(sala, findsOneWidget);
    expect(find.text('Ó'), findsOneWidget);
    final daSala = find.byWidgetPredicate(
      (widget) => widget is ItemDaBarra && widget.rotulo.startsWith('sala dos três'),
    );
    expect(find.descendant(of: daSala, matching: find.text('S')), findsOneWidget);
    expect(find.descendant(of: botaoDosSussurros, matching: find.text('S')), findsOneWidget);
    expect(tester.getTopLeft(orbita).dy, lessThan(tester.getTopLeft(sala).dy));

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
    semantica.dispose();
  });

  testWidgets('a primeira constelação mostra os canais reais agrupados e tocar noutra troca a lista', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));

    double alto(String texto) => tester.getTopLeft(find.text(texto)).dy;
    expect(find.text('Canais'), findsOneWidget);
    expect(find.text('voz · Sala de estar'), findsOneWidget);
    final emOrdem = ['# geral', 'Encontros', 'voz · Sala de estar', 'Conversas', '# papo', '# avisos'];
    expect(emOrdem.map(alto).toList(), orderedEquals([...emOrdem.map(alto)]..sort()));

    await tester.tap(find.bySemanticsLabel(RegExp('^sala dos três')));
    await tester.pump();

    expect(find.text('Esta constelação ainda não tem canais.'), findsOneWidget);
    expect(find.text('# geral'), findsNothing);

    await tester.tap(find.bySemanticsLabel(RegExp('^Órbita')));
    await tester.pump();

    expect(find.text('# geral'), findsOneWidget);
    expect(find.text('Esta constelação ainda não tem canais.'), findsNothing);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
    semantica.dispose();
  });

  testWidgets('o núcleo lê as mensagens reais de um canal na ordem do servidor e recusa as de canal alheio', (
    tester,
  ) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));

    final constelacoes = await tester.runAsync(listarConstelacoes);
    final geral = constelacoes!.first.grupos
        .expand((grupo) => grupo.canais)
        .firstWhere((canal) => canal.nome == 'geral');
    final lidas = (await tester.runAsync(() => listarMensagens(canal: geral.id)))?.mensagens;
    final recusa = await tester.runAsync(() => erroAoListarMensagens('canal-fechado'));

    expect(lidas!.map((mensagem) => (mensagem.autor, mensagem.conteudo)), [
      ('Pessoa de Teste', 'bom dia'),
      ('Outra Pessoa', 'oi, tudo bem?'),
      ('Pessoa de Teste', 'tudo'),
    ]);
    final horas = lidas.map((mensagem) => DateTime.parse(mensagem.criadaEm)).toList();
    expect(horas, orderedEquals([...horas]..sort()));
    expect(recusa, ErroDeAcesso.servidor);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('tocar no canal mostra na tela as mensagens reais, do mais antigo ao mais novo, com hora e dia', (
    tester,
  ) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));

    await tester.tap(find.text('# geral'));
    await aguardar(tester, find.text('oi, tudo bem?'));

    expect(find.text('bom dia'), findsOneWidget);
    expect(find.text('tudo'), findsOneWidget);
    final naConversa = find.byType(ColunaDaConversa);
    expect(find.descendant(of: naConversa, matching: find.text('Pessoa de Teste')), findsNWidgets(2));
    expect(find.descendant(of: naConversa, matching: find.text('Outra Pessoa')), findsOneWidget);
    expect(find.text('hoje'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d{2}:\d{2}$')), findsNWidgets(3));
    final alturas = [
      for (final texto in ['bom dia', 'oi, tudo bem?', 'tudo']) tester.getTopLeft(find.text(texto)).dy,
    ];
    expect(alturas, orderedEquals([...alturas]..sort()));
    expect(alturas.toSet().length, 3);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('rolando para cima a conversa traz as páginas anteriores do servidor sem repetir nem pular nenhuma', (
    tester,
  ) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# avisos'));

    await tester.tap(find.text('# avisos'));
    await aguardar(tester, find.text('aviso 69'));
    expect(find.text('aviso 0'), findsNothing);

    final lista = find.descendant(of: find.byType(ColunaDaConversa), matching: find.byType(CustomScrollView));
    final vistas = <String>{};
    for (var volta = 0; volta < 80 && !vistas.contains('aviso 0'); volta++) {
      final naTela = tester
          .widgetList<Text>(find.byType(Text))
          .map((texto) => texto.data ?? '')
          .where((texto) => texto.startsWith('aviso '))
          .toList();
      expect(naTela.toSet().length, naTela.length, reason: 'repetida na tela: $naTela');
      vistas.addAll(naTela);
      await tester.drag(lista, const Offset(0, 300));
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(vistas, {for (var i = 0; i < 70; i++) 'aviso $i'});

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('com o acesso vencido o núcleo renova sozinho e troca o token guardado no cofre', (tester) async {
    final vaga = Platform.environment['ASTRA_MULTI']!;
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('Sair'));

    await tester.runAsync(() => Future<void>.delayed(_paraVencerOAcesso));
    final antes = await tester.runAsync(() => guardadoNoCofre(vaga));
    final usuario = await tester.runAsync(atualizarPerfil);
    final depois = await tester.runAsync(() => guardadoNoCofre(vaga));

    expect(usuario?.username, 'pessoa');
    expect(antes, isNotEmpty);
    expect(depois, isNotEmpty);
    expect(depois, isNot(antes));

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('sessão derrubada por outro login do mesmo aparelho devolve a tela à entrada', (tester) async {
    final servidor = Platform.environment['ASTRA_API']!;
    final vaga = Platform.environment['ASTRA_MULTI']!;
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('Sair'));

    final status = await tester.runAsync(
      () => entrarDeOutroLugar(servidor: servidor, aparelho: identificadorDoAparelho(vaga)),
    );
    expect(status, 200);
    await tester.runAsync(() => Future<void>.delayed(_paraVencerOAcesso));
    expect(await tester.runAsync(erroAoAtualizarOPerfil), ErroDeAcesso.credenciais);

    await aguardar(tester, find.text('E-mail'));
    expect(usuarioAtual(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('sair com o acesso vencido revoga no servidor a renovação que o aparelho tinha', (tester) async {
    final servidor = Platform.environment['ASTRA_API']!;
    final vaga = Platform.environment['ASTRA_MULTI']!;
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('Sair'));

    await tester.runAsync(() => Future<void>.delayed(_paraVencerOAcesso));
    final guardada = await tester.runAsync(() => guardadoNoCofre(vaga));
    expect(guardada, isNotEmpty);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
    await tester.runAsync(() => Future<void>.delayed(_paraTerminarASaida));

    final status = await tester.runAsync(() => renovarComEsteToken(servidor: servidor, token: guardada!));
    expect(status, 401);
  });

  testWidgets('escrever na caixa e apertar Enter manda a mensagem à API real, que a devolve na leitura seguinte', (
    tester,
  ) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));
    await tester.tap(find.text('# geral'));
    await aguardar(tester, find.text('tudo'));

    const texto = 'olá, órbita! ✨ coração';
    await tester.tap(find.byType(EditableText));
    await tester.enterText(find.byType(EditableText), '  $texto  ');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await aguardar(tester, find.text(texto));

    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, '');
    expect(tester.getTopLeft(find.text('tudo')).dy, lessThan(tester.getTopLeft(find.text(texto)).dy));

    final constelacoes = await tester.runAsync(listarConstelacoes);
    final geral = constelacoes!.first.grupos
        .expand((grupo) => grupo.canais)
        .firstWhere((canal) => canal.nome == 'geral');
    final lidas = (await tester.runAsync(() => listarMensagens(canal: geral.id)))?.mensagens;
    expect((lidas!.last.autor, lidas.last.conteudo), ('Pessoa de Teste', texto));
    expect(lidas.length, 4);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('mensagem de outra pessoa chega à conversa aberta ao vivo, sem recarregar', (tester) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));
    await tester.tap(find.text('# geral'));
    await aguardar(tester, find.text('tudo'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));

    await tester.runAsync(() => falarComoOutra('chegou ao vivo'));
    await aguardar(tester, find.text('chegou ao vivo'));

    expect(find.text('chegou ao vivo'), findsOneWidget);
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('conexão derrubada pelo servidor volta sozinha com token novo e recupera o que passou na queda', (
    tester,
  ) async {
    final gatilho = Platform.environment['ASTRA_DERRUBAR'] ?? '';
    if (gatilho.isEmpty) fail('Falta ASTRA_DERRUBAR=<arquivo que o servidor local vigia para derrubar as conexões>');
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));
    await tester.tap(find.text('# geral'));
    await aguardar(tester, find.text('tudo'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));

    await tester.runAsync(() => pedirParaDerrubarAsConexoes(gatilho));
    await tester.runAsync(() => falarComoOutra('durante a queda'));
    await aguardar(tester, find.text('durante a queda'));

    await tester.runAsync(() => falarComoOutra('depois da volta'));
    await aguardar(tester, find.text('depois da volta'));
    expect(find.text('durante a queda'), findsOneWidget);
    expect(find.text('depois da volta'), findsOneWidget);
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('o núcleo recusa enviar em canal alheio e texto vazio, e aceita 4000 unidades', (tester) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));
    final constelacoes = await tester.runAsync(listarConstelacoes);
    final geral = constelacoes!.first.grupos
        .expand((grupo) => grupo.canais)
        .firstWhere((canal) => canal.nome == 'geral');

    expect(await tester.runAsync(() => erroAoEnviar('canal-fechado', 'oi')), ErroDeAcesso.servidor);
    expect(await tester.runAsync(() => erroAoEnviar(geral.id, '   ')), ErroDeAcesso.dadosInvalidos);
    expect(await tester.runAsync(() => erroAoEnviar(geral.id, 'a' * 4001)), ErroDeAcesso.dadosInvalidos);
    expect(await tester.runAsync(() => erroAoEnviar(geral.id, '😀' * 2001)), ErroDeAcesso.dadosInvalidos);
    expect(await tester.runAsync(() => erroAoEnviar(geral.id, 'a' * 4000)), isNull);
    expect(await tester.runAsync(() => erroAoEnviar(geral.id, '😀' * 2000)), isNull);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('editar a própria mensagem pelo menu grava na API real, e Esc desiste sem gravar', (tester) async {
    await abrirGeral(tester);
    await enviarPelaCaixa(tester, 'para editar');
    final caixa = find.byType(EditableText);
    final marcasAntes = find.text('editada').evaluate().length;

    await abrirMenuDaMensagem(tester, 'para editar');
    await tester.tap(find.text('Editar'));
    await aguardar(tester, find.text('Editando mensagem'));
    expect(tester.widget<EditableText>(caixa).controller.text, 'para editar');
    expect(tester.widget<EditableText>(caixa).focusNode.hasPrimaryFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await aguardarAusente(tester, find.text('Editando mensagem'));
    expect(tester.widget<EditableText>(caixa).controller.text, '');
    expect(find.text('editada').evaluate().length, marcasAntes);

    await abrirMenuDaMensagem(tester, 'para editar');
    await tester.tap(find.text('Editar'));
    await aguardar(tester, find.text('Editando mensagem'));
    await tester.enterText(caixa, 'editada pelo menu');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await aguardarAusente(tester, find.text('Editando mensagem'));

    expect(find.text('editada pelo menu'), findsOneWidget);
    expect(find.text('para editar'), findsNothing);
    expect(find.text('editada').evaluate().length, marcasAntes + 1);
    expect(tester.widget<EditableText>(caixa).controller.text, '');
    final lidas = await ultimasDoGeral(tester);
    expect(lidas.singleWhere((mensagem) => mensagem.conteudo == 'editada pelo menu').editada, isTrue);
    expect(lidas.where((mensagem) => mensagem.conteudo == 'para editar'), isEmpty);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('apagar a própria mensagem pede confirmação, Cancelar não apaga e Apagar a tira da API real', (
    tester,
  ) async {
    await abrirGeral(tester);
    await enviarPelaCaixa(tester, 'para apagar');
    Future<bool> servidorTem(String texto) async =>
        (await ultimasDoGeral(tester)).any((mensagem) => mensagem.conteudo == texto);

    await abrirMenuDaMensagem(tester, 'para apagar');
    await tester.tap(find.text('Apagar'));
    await aguardar(tester, find.text('Apagar mensagem'));
    await tester.tap(find.widgetWithText(Botao, 'Cancelar'));
    await aguardarAusente(tester, find.text('Apagar mensagem'));
    expect(find.text('para apagar'), findsOneWidget);
    expect(await servidorTem('para apagar'), isTrue);

    await abrirMenuDaMensagem(tester, 'para apagar');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await aguardar(tester, find.text('Apagar mensagem'));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await aguardarAusente(tester, find.text('para apagar'));
    await aguardarAusente(tester, find.text('Apagar mensagem'));
    expect(await servidorTem('para apagar'), isFalse);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('edição e exclusão feitas por outra pessoa chegam à conversa aberta, sem recarregar', (tester) async {
    await abrirGeral(tester);
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));
    final marcasAntes = find.text('editada').evaluate().length;

    final id = await tester.runAsync(() => falarComoOutra('vai mudar ao vivo'));
    await aguardar(tester, find.text('vai mudar ao vivo'));
    await tester.runAsync(() => editarComoOutra(id!, 'mudou ao vivo'));
    await aguardar(tester, find.text('mudou ao vivo'));

    expect(find.text('vai mudar ao vivo'), findsNothing);
    expect(find.text('editada').evaluate().length, marcasAntes + 1);

    await tester.runAsync(() => apagarComoOutra(id!));
    await aguardarAusente(tester, find.text('mudou ao vivo'));
    expect(find.text('editada').evaluate().length, marcasAntes);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('o núcleo só edita a própria mensagem e recusa texto vazio, grande, inexistente e canal alheio', (
    tester,
  ) async {
    await abrirGeral(tester);
    final geral = await canalGeral(tester);
    final alheia = (await ultimasDoGeral(tester)).firstWhere((mensagem) => mensagem.autor == 'Outra Pessoa');

    expect(await tester.runAsync(() => erroAoEditar(geral.id, alheia.id, 'não é minha')), ErroDeAcesso.servidor);
    expect(await tester.runAsync(() => erroAoEditar(geral.id, 'inexistente', 'x')), ErroDeAcesso.servidor);
    expect(await tester.runAsync(() => erroAoEditar('canal-fechado', alheia.id, 'x')), ErroDeAcesso.servidor);
    expect(await tester.runAsync(() => erroAoEditar(geral.id, alheia.id, '   ')), ErroDeAcesso.dadosInvalidos);
    expect(await tester.runAsync(() => erroAoEditar(geral.id, alheia.id, 'a' * 4001)), ErroDeAcesso.dadosInvalidos);
    expect(await tester.runAsync(() => erroAoApagar(geral.id, 'inexistente')), ErroDeAcesso.servidor);
    expect(await tester.runAsync(() => erroAoApagar('../fora', alheia.id)), ErroDeAcesso.dadosInvalidos);

    final depois = (await ultimasDoGeral(tester)).firstWhere((mensagem) => mensagem.id == alheia.id);
    expect((depois.conteudo, depois.editada), (alheia.conteudo, false));

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('o texto começado num canal volta ao reabri-lo, e cada canal guarda o seu', (tester) async {
    await abrirGeral(tester);
    final caixa = find.byType(EditableText);
    expect(tester.widget<EditableText>(caixa).focusNode.hasPrimaryFocus, isTrue);

    await tester.enterText(caixa, 'meio de uma frase');
    await tester.tap(find.text('# avisos'));
    await aguardar(tester, find.text('aviso 69'));
    expect(tester.widget<EditableText>(caixa).controller.text, '');
    expect(tester.widget<EditableText>(caixa).focusNode.hasPrimaryFocus, isTrue);

    await tester.enterText(caixa, 'outro rascunho');
    await tester.tap(find.text('# geral'));
    await tester.pump();
    await aguardarAusente(tester, find.text('Carregando mensagens…'));
    expect(tester.widget<EditableText>(caixa).controller.text, 'meio de uma frase');

    await tester.tap(find.text('# avisos'));
    await aguardar(tester, find.text('aviso 69'));
    expect(tester.widget<EditableText>(caixa).controller.text, 'outro rascunho');

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets(
    'a lista de membros vem da API real: online na frente, quem não tem presença offline no fim, e erro para quem não é membro',
    (
      tester,
    ) async {
      await tester.pumpWidget(const Aplicativo());
      await aguardar(tester, find.text('E-mail'));
      await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
      await aguardar(tester, find.text('# geral'));
      final constelacoes = await tester.runAsync(listarConstelacoes);
      final orbita = constelacoes!.first;

      final grupos = (await tester.runAsync(() => listarMembros(constelacao: orbita.id)))!;
      expect(grupos.map((grupo) => grupo.titulo), ['Membros']);
      expect(grupos.single.membros.map((membro) => (membro.nome, membro.online)), [
        ('Outra Pessoa', true),
        ('Pessoa de Teste', true),
        ('Terceira Pessoa', false),
      ]);
      await aguardar(tester, find.text('Terceira Pessoa'));

      Future<ErroDeAcesso?> erroAoListar(String constelacao) async {
        try {
          await listarMembros(constelacao: constelacao);
          return null;
        } on ErroDeAcesso catch (erro) {
          return erro;
        }
      }

      expect(await tester.runAsync(() => erroAoListar('constelacao-alheia')), ErroDeAcesso.servidor);
      expect(await tester.runAsync(() => erroAoListar('c/../x')), ErroDeAcesso.dadosInvalidos);

      await tester.tap(find.text('Sair'));
      await aguardar(tester, find.text('E-mail'));
    },
  );

  testWidgets('a presença muda ao vivo pelo socket real e a coluna reordena', (tester) async {
    final gatilho = Platform.environment['ASTRA_PRESENCA'] ?? '';
    if (gatilho.isEmpty) fail('Falta ASTRA_PRESENCA=<arquivo que o servidor local vigia para mudar a presença>');
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.bySemanticsLabel('Outra Pessoa, online'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));
    expect(ordemDosMembros(tester), ['Outra Pessoa', 'Pessoa de Teste', 'Terceira Pessoa']);

    await tester.runAsync(() => pedirParaMudarAPresenca(gatilho, 'OFFLINE'));
    await aguardar(tester, find.bySemanticsLabel('Outra Pessoa, offline'));
    expect(ordemDosMembros(tester), ['Pessoa de Teste', 'Outra Pessoa', 'Terceira Pessoa']);

    await tester.runAsync(() => pedirParaMudarAPresenca(gatilho, 'ONLINE'));
    await aguardar(tester, find.bySemanticsLabel('Outra Pessoa, online'));
    expect(ordemDosMembros(tester), ['Outra Pessoa', 'Pessoa de Teste', 'Terceira Pessoa']);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
    semantica.dispose();
  });

  testWidgets('depois de uma queda a coluna relê a presença e recupera a mudança que o aviso perdeu', (tester) async {
    final presenca = Platform.environment['ASTRA_PRESENCA'] ?? '';
    final derrubar = Platform.environment['ASTRA_DERRUBAR'] ?? '';
    if (presenca.isEmpty || derrubar.isEmpty) {
      fail('Falta ASTRA_PRESENCA e ASTRA_DERRUBAR, os arquivos que o servidor local vigia');
    }
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.bySemanticsLabel('Outra Pessoa, online'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));

    await tester.runAsync(() => pedirParaMudarAPresenca('$presenca.calada', 'OFFLINE'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump();
    expect(find.bySemanticsLabel('Outra Pessoa, online'), findsOneWidget);

    await tester.runAsync(() => pedirParaDerrubarAsConexoes(derrubar));
    await aguardar(tester, find.bySemanticsLabel('Outra Pessoa, offline'));
    expect(ordemDosMembros(tester), ['Pessoa de Teste', 'Outra Pessoa', 'Terceira Pessoa']);

    await tester.runAsync(() => pedirParaMudarAPresenca(presenca, 'ONLINE'));
    await aguardar(tester, find.bySemanticsLabel('Outra Pessoa, online'));

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
    semantica.dispose();
  });

  testWidgets('em janela estreita o toque na constelação escolhida troca os canais pelos membros e o Enter devolve', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800) * tester.view.devicePixelRatio;
    addTearDown(tester.view.reset);
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.bySemanticsLabel('Órbita, 3 membros · 1 online, toque de novo para ver os membros'));
    expect(find.text('# geral'), findsOneWidget);
    expect(find.text('Terceira Pessoa'), findsNothing);

    await tester.tap(find.text('Ó'));
    await aguardar(tester, find.bySemanticsLabel('Outra Pessoa, online'));
    expect(ordemDosMembros(tester), ['Outra Pessoa', 'Pessoa de Teste', 'Terceira Pessoa']);
    expect(find.text('# geral'), findsNothing);
    expect(
      find.bySemanticsLabel('Órbita, 3 membros · 1 online, toque de novo para ver os canais'),
      findsOneWidget,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await aguardar(tester, find.text('# geral'));
    expect(find.text('Terceira Pessoa'), findsNothing);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
    semantica.dispose();
  });

  testWidgets(
    'responder pelo menu grava a referência na API real, e a resposta de outra pessoa chega ao vivo com ela',
    (
      tester,
    ) async {
      await abrirGeral(tester);
      await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));
      final original = await tester.runAsync(() => falarComoOutra('pergunta a responder'));
      await aguardar(tester, find.text('pergunta a responder'));

      await abrirMenuDaMensagem(tester, 'pergunta a responder');
      await tester.tap(find.text('Responder'));
      await aguardar(tester, find.text('Respondendo a Outra Pessoa'));
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasPrimaryFocus, isTrue);

      await tester.enterText(find.byType(EditableText), 'resposta pela caixa');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await aguardarAusente(tester, find.text('Respondendo a Outra Pessoa'));
      await aguardar(tester, find.text('resposta pela caixa'));
      expect(textosDosMiniCartoes(tester), ['Outra Pessoa  pergunta a responder']);

      final minha = (await ultimasDoGeral(tester))
          .singleWhere((mensagem) => mensagem.conteudo == 'resposta pela caixa');
      expect(minha.respondeA, Referencia(id: original!, autor: 'Outra Pessoa', resumo: 'pergunta a responder'));

      await tester.runAsync(
        () => comoOutra('POST', corpo: {'content': 'tréplica ao vivo', 'replyToId': minha.id}),
      );
      await aguardar(tester, find.text('tréplica ao vivo'));
      expect(
        textosDosMiniCartoes(tester),
        unorderedEquals(['Outra Pessoa  pergunta a responder', 'Pessoa de Teste  resposta pela caixa']),
      );

      await tester.runAsync(() => apagarComoOutra(original));
      await aguardarAusente(tester, find.text('pergunta a responder'));
      expect(
        textosDosMiniCartoes(tester),
        unorderedEquals(['Outra Pessoa  Mensagem apagada', 'Pessoa de Teste  resposta pela caixa']),
      );
      final depois = (await ultimasDoGeral(tester)).singleWhere((mensagem) => mensagem.id == minha.id);
      expect(depois.respondeA?.resumo, '');

      await tester.tap(find.text('Sair'));
      await aguardar(tester, find.text('E-mail'));
    },
  );

  testWidgets('tocar na referência de uma resposta rola até o original, que fica no meio com um degrau a mais', (
    tester,
  ) async {
    const textoOriginal = 'o original que ficou lá em cima';
    await abrirGeral(tester);
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));
    final original = await tester.runAsync(() => falarComoOutra(textoOriginal));
    await aguardar(tester, find.text(textoOriginal));
    await tester.runAsync(() async {
      for (var i = 0; i < 7; i++) {
        await falarComoOutra('enchimento $i ${'texto comprido ' * 87}');
      }
    });
    await aguardar(tester, find.textContaining('enchimento 6'));
    await tester.runAsync(() => comoOutra('POST', corpo: {'content': 'a resposta lá embaixo', 'replyToId': original}));
    await aguardar(tester, find.text('a resposta lá embaixo'));
    expect(find.text(textoOriginal), findsNothing);

    final referencia = find.byWidgetPredicate(
      (widget) => widget is MiniCartaoDeReferencia && widget.referencia.resumo == textoOriginal,
    );
    expect(tester.getSize(referencia).height, greaterThanOrEqualTo(Medidas.alvoMinimo));
    await tester.tap(referencia);
    await aguardar(tester, find.text(textoOriginal));
    await aguardarFundo(tester, textoOriginal, Cores.overlay);

    final lista = tester.getRect(
      find.descendant(of: find.byType(ColunaDaConversa), matching: find.byType(Cartao)).first,
    );
    final cartao = tester.getRect(cartaoDaMensagem(textoOriginal));
    expect(
      lista.contains(cartao.topLeft) && lista.contains(cartao.bottomRight),
      isTrue,
      reason: '$cartao fora de $lista',
    );
    await aguardarFundo(tester, textoOriginal, Cores.raised);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('sussurros: a lista traz as conversas reais e a conversa aberta recebe e envia mensagens ao vivo', (
    tester,
  ) async {
    await abrirSussurros(tester);
    expect(find.text('# geral'), findsNothing);
    expect(find.text('Terceira Pessoa'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Outra Pessoa')).dy,
      lessThan(tester.getTopLeft(find.text('Terceira Pessoa')).dy),
    );

    await tester.tap(find.text('Outra Pessoa'));
    await aguardar(tester, find.text('estou sim'));
    expect(find.text('oi, você aí?'), findsOneWidget);
    expect(find.text('Escreva para Outra Pessoa…'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));

    await tester.runAsync(() => sussurrarComoOutra('chegou em segredo'));
    await aguardar(tester, find.text('chegou em segredo'));

    await enviarPelaCaixa(tester, 'resposta em segredo');
    expect((await mensagensDoSussurro(tester, 'Outra Pessoa')).last.conteudo, 'resposta em segredo');

    await abrirMenuDaMensagem(tester, 'chegou em segredo');
    await tester.tap(find.text('Responder'));
    await aguardar(tester, find.text('Respondendo a Outra Pessoa'));
    await tester.enterText(find.byType(EditableText), 'tréplica');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await aguardar(tester, find.text('tréplica'));
    final resposta = (await mensagensDoSussurro(tester, 'Outra Pessoa')).singleWhere((m) => m.conteudo == 'tréplica');
    expect(resposta.respondeA?.autor, 'Outra Pessoa');
    expect(resposta.respondeA?.resumo, 'chegou em segredo');

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('o perfil de outra pessoa muda ao vivo pelo socket real: nome, ordem e foto na coluna de membros', (
    tester,
  ) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('Terceira Pessoa'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));
    expect(ordemDosMembros(tester), ['Outra Pessoa', 'Pessoa de Teste', 'Terceira Pessoa']);

    try {
      await tester.runAsync(() => mudarPerfilDaOutra({'displayName': 'Zélia Souza'}));
      await aguardar(tester, find.text('Zélia Souza'));
      expect(find.text('Outra Pessoa'), findsNothing);
      expect(
        ordemDosMembros(tester, nomes: ['Pessoa de Teste', 'Zélia Souza', 'Terceira Pessoa']),
        ['Pessoa de Teste', 'Zélia Souza', 'Terceira Pessoa'],
      );
      final linha = find.ancestor(of: find.text('Zélia Souza'), matching: find.byType(ItemDeLista));
      expect(imagemDesenhada(tester, linha), isFalse);

      await tester.runAsync(() => trocarFotoDaOutra(fixtura('jpeg_reto.jpg')));
      await aguardarImagem(tester, linha);
    } finally {
      await tester.runAsync(devolverPerfilDaOutra);
    }
    await aguardar(tester, find.text('Outra Pessoa'));
    expect(find.text('Zélia Souza'), findsNothing);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('sussurros: o nome novo de quem conversa chega ao vivo na lista e no título da conversa aberta', (
    tester,
  ) async {
    await abrirSussurros(tester);
    await tester.tap(find.text('Outra Pessoa'));
    await aguardar(tester, find.text('Escreva para Outra Pessoa…'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));
    final comONomeAntigo = tester.widgetList(find.text('Outra Pessoa')).length;

    try {
      await tester.runAsync(() => mudarPerfilDaOutra({'displayName': 'Zélia Souza'}));
      await aguardar(tester, find.text('Escreva para Zélia Souza…'));
      expect(find.text('Zélia Souza'), findsNWidgets(2));
      expect(find.text('Outra Pessoa'), findsNWidgets(comONomeAntigo - 2));
      expect(find.text('Terceira Pessoa'), findsOneWidget);
    } finally {
      await tester.runAsync(devolverPerfilDaOutra);
    }
    await aguardar(tester, find.text('Escreva para Outra Pessoa…'));

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('sussurros: apagar a própria mensagem a tira da API, a da outra pessoa some ao vivo, e dá para voltar', (
    tester,
  ) async {
    await abrirSussurros(tester);
    await tester.tap(find.text('Outra Pessoa'));
    await aguardar(tester, find.text('estou sim'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));
    final dela = await tester.runAsync(() => sussurrarComoOutra('vai sumir'));
    await aguardar(tester, find.text('vai sumir'));

    await abrirMenuDaMensagem(tester, 'estou sim');
    expect(find.text('Editar'), findsNothing);
    await tester.tap(find.text('Apagar'));
    await aguardar(tester, find.text('Apagar mensagem'));
    await tester.tap(find.widgetWithText(Botao, 'Apagar'));
    await aguardarAusente(tester, find.text('estou sim'));
    expect((await mensagensDoSussurro(tester, 'Outra Pessoa')).any((m) => m.conteudo == 'estou sim'), isFalse);

    await tester.runAsync(() => apagarSussurroComoOutra(dela!));
    await aguardarAusente(tester, find.text('vai sumir'));
    expect(find.text('oi, você aí?'), findsOneWidget);

    await tester.tap(
      find.byWidgetPredicate((widget) => widget is ItemDaBarra && widget.rotulo.startsWith('Órbita')),
    );
    await aguardar(tester, find.text('# geral'));
    expect(find.text('Sussurros'), findsNothing);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('sussurrar: o botão do cartão de perfil abre a conversa real, e na própria pessoa ele não existe', (
    tester,
  ) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('Outra Pessoa'));

    await tester.tap(find.text('Pessoa de Teste'));
    await aguardar(tester, find.textContaining('@pessoa'));
    expect(find.text('Sussurrar'), findsNothing);
    await tester.tap(find.text('← Membros'));
    await aguardar(tester, find.text('Outra Pessoa'));

    await tester.tap(find.text('Outra Pessoa'));
    await aguardar(tester, find.text('Sussurrar'));
    await tester.tap(find.text('Sussurrar'));
    await aguardar(tester, find.text('oi, você aí?'));
    expect(find.text('Escreva para Outra Pessoa…'), findsOneWidget);
    expect(find.text('Terceira Pessoa'), findsOneWidget);
    expect(find.text('# geral'), findsNothing);

    await enviarPelaCaixa(tester, 'pelo cartão');
    expect((await mensagensDoSussurro(tester, 'Outra Pessoa')).last.conteudo, 'pelo cartão');

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets(
    'banner: o cartão de quem tem banner desenha a imagem do servidor sobre a cor, e sem banner fica só a cor',
    (
      tester,
    ) async {
      await tester.pumpWidget(const Aplicativo());
      await aguardar(tester, find.text('E-mail'));
      await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
      await aguardar(tester, find.text('Outra Pessoa'));

      final quadroDoBanner = find.descendant(
        of: find.byType(FaixaDoPerfil),
        matching: find.byWidgetPredicate((widget) => widget is RawImage && widget.fit == BoxFit.contain),
      );
      final placa = find.descendant(of: find.byType(FaixaDoPerfil), matching: find.byType(PlacaDeCor));

      try {
        await tester.runAsync(
          () => mudarPerfilDaOutra({
            'bannerUrl': 'data:image/jpeg;base64,${base64Encode(File(fixtura('jpeg_reto.jpg')).readAsBytesSync())}',
            'bannerColor': '#3A7BD5',
            'bannerScale': 150,
            'bannerPositionY': 20,
          }),
        );
        await tester.tap(find.text('Outra Pessoa'));
        await aguardar(tester, find.textContaining('@outra'));
        await aguardar(tester, quadroDoBanner);
        final faixa = tester.widget<FaixaDoPerfil>(find.byType(FaixaDoPerfil));
        expect((faixa.escala, faixa.posicaoY), (150, 20));
        expect(faixa.imagem, startsWith('http://127.0.0.1'));
        expect(tester.widget<PlacaDeCor>(placa).cor, const Color(0xFF3A7BD5));
      } finally {
        await tester.runAsync(devolverPerfilDaOutra);
      }

      await tester.tap(find.text('← Membros'));
      await aguardar(tester, find.text('Outra Pessoa'));
      await tester.tap(find.text('Outra Pessoa'));
      await aguardar(tester, find.textContaining('@outra'));
      expect(quadroDoBanner, findsNothing);
      expect(tester.widget<PlacaDeCor>(placa).cor, isNull);
      expect(tester.widget<FaixaDoPerfil>(find.byType(FaixaDoPerfil)).imagem, isNull);

      await tester.tap(find.text('← Membros'));
      await aguardar(tester, find.text('Outra Pessoa'));
      await tester.tap(find.text('Sair'));
      await aguardar(tester, find.text('E-mail'));
    },
  );

  testWidgets(
    'banner: Trocar, Ajustar e Remover pela aba Perfil gravam na API real e o cartão próprio mostra o resultado',
    (tester) async {
      final textos = lookupTextos(const Locale('pt'));
      await entrarNoPerfilComFoto(tester, FotoDoPerfil(escolher: (_) async => fixtura('jpeg_reto.jpg')));

      final tituloDoAjuste = find.text(textos.configuracoesBannerTitulo);
      final aplicar = find.widgetWithText(Botao, textos.configuracoesBannerAplicar);
      Finder botaoLivre(String texto) =>
          find.byWidgetPredicate((item) => item is Botao && item.texto == texto && item.aoToque != null);
      final abrirConfiguracoes = find.byWidgetPredicate(
        (item) => item is ItemDaBarra && item.rotulo == textos.configuracoesTitulo,
      );

      Future<void> verCartaoProprio({required (int, int)? banner}) async {
        await aguardar(tester, find.text('Pessoa de Teste'));
        await tester.tap(find.text('Pessoa de Teste'));
        await aguardar(tester, find.textContaining('@pessoa'));
        final faixa = tester.widget<FaixaDoPerfil>(find.byType(FaixaDoPerfil));
        expect(faixa.imagem == null ? null : (faixa.escala, faixa.posicaoY), banner);
        if (banner != null) expect(faixa.imagem, startsWith('http://127.0.0.1'));
        await tester.tap(find.text('← Membros'));
        await aguardar(tester, find.text('Outra Pessoa'));
      }

      final trocar = find.widgetWithText(Botao, textos.configuracoesBannerTrocar);
      await tester.ensureVisible(trocar);
      await tester.tap(trocar);
      await aguardar(tester, tituloDoAjuste);
      expect(find.text('160%'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      await tester.tap(botaoDoKit(textos.configuracoesFotoAproximar));
      await tester.tap(botaoDoKit(textos.configuracoesBannerBase));
      await tester.pump();
      await tester.tap(aplicar);
      await aguardarAusente(tester, tituloDoAjuste);
      await aguardar(tester, botaoLivre(textos.configuracoesBannerRemover));

      final enviado = (await tester.runAsync(obterPerfilEditavel))!.banner!;
      expect((enviado.escala, enviado.posicaoY), (170, 60));
      expect(enviado.url, startsWith('http://127.0.0.1'));
      final guardada = (await tester.runAsync(() => baixarImagem(enviado.url)))!;
      expect((guardada.width, guardada.height), (40, 20));

      await tester.tap(botaoLivre(textos.configuracoesBannerAjustar));
      await aguardar(tester, tituloDoAjuste);
      expect(find.text('170%'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      await tester.tap(botaoDoKit(textos.configuracoesFotoAfastar));
      await tester.pump();
      await tester.tap(aplicar);
      await aguardarAusente(tester, tituloDoAjuste);
      await aguardar(tester, botaoLivre(textos.configuracoesBannerAjustar));

      final ajustado = (await tester.runAsync(obterPerfilEditavel))!.banner!;
      expect((ajustado.escala, ajustado.posicaoY, ajustado.url), (160, 60, enviado.url));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await aguardarAusente(tester, find.byType(PainelDeAbas));
      await verCartaoProprio(banner: (160, 60));

      await tester.tap(abrirConfiguracoes);
      await aguardar(tester, botaoLivre(textos.configuracoesBannerRemover));
      await tester.ensureVisible(botaoLivre(textos.configuracoesBannerRemover));
      await tester.tap(botaoLivre(textos.configuracoesBannerRemover));
      await aguardarAusente(tester, find.widgetWithText(Botao, textos.configuracoesBannerRemover));
      expect((await tester.runAsync(obterPerfilEditavel))!.banner, isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await aguardarAusente(tester, find.byType(PainelDeAbas));
      await verCartaoProprio(banner: null);

      await tester.tap(find.text('Sair'));
      await aguardar(tester, find.text('E-mail'));
    },
  );

  testWidgets('sussurros: a lista sobe ao vivo a conversa que recebe mensagem, sem sair e entrar de novo', (
    tester,
  ) async {
    Finder noTopo(String nome) => find.descendant(of: find.byType(ItemDeLista).first, matching: find.text(nome));

    await abrirSussurros(tester);
    expect(noTopo('Outra Pessoa'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));

    await tester.runAsync(() => sussurrarComoTerceira('cheguei por último'));
    await aguardar(tester, noTopo('Terceira Pessoa'));
    expect(find.text('Outra Pessoa'), findsOneWidget);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });
  testWidgets('anexos: a imagem e o arquivo de uma mensagem ao vivo vêm do servidor, e voltam ao reabrir o canal', (
    tester,
  ) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));
    await tester.tap(find.text('# geral'));
    await aguardar(tester, find.text('Escreva em #geral…'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));

    await tester.runAsync(() => falarComoOutra('veja a foto', anexos: [imagemDoServidor(), relatorioDoServidor()]));
    await aguardar(tester, find.text('veja a foto'));
    await aguardarImagem(tester, cartaoDaMensagem('veja a foto'));

    Finder noCartao(Finder procurado) => find.descendant(of: cartaoDaMensagem('veja a foto'), matching: procurado);
    expect(tester.getSize(noCartao(find.byType(ClipRRect))), const Size(16, 12));
    expect(noCartao(find.text('relatorio.pdf')), findsOneWidget);
    expect(noCartao(find.text('2,0 KB')), findsOneWidget);

    await tester.tap(find.text('# papo'));
    await aguardarAusente(tester, find.text('veja a foto'));
    await tester.tap(find.text('# geral'));
    await aguardar(tester, find.text('veja a foto'));
    await aguardarImagem(tester, cartaoDaMensagem('veja a foto'));
    expect(noCartao(find.text('relatorio.pdf')), findsOneWidget);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('anexos: o GIF chega parado, anima ao clicar e para ao clicar de novo', (tester) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));
    await tester.tap(find.text('# geral'));
    await aguardar(tester, find.text('Escreva em #geral…'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));

    await tester.runAsync(() => falarComoOutra('um gif', anexos: [gifDoServidor()]));
    await aguardar(tester, find.text('um gif'));
    final cartao = cartaoDaMensagem('um gif');
    await aguardarImagem(tester, cartao);
    expect(find.descendant(of: cartao, matching: find.text('GIF')), findsOneWidget);
    expect(find.descendant(of: cartao, matching: find.byType(Image)), findsNothing);

    await tester.tap(find.descendant(of: cartao, matching: find.byType(RawImage)));
    await tester.pump();
    expect(find.descendant(of: cartao, matching: find.text('GIF')), findsNothing);
    await aguardarImagem(tester, cartao);
    expect(find.descendant(of: cartao, matching: find.byType(Image)), findsOneWidget);

    await tester.tap(find.descendant(of: cartao, matching: find.byType(Image)));
    await tester.pump();
    expect(find.descendant(of: cartao, matching: find.text('GIF')), findsOneWidget);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('anexos: a imagem de um sussurro chega ao vivo e também se lê no histórico', (tester) async {
    await abrirSussurros(tester);
    await tester.tap(find.text('Outra Pessoa'));
    await aguardar(tester, find.text('oi, você aí?'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));

    await tester.runAsync(() => sussurrarComoOutra('foto no sussurro', anexos: [imagemDoServidor()]));
    await aguardar(tester, find.text('foto no sussurro'));
    await aguardarImagem(tester, cartaoDaMensagem('foto no sussurro'));

    final historico = await mensagensDoSussurro(tester, 'Outra Pessoa');
    expect(historico.last.anexos.map((anexo) => anexo.url), [
      arquivoDoServidor('e2e.png'),
    ]);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets(
    'anexos: responder a uma mensagem só com imagem diz Imagem, e depois de apagada volta a dizer Mensagem apagada',
    (
      tester,
    ) async {
      await tester.pumpWidget(const Aplicativo());
      await aguardar(tester, find.text('E-mail'));
      await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
      await aguardar(tester, find.text('# geral'));
      await tester.tap(find.text('# geral'));
      await aguardar(tester, find.text('Escreva em #geral…'));
      await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));

      final original = (await tester.runAsync(() => falarComoOutra('', anexos: [imagemDoServidor()])))!;
      await tester.runAsync(() => comoOutra('POST', corpo: {'content': 'que foto bonita', 'replyToId': original}));
      await aguardar(tester, find.text('que foto bonita'));
      expect(miniCartaoDa(tester, 'que foto bonita'), 'Outra Pessoa  Imagem');

      await tester.tap(find.text('# papo'));
      await aguardarAusente(tester, find.text('que foto bonita'));
      await tester.tap(find.text('# geral'));
      await aguardar(tester, find.text('que foto bonita'));
      expect(miniCartaoDa(tester, 'que foto bonita'), 'Outra Pessoa  Imagem');

      await tester.runAsync(() => apagarComoOutra(original));
      await tester.tap(find.text('# papo'));
      await aguardarAusente(tester, find.text('que foto bonita'));
      await tester.tap(find.text('# geral'));
      await aguardar(tester, find.text('que foto bonita'));
      expect(miniCartaoDa(tester, 'que foto bonita'), 'Outra Pessoa  Mensagem apagada');

      await tester.tap(find.text('Sair'));
      await aguardar(tester, find.text('E-mail'));
    },
  );

  testWidgets('anexos: responder a um GIF de sussurro diz GIF ao vivo e no histórico', (tester) async {
    await abrirSussurros(tester);
    await tester.tap(find.text('Outra Pessoa'));
    await aguardar(tester, find.text('oi, você aí?'));
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));

    final original = (await tester.runAsync(() => sussurrarComoOutra('', anexos: [gifDoServidor()])))!;
    await tester.runAsync(() => noSussurroComoOutra('POST', corpo: {'content': 'esse gif', 'replyToId': original}));
    await aguardar(tester, find.text('esse gif'));
    expect(miniCartaoDa(tester, 'esse gif'), 'Outra Pessoa  GIF');

    final historico = await mensagensDoSussurro(tester, 'Outra Pessoa');
    expect(historico.last.respondeA?.anexoDoOriginal, AnexoDoOriginal.gif);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('anexar: o arquivo escolhido sobe pelo núcleo à API real, vai com a mensagem e volta na leitura', (
    tester,
  ) async {
    final relatorio = arquivoTemporario('relatório de ação.txt', 'conteúdo do relatório');
    await entrarNoGeralComArquivos(tester, [relatorio]);

    await tester.tap(find.widgetWithText(Botao, 'Anexar'));
    await aguardar(tester, find.text('relatório de ação.txt'));
    await tester.enterText(find.byType(EditableText), 'segue o relatório');
    await tester.pump();
    await tester.tap(find.widgetWithText(Botao, 'Enviar'));
    await aguardar(tester, naLista('segue o relatório'));
    await aguardarAusente(tester, find.widgetWithText(Botao, 'Remover'));

    final enviada = (await ultimasDoGeral(tester)).last;
    expect(enviada.conteudo, 'segue o relatório');
    expect(enviada.anexos.single.nome, 'relatório de ação.txt');
    expect(enviada.anexos.single.tamanho, relatorio.lengthSync());

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('anexar: só o arquivo, sem texto, também é enviado', (tester) async {
    final planilha = arquivoTemporario('so-anexo.json', '{"a": 1}');
    await entrarNoGeralComArquivos(tester, [planilha]);

    await tester.tap(find.widgetWithText(Botao, 'Anexar'));
    await aguardar(tester, find.text('so-anexo.json'));
    await tester.tap(find.widgetWithText(Botao, 'Enviar'));
    await aguardarAusente(tester, find.widgetWithText(Botao, 'Remover'));

    final enviada = (await ultimasDoGeral(tester)).last;
    expect(enviada.conteudo, '');
    expect(enviada.anexos.single.nome, 'so-anexo.json');

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('anexar: tipo não aceito é recusado pelo núcleo com o nome na tela, e sem ele o envio segue', (
    tester,
  ) async {
    final programa = arquivoTemporario('programa.exe', 'MZ');
    await entrarNoGeralComArquivos(tester, [programa]);
    final textos = lookupTextos(const Locale('pt'));

    await anexarEEnviar(tester, 'com o programa');
    await aguardar(tester, find.text(textos.conversaErroAnexoTipo('programa.exe')));
    expect(naLista('com o programa'), findsNothing);
    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, 'com o programa');

    await tester.tap(find.widgetWithText(Botao, 'Remover'));
    await tester.pump();
    await tester.tap(find.widgetWithText(Botao, 'Enviar'));
    await aguardar(tester, naLista('com o programa'));
    expect(find.text(textos.conversaErroAnexoTipo('programa.exe')), findsNothing);
    expect((await ultimasDoGeral(tester)).last.anexos, isEmpty);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('anexar: arquivo que sumiu entre a escolha e o envio avisa pelo nome e mantém o texto', (tester) async {
    final efemero = arquivoTemporario('efemero.txt', 'vai sumir');
    await entrarNoGeralComArquivos(tester, [efemero]);
    final textos = lookupTextos(const Locale('pt'));

    await tester.tap(find.widgetWithText(Botao, 'Anexar'));
    await aguardar(tester, find.text('efemero.txt'));
    efemero.deleteSync();
    await tester.enterText(find.byType(EditableText), 'depois que apagou');
    await tester.pump();
    await tester.tap(find.widgetWithText(Botao, 'Enviar'));

    await aguardar(tester, find.text(textos.conversaErroAnexoIndisponivel('efemero.txt')));
    expect(find.text('efemero.txt'), findsOneWidget);
    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, 'depois que apagou');

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('anexar: no sussurro o arquivo sobe pelo mesmo núcleo e chega à conversa da API', (tester) async {
    final bilhete = arquivoTemporario('bilhete.txt', 'só entre nós');
    await tester.pumpWidget(aplicativoQueEscolhe([bilhete]));
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));
    await tester.tap(botaoDosSussurros);
    await aguardar(tester, find.text('Outra Pessoa'));
    await tester.tap(find.text('Outra Pessoa'));
    await aguardar(tester, find.text('Escreva para Outra Pessoa…'));

    await anexarEEnviar(tester, 'segue o bilhete');
    await aguardar(tester, naLista('segue o bilhete'));
    await aguardarAusente(tester, find.widgetWithText(Botao, 'Remover'));

    final enviada = (await mensagensDoSussurro(tester, 'Outra Pessoa')).last;
    expect(enviada.conteudo, 'segue o bilhete');
    expect(enviada.anexos.single.nome, 'bilhete.txt');

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('o núcleo lê a conta real da pessoa e sem sessão recusa', (tester) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));

    final conta = (await tester.runAsync(obterConta))!;

    expect(conta.usuario, 'pessoa');
    expect(conta.email, 'pessoa@exemplo.com');
    expect(DateTime.tryParse(conta.criadoEm), isNotNull);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
    ErroDeAcesso? recusa;
    await tester.runAsync(() async {
      try {
        await obterConta();
      } on ErroDeAcesso catch (erro) {
        recusa = erro;
      }
    });
    expect(recusa, ErroDeAcesso.credenciais);
  });

  testWidgets('configurações: o item da barra abre a conta real, Sobre mostra a versão e Esc fecha', (tester) async {
    final textos = lookupTextos(const Locale('pt'));
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));

    await tester.tap(
      find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == textos.configuracoesTitulo),
    );
    await aguardar(tester, find.byType(PainelDeAbas));
    await tester.tap(find.widgetWithText(ItemDeLista, textos.configuracoesAbaConta));
    await aguardar(tester, find.text('@pessoa'));

    expect(find.text('pessoa@exemplo.com'), findsOneWidget);
    expect(find.text(textos.configuracoesContaDesde), findsOneWidget);
    expect(find.byType(PainelDeAbas), findsOneWidget);

    await tester.tap(find.widgetWithText(ItemDeLista, textos.configuracoesAbaSobre));
    await aguardar(tester, find.text(versaoDoAplicativo()));
    expect(find.text('@pessoa'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await aguardarAusente(tester, find.byType(PainelDeAbas));
    expect(find.text('# geral'), findsOneWidget);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets(
    'perfil: nome, pronomes, sobre mim, recado, emoji e cor vão à API real, voltam ao reabrir e pintam o cartão',
    (tester) async {
      final textos = lookupTextos(const Locale('pt'));
      await tester.pumpWidget(const Aplicativo());
      await aguardar(tester, find.text('E-mail'));
      await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
      await aguardar(tester, find.text('# geral'));
      final configuracoes = find.byWidgetPredicate(
        (item) => item is ItemDaBarra && item.rotulo == textos.configuracoesTitulo,
      );
      final camposDoPerfil = find.descendant(of: find.byType(PainelDeAbas), matching: find.byType(EditableText));
      String textoDoCampo(int indice) => tester.widget<EditableText>(camposDoPerfil.at(indice)).controller.text;

      Future<void> abrirPerfil() async {
        await tester.tap(configuracoes);
        await aguardar(tester, camposDoPerfil);
        await aguardar(tester, find.widgetWithText(Botao, textos.configuracoesPerfilSalvar));
      }

      Future<void> salvarPerfil() async {
        final salvar = find.widgetWithText(Botao, textos.configuracoesPerfilSalvar);
        await aguardar(
          tester,
          find.byWidgetPredicate(
            (item) => item is Botao && item.texto == textos.configuracoesPerfilSalvar && item.aoToque != null,
          ),
        );
        await tester.ensureVisible(salvar);
        await tester.tap(salvar);
        await aguardar(tester, find.text(textos.configuracoesPerfilSalvo));
      }

      Future<void> verCorDoCartaoProprio(Color? esperada) async {
        await aguardar(tester, find.text('Pessoa de Teste'));
        await tester.tap(find.text('Pessoa de Teste'));
        await aguardar(tester, find.textContaining('@pessoa'));
        final faixa = find.descendant(of: find.byType(FaixaDoPerfil), matching: find.byType(PlacaDeCor));
        expect(tester.widget<PlacaDeCor>(faixa).cor, esperada);
        await tester.tap(find.text('← Membros'));
        await aguardar(tester, find.text('Outra Pessoa'));
      }

      final escolherEmoji = botaoDoKit(textos.configuracoesPerfilEscolherEmojiDoRecado);
      final tirarEmoji = botaoDoKit(textos.configuracoesPerfilTirarEmojiDoRecado);
      final emojiNoPainel = find.descendant(of: find.byType(PainelDeAbas), matching: find.text('😀'));

      await abrirPerfil();
      final original = [for (var i = 0; i < 5; i++) textoDoCampo(i)];
      expect(original[0], isNotEmpty);
      expect(original[3], isEmpty);
      expect(original[4], isEmpty);
      expect(escolherEmoji, findsOneWidget);

      await tester.tap(camposDoPerfil.at(0));
      await tester.enterText(camposDoPerfil.at(0), 'Pessoa Teste');
      await tester.enterText(camposDoPerfil.at(1), 'ele/dele');
      await tester.enterText(camposDoPerfil.at(2), 'Linha um do teste.\nLinha dois.');
      await tester.enterText(camposDoPerfil.at(3), 'Voltando às 18h');
      await tester.enterText(camposDoPerfil.at(4), '#3A7BD5');
      await tester.ensureVisible(escolherEmoji);
      await tester.tap(escolherEmoji);
      await aguardar(tester, find.text(textos.emojiTitulo));
      await tester.tap(botaoDoKit('😀'));
      await aguardarAusente(tester, find.text(textos.emojiTitulo));
      await tester.pump();
      await salvarPerfil();
      expect(find.bySemanticsLabel('Conectado como Pessoa Teste'), findsOneWidget);
      final guardado = (await tester.runAsync(obterPerfilEditavel))!;
      expect((guardado.recado, guardado.emojiDoRecado, guardado.cor), ('Voltando às 18h', '😀', '#3a7bd5'));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await aguardarAusente(tester, find.byType(PainelDeAbas));
      await abrirPerfil();
      expect(
        [for (var i = 0; i < 5; i++) textoDoCampo(i)],
        ['Pessoa Teste', 'ele/dele', 'Linha um do teste.\nLinha dois.', 'Voltando às 18h', '#3a7bd5'],
      );
      expect(emojiNoPainel, findsOneWidget);
      expect(tirarEmoji, findsOneWidget);

      await tester.enterText(camposDoPerfil.at(0), original[0]);
      await tester.enterText(camposDoPerfil.at(1), original[1]);
      await tester.enterText(camposDoPerfil.at(2), original[2]);
      await tester.enterText(camposDoPerfil.at(3), original[3]);
      await tester.ensureVisible(tirarEmoji);
      await tester.tap(tirarEmoji);
      await tester.pump();
      await salvarPerfil();
      final limpo = (await tester.runAsync(obterPerfilEditavel))!;
      expect((limpo.recado, limpo.emojiDoRecado, limpo.cor), (null, null, '#3a7bd5'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await aguardarAusente(tester, find.byType(PainelDeAbas));
      await verCorDoCartaoProprio(const Color(0xFF3A7BD5));

      await abrirPerfil();
      await tester.enterText(camposDoPerfil.at(4), original[4]);
      await tester.pump();
      await salvarPerfil();
      expect((await tester.runAsync(obterPerfilEditavel))!.cor, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await aguardarAusente(tester, find.byType(PainelDeAbas));
      await verCorDoCartaoProprio(null);

      await abrirPerfil();
      expect([for (var i = 0; i < 5; i++) textoDoCampo(i)], original);
      expect(emojiNoPainel, findsNothing);
      expect(tirarEmoji, findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await aguardarAusente(tester, find.byType(PainelDeAbas));
      await tester.tap(find.text('Sair'));
      await aguardar(tester, find.text('E-mail'));
    },
  );

  testWidgets('foto: o quadrado de baixo de um JPEG girado chega à API real azul e a foto sai ao remover', (
    tester,
  ) async {
    final caminho = fixtura('jpeg_girado.jpg');
    await entrarNoPerfilComFoto(tester, FotoDoPerfil(escolher: (_) async => caminho));

    await escolherEEnquadrar(tester, arrasto: const Offset(0, -1000));

    final avatar = (await tester.runAsync(obterPerfilEditavel))!.avatar;
    expect(avatar, startsWith('http'));
    final cores = (await tester.runAsync(
      () => coresDaFoto(avatar!, [(0.5, 0.5), (0.1, 0.1), (0.9, 0.1), (0.1, 0.9), (0.9, 0.9)]),
    ))!;
    expect(cores.map(ehAzul), everyElement(isTrue), reason: '$cores');

    await removerFotoESair(tester);
  });

  testWidgets('foto: um JPEG sem orientação enquadrado ao centro chega com a esquerda vermelha e a direita azul', (
    tester,
  ) async {
    final caminho = fixtura('jpeg_reto.jpg');
    await entrarNoPerfilComFoto(tester, FotoDoPerfil(escolher: (_) async => caminho));

    await escolherEEnquadrar(tester);

    final avatar = (await tester.runAsync(obterPerfilEditavel))!.avatar;
    final cores = (await tester.runAsync(() => coresDaFoto(avatar!, [(0.1, 0.5), (0.9, 0.5)])))!;
    expect(ehVermelho(cores[0]), isTrue, reason: '$cores');
    expect(ehAzul(cores[1]), isTrue, reason: '$cores');

    await removerFotoESair(tester);
  });

  testWidgets('foto: um arquivo que não é imagem mostra o motivo e não abre o enquadramento', (tester) async {
    final textos = lookupTextos(const Locale('pt'));
    final nota = arquivoTemporario('nota.png', 'isto não é uma imagem');
    await entrarNoPerfilComFoto(tester, FotoDoPerfil(escolher: (_) async => nota.path));

    await tester.tap(find.widgetWithText(Botao, textos.configuracoesPerfilTrocarFoto));
    await aguardar(tester, find.text(textos.configuracoesFotoErroFormato));

    expect(find.byType(AreaDeRecorte), findsNothing);
    expect(find.widgetWithText(Botao, textos.configuracoesPerfilRemoverFoto), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await aguardarAusente(tester, find.byType(PainelDeAbas));
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('preferências: o núcleo grava o conjunto em disco e o relê inteiro', (tester) async {
    final alterada = preferenciasPadrao.com(
      reduzirMovimento: true,
      altoContraste: true,
      tamanhoDaFonte: TamanhoDaFonte.maior,
      densidade: Densidade.espacosa,
    );
    await definirPreferencias(novas: preferenciasPadrao);
    expect(carregarPreferencias(), preferenciasPadrao);

    await definirPreferencias(novas: alterada);
    expect(carregarPreferencias(), alterada);

    await definirPreferencias(novas: preferenciasPadrao);
    expect(carregarPreferencias(), preferenciasPadrao);
  });

  testWidgets('configurações: a chave de Reduzir movimento grava no disco e vale na próxima abertura', (tester) async {
    final textos = lookupTextos(const Locale('pt'));
    await definirPreferencias(novas: preferenciasPadrao);
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));
    expect(MediaQuery.disableAnimationsOf(tester.element(find.text('# geral'))), isFalse);

    await tester.tap(
      find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == textos.configuracoesTitulo),
    );
    await aguardar(tester, find.byType(PainelDeAbas));
    await tester.tap(find.widgetWithText(ItemDeLista, textos.configuracoesAbaAcessibilidade));
    final chaveDoMovimento = find.widgetWithText(LinhaDeChave, textos.configuracoesAcessibilidadeReduzirMovimento);
    await aguardar(tester, chaveDoMovimento);
    expect(tester.widget<LinhaDeChave>(chaveDoMovimento).ligada, isFalse);

    await tester.tap(find.text(textos.configuracoesAcessibilidadeReduzirMovimento));
    final fim = DateTime.now().add(_limite);
    bool aplicada() =>
        carregarPreferencias().reduzirMovimento && MediaQuery.disableAnimationsOf(tester.element(chaveDoMovimento));
    while (!aplicada() && DateTime.now().isBefore(fim)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(carregarPreferencias().reduzirMovimento, isTrue);
    expect(MediaQuery.disableAnimationsOf(tester.element(chaveDoMovimento)), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('# geral'));
    expect(MediaQuery.disableAnimationsOf(tester.element(find.text('# geral'))), isTrue);

    await definirPreferencias(novas: preferenciasPadrao);
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('configurações: a fonte e a densidade mudam a conversa real, vão ao disco e valem na próxima abertura', (
    tester,
  ) async {
    final textos = lookupTextos(const Locale('pt'));
    await definirPreferencias(novas: preferenciasPadrao);
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));
    final geral = await canalGeral(tester);
    expect(await tester.runAsync(() => erroAoEnviar(geral.id, 'fonte um')), isNull);
    expect(await tester.runAsync(() => erroAoEnviar(geral.id, 'fonte dois')), isNull);
    await tester.tap(find.text('# geral'));
    await aguardar(tester, find.text('fonte dois'));

    double alturaDoTexto() => tester.getSize(find.text('fonte dois')).height;
    double espacoEntreCartoes() =>
        tester.getTopLeft(cartaoDaMensagem('fonte dois')).dy - tester.getBottomLeft(cartaoDaMensagem('fonte um')).dy;
    Future<void> aguardarNoDisco(bool Function(Preferencias) pronta) async {
      final fim = DateTime.now().add(_limite);
      while (!pronta(carregarPreferencias()) && DateTime.now().isBefore(fim)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(pronta(carregarPreferencias()), isTrue);
    }

    final alturaPadrao = alturaDoTexto();
    expect(espacoEntreCartoes(), 8);

    await tester.tap(
      find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == textos.configuracoesTitulo),
    );
    await aguardar(tester, find.byType(PainelDeAbas));
    await tester.tap(find.widgetWithText(ItemDeLista, textos.configuracoesAbaAcessibilidade));
    await aguardar(tester, find.text(textos.configuracoesAcessibilidadeFonte));

    await tester.tap(find.text(textos.configuracoesFonteMaior));
    await aguardarNoDisco((preferencias) => preferencias.tamanhoDaFonte == TamanhoDaFonte.maior);
    await tester.pump();
    expect(alturaDoTexto(), closeTo(alturaPadrao * 1.25, 1));

    await tester.tap(find.text(textos.configuracoesDensidadeEspacosa));
    await aguardarNoDisco((preferencias) => preferencias.densidade == Densidade.espacosa);
    await tester.pump();
    expect(espacoEntreCartoes(), 16);
    expect(carregarPreferencias().reduzirMovimento, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('# geral'));
    await tester.tap(find.text('# geral'));
    await aguardar(tester, find.text('fonte dois'));
    expect(alturaDoTexto(), closeTo(alturaPadrao * 1.25, 1));
    expect(espacoEntreCartoes(), 16);

    await definirPreferencias(novas: preferenciasPadrao);
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets(
    'configurações: o alto contraste troca o tema do aplicativo real, vai ao disco e vale na próxima abertura',
    (
      tester,
    ) async {
      final textos = lookupTextos(const Locale('pt'));
      await definirPreferencias(novas: preferenciasPadrao);
      await tester.pumpWidget(const Aplicativo());
      await aguardar(tester, find.text('E-mail'));
      await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
      await aguardar(tester, find.text('# geral'));
      Tema temaDoCanal() => tester.element(find.text('# geral')).tema;
      Finder bordaDeRepousoDoCanal(Color cor) => find.ancestor(
        of: find.text('# geral'),
        matching: find.byWidgetPredicate(
          (item) =>
              item is DecoratedBox &&
              item.decoration is BoxDecoration &&
              (item.decoration as BoxDecoration).border == Border.all(color: cor),
        ),
      );
      expect(temaDoCanal(), equals(Tema.fabrica));

      await tester.tap(
        find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == textos.configuracoesTitulo),
      );
      await aguardar(tester, find.byType(PainelDeAbas));
      await tester.tap(find.widgetWithText(ItemDeLista, textos.configuracoesAbaAcessibilidade));
      await aguardar(tester, find.text(textos.configuracoesAcessibilidadeAltoContraste));

      await tester.tap(find.text(textos.configuracoesAcessibilidadeAltoContraste));
      final fim = DateTime.now().add(_limite);
      while (!carregarPreferencias().altoContraste && DateTime.now().isBefore(fim)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump();
      expect(carregarPreferencias().altoContraste, isTrue);
      expect(carregarPreferencias().reduzirMovimento, isFalse);
      expect(temaDoCanal(), equals(Tema.altoContraste));
      expect(bordaDeRepousoDoCanal(Cores.borderDimAlto), findsWidgets);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(const Aplicativo());
      await aguardar(tester, find.text('# geral'));
      expect(temaDoCanal(), equals(Tema.altoContraste));

      await definirPreferencias(novas: preferenciasPadrao);
      await tester.tap(find.text('Sair'));
      await aguardar(tester, find.text('E-mail'));
    },
  );

  testWidgets('configurações: escolher um tema troca o aplicativo real, vai ao disco e vale na próxima abertura', (
    tester,
  ) async {
    final textos = lookupTextos(const Locale('pt'));
    final solar = Tema.derivar(destaque: 'gold', fundo: 'void');
    await definirPreferencias(novas: preferenciasPadrao);
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await aguardar(tester, find.text('# geral'));
    Tema temaDoCanal() => tester.element(find.text('# geral')).tema;
    expect(temaDoCanal(), equals(Tema.fabrica));

    await tester.tap(
      find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == textos.configuracoesTitulo),
    );
    await aguardar(tester, find.byType(PainelDeAbas));
    await tester.tap(find.widgetWithText(ItemDeLista, textos.configuracoesAbaAparencia));
    await aguardar(tester, find.text('Solar'));
    await tester.ensureVisible(find.text('Solar'));
    await tester.pump();

    await tester.tap(find.text('Solar'));
    final fim = DateTime.now().add(_limite);
    while (carregarPreferencias().destaque != 'gold' && DateTime.now().isBefore(fim)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump();
    expect(carregarPreferencias().destaque, 'gold');
    expect(carregarPreferencias().fundo, 'void');
    expect(carregarPreferencias().altoContraste, isFalse);
    expect(temaDoCanal(), solar);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('# geral'));
    expect(temaDoCanal(), solar);

    await definirPreferencias(novas: preferenciasPadrao);
    await enviarTemaParaAConta(destaque: preferenciasPadrao.destaque, fundo: preferenciasPadrao.fundo);
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('busca: Ctrl+F acha uma mensagem antiga de outro canal, abre o canal e rola até ela', (tester) async {
    await abrirGeral(tester);
    expect(find.text('aviso 0'), findsNothing);

    await ctrlF(tester);
    await aguardar(tester, campoDaBusca);
    await tester.enterText(campoDaBusca, 'aviso 0');
    await aguardar(tester, find.text('1 mensagem encontrada'));
    expect(find.text('# avisos · Órbita'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byType(CorpoDaBusca), matching: find.byType(ItemDeLista)));
    await aguardarAusente(tester, find.byType(CorpoDaBusca));
    await aguardar(tester, find.text('aviso 0'));
    await aguardarFundo(tester, 'aviso 0', Cores.overlay);

    final lista = tester.getRect(
      find.descendant(of: find.byType(ColunaDaConversa), matching: find.byType(Cartao)).first,
    );
    final cartao = tester.getRect(cartaoDaMensagem('aviso 0'));
    expect(
      lista.contains(cartao.topLeft) && lista.contains(cartao.bottomRight),
      isTrue,
      reason: '$cartao fora de $lista',
    );
    expect(find.text('aviso 69'), findsNothing);
    await aguardarFundo(tester, 'aviso 0', Cores.raised);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('busca: a lupa da barra abre, ignora maiúsculas, mostra o autor e o termo sem achados, e Esc fecha', (
    tester,
  ) async {
    await abrirGeral(tester);
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));
    final id = await tester.runAsync(() => falarComoOutra('busca única Zebra Sete'));
    await aguardar(tester, find.text('busca única Zebra Sete'));

    await tester.tap(find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == 'Buscar mensagens'));
    await aguardar(tester, campoDaBusca);
    await tester.enterText(campoDaBusca, 'ZEBRA sete');
    await aguardar(tester, find.text('1 mensagem encontrada'));
    expect(find.descendant(of: find.byType(CorpoDaBusca), matching: find.text('Outra Pessoa')), findsOneWidget);
    expect(find.descendant(of: find.byType(CorpoDaBusca), matching: find.text('# geral · Órbita')), findsOneWidget);

    await tester.enterText(campoDaBusca, 'zzz inexistente');
    await aguardar(tester, find.text('Nenhuma mensagem encontrada para “zzz inexistente”.'));

    await tester.enterText(campoDaBusca, 'z');
    await aguardar(tester, find.text(lookupTextos(const Locale('pt')).buscaOciosa));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await aguardarAusente(tester, find.byType(CorpoDaBusca));

    await tester.runAsync(() => apagarComoOutra(id!));
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('fixadas: o menu fixa na API real, a marca aparece, o painel lista e Desafixar tira tudo', (
    tester,
  ) async {
    const texto = 'mensagem para fixar';
    await abrirGeral(tester);
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));
    final id = await tester.runAsync(() => falarComoOutra(texto));
    await aguardar(tester, find.text(texto));
    final geral = await canalGeral(tester);
    final marca = find.descendant(of: cartaoDaMensagem(texto), matching: find.byIcon(LucideIcons.pin));
    expect(marca, findsNothing);

    await abrirMenuDaMensagem(tester, texto);
    await tester.tap(find.text('Fixar mensagem'));
    await aguardar(tester, marca);
    final fixadas = await tester.runAsync(() => listarFixadas(canal: geral.id));
    expect([for (final fixada in fixadas!) fixada.id], [id]);

    await tester.tap(alfineteDasFixadas);
    await aguardar(tester, find.byType(LinhaDaFixada));
    expect(find.descendant(of: find.byType(LinhaDaFixada), matching: find.text(texto)), findsOneWidget);
    expect(find.descendant(of: find.byType(LinhaDaFixada), matching: find.text('Outra Pessoa')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await aguardarAusente(tester, find.byType(LinhaDaFixada));

    await abrirMenuDaMensagem(tester, texto);
    await tester.tap(find.text('Desafixar mensagem'));
    await aguardarAusente(tester, marca);
    expect(await tester.runAsync(() => listarFixadas(canal: geral.id)), isEmpty);

    await tester.runAsync(() => apagarComoOutra(id!));
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('fixadas: quem fixa a própria mensagem em outro lugar muda a marca e o painel aberto ao vivo', (
    tester,
  ) async {
    const texto = 'fixada por quem escreveu';
    await abrirGeral(tester);
    await tester.runAsync(() => Future<void>.delayed(_paraConectarAoVivo));
    final id = await tester.runAsync(() => falarComoOutra(texto));
    await aguardar(tester, find.text(texto));
    final marca = find.descendant(of: cartaoDaMensagem(texto), matching: find.byIcon(LucideIcons.pin));

    await tester.runAsync(() => comoOutra('POST', mensagem: id, sufixo: '/pin'));
    await aguardar(tester, marca);

    await tester.tap(alfineteDasFixadas);
    await aguardar(tester, find.byType(LinhaDaFixada));

    await tester.runAsync(() => comoOutra('DELETE', mensagem: id, sufixo: '/pin'));
    await aguardarAusente(tester, marca);
    await aguardar(tester, find.text(lookupTextos(const Locale('pt')).fixadasVazia));
    expect(find.byType(LinhaDaFixada), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await aguardarAusente(tester, find.text(lookupTextos(const Locale('pt')).fixadasVazia));
    await tester.runAsync(() => apagarComoOutra(id!));
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('fixadas: tocar numa fixada antiga pede as páginas anteriores e leva até ela', (tester) async {
    await abrirGeral(tester);
    final achados = await tester.runAsync(() => buscarMensagens(termo: 'aviso 0'));
    final antiga = achados!.single;
    await tester.runAsync(() => fixarMensagem(canal: antiga.canal, mensagem: antiga.mensagem));

    await tester.tap(find.text('# avisos'));
    await aguardar(tester, find.text('aviso 69'));
    expect(find.text('aviso 0'), findsNothing);

    await tester.tap(alfineteDasFixadas);
    await aguardar(tester, find.byType(LinhaDaFixada));
    await tester.tap(find.byType(LinhaDaFixada));
    await aguardarAusente(tester, find.byType(LinhaDaFixada));
    await aguardar(tester, find.text('aviso 0'));
    await aguardarFundo(tester, 'aviso 0', Cores.overlay);

    final lista = tester.getRect(
      find.descendant(of: find.byType(ColunaDaConversa), matching: find.byType(Cartao)).first,
    );
    final cartao = tester.getRect(cartaoDaMensagem('aviso 0'));
    expect(
      lista.contains(cartao.topLeft) && lista.contains(cartao.bottomRight),
      isTrue,
      reason: '$cartao fora de $lista',
    );
    expect(find.text('aviso 69'), findsNothing);
    await aguardarFundo(tester, 'aviso 0', Cores.raised);

    await tester.runAsync(() => desafixarMensagem(canal: antiga.canal, mensagem: antiga.mensagem));
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('seletor: sem a chave do GIPHY o servidor diz que não há GIFs, e o núcleo recusa GIF fora do https', (
    tester,
  ) async {
    await abrirGeral(tester);
    final geral = await canalGeral(tester);
    final antes = {for (final mensagem in await ultimasDoGeral(tester)) mensagem.id};

    expect(await tester.runAsync(gifsDisponiveis), isFalse);
    expect(await tester.runAsync(erroAoListarGifs), ErroDeAcesso.servidor);
    expect(
      await tester.runAsync(() => erroAoEnviarGif(geral.id, gifDoGiphy(url: 'http://media.giphy.com/e2e.gif'))),
      ErroDeAcesso.dadosInvalidos,
    );
    expect((await ultimasDoGeral(tester)).where((mensagem) => !antes.contains(mensagem.id)), isEmpty);

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('seletor: o GIF do GIPHY enviado pelo núcleo é aceito pela API no canal e no sussurro', (tester) async {
    await abrirGeral(tester);
    final geral = await canalGeral(tester);
    final gato = gifDoGiphy();

    final noCanal = (await tester.runAsync(() => enviarGifNoCanal(canal: geral.id, gif: gato)))!;
    expect(noCanal.conteudo, isEmpty);
    final anexo = noCanal.anexos.single;
    expect(anexo.url, gato.url);
    expect(anexo.tipo, 'image/gif');
    expect(anexo.nome, 'gato dançando.gif');
    expect((anexo.largura, anexo.altura, anexo.figurinha), (480, 270, false));
    expect((await ultimasDoGeral(tester)).map((mensagem) => mensagem.id), contains(noCanal.id));

    final conversa = (await tester.runAsync(listarSussurros))!.firstWhere((sussurro) => sussurro.com == 'Outra Pessoa');
    final noSussurro = (await tester.runAsync(() => enviarGifNoSussurro(conversa: conversa.id, gif: gato)))!;
    expect(noSussurro.anexos.single.url, gato.url);
    expect((await mensagensDoSussurro(tester, 'Outra Pessoa')).map((mensagem) => mensagem.id), contains(noSussurro.id));

    await tester.runAsync(() => apagarMensagem(canal: geral.id, mensagem: noCanal.id));
    await tester.runAsync(() => apagarNoSussurro(conversa: conversa.id, mensagem: noSussurro.id));
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });

  testWidgets('seletor: sem GIFs o diálogo mostra só as figurinhas da constelação, e a escolhida chega ao canal', (
    tester,
  ) async {
    await abrirGeral(tester);
    final constelacao = (await tester.runAsync(listarConstelacoes))!.first;
    final geral = await canalGeral(tester);
    final figurinha = (await tester.runAsync(() => criarFigurinhaDaConstelacao(constelacao.id, 'aceno')))!;

    await tester.tap(botaoDoSeletor);
    await aguardar(tester, celulaDoSeletor('aceno'));
    expect(find.byType(Segmentos<AbaDoSeletor>), findsNothing);
    expect(find.text('Buscar GIFs'), findsNothing);

    await tester.tap(celulaDoSeletor('aceno'));
    await aguardarAusente(tester, celulaDoSeletor('aceno'));
    await aguardarFigurinha(tester);

    final enviada = (await ultimasDoGeral(tester)).last;
    expect(enviada.conteudo, isEmpty);
    final anexo = enviada.anexos.single;
    expect((anexo.url, anexo.tipo, anexo.figurinha), (arquivoDoServidor('e2e.png'), 'image/png', true));

    await tester.runAsync(() => apagarMensagem(canal: geral.id, mensagem: enviada.id));
    await tester.runAsync(() => removerFigurinhaDaConstelacao(constelacao.id, figurinha));
    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
  });
  testWidgets('emojis: o núcleo grava os recentes em disco, guarda só os 24 últimos e recusa emoji inválido', (
    tester,
  ) async {
    final escolhidos = [for (var i = 0; i < 30; i++) String.fromCharCode(0x1F600 + i)];
    for (final emoji in escolhidos) {
      await registrarEmojiRecente(emoji: emoji);
    }
    expect(listarEmojisRecentes(), escolhidos.reversed.take(24).toList());

    final devolvidos = await registrarEmojiRecente(emoji: escolhidos.first);
    expect(devolvidos, [escolhidos.first, ...escolhidos.reversed.take(23)]);
    expect(listarEmojisRecentes(), devolvidos);

    for (final invalido in ['', ' ', '😀 🔥', '😀\n']) {
      await expectLater(registrarEmojiRecente(emoji: invalido), throwsA(anything));
    }
    expect(listarEmojisRecentes(), devolvidos);
  });

  testWidgets(
    'emojis: o diálogo escreve onde está o cursor, o foco volta ao campo, a API recebe o emoji e ele vira recente',
    (
      tester,
    ) async {
      await tester.runAsync(() => registrarEmojiRecente(emoji: '🔥'));
      await abrirGeral(tester);
      final geral = await canalGeral(tester);
      final antes = {for (final mensagem in await ultimasDoGeral(tester)) mensagem.id};
      EditableText campo() => tester.widget<EditableText>(find.byType(EditableText).first);

      await tester.tap(find.byType(EditableText));
      await tester.enterText(find.byType(EditableText), 'bom dia');
      campo().controller.selection = const TextSelection.collapsed(offset: 3);
      await tester.tap(botaoDeEmoji);
      await aguardar(tester, botaoDoKit('🔥'));
      expect(tester.getTopLeft(botaoDoKit('🔥')).dx, lessThan(tester.getTopLeft(botaoDoKit('Rostos')).dx));

      await tester.tap(botaoDoKit('🔥'));
      await tester.pump();
      expect(campo().controller.text, 'bom🔥 dia');
      await tester.tap(botaoDoKit('Rostos'));
      await tester.pump();
      await tester.tap(botaoDoKit('😎'));
      await tester.pump();
      expect(campo().controller.text, 'bom🔥😎 dia');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await aguardarAusente(tester, find.text('Buscar emoji'));
      expect(campo().focusNode.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await aguardar(tester, find.text('bom🔥😎 dia'));

      final enviada = (await ultimasDoGeral(tester)).firstWhere((mensagem) => !antes.contains(mensagem.id));
      expect(enviada.conteudo, 'bom🔥😎 dia');
      expect(listarEmojisRecentes().take(2), ['😎', '🔥']);

      await tester.tap(botaoDeEmoji);
      await aguardar(tester, botaoDoKit('😎'));
      expect(tester.getTopLeft(botaoDoKit('😎')).dx, lessThan(tester.getTopLeft(botaoDoKit('🔥')).dx));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await aguardarAusente(tester, find.text('Buscar emoji'));

      await tester.runAsync(() => apagarMensagem(canal: geral.id, mensagem: enviada.id));
      await tester.tap(find.text('Sair'));
      await aguardar(tester, find.text('E-mail'));
    },
  );
}
