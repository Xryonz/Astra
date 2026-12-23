import 'package:astra_app/src/rust/api/emojis_recentes.dart' as emojis_recentes;
import 'package:astra_app/src/rust/api/figurinhas.dart' as figurinhas;
import 'package:astra_app/src/rust/api/figurinhas.dart' show Figurinha;
import 'package:astra_app/src/rust/api/gifs.dart' as gifs;
import 'package:astra_app/src/rust/api/gifs.dart' show Gif, PaginaDeGifs;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;

typedef EnvioEscolhido = Future<Mensagem> Function(String? respondeA);

class FigurinhasDoSeletor {
  const FigurinhasDoSeletor({required this.listar, required this.enviar});

  final Future<List<Figurinha>> Function() listar;
  final Future<Mensagem> Function(Figurinha figurinha, String? respondeA) enviar;
}

class EmojisDoSeletor {
  const EmojisDoSeletor({required this.recentes, required this.registrar});

  final List<String> Function() recentes;
  final Future<void> Function(String emoji) registrar;
}

class EnvioDoSeletor {
  const EnvioDoSeletor({
    required this.gifsDisponiveis,
    required this.listarGifs,
    required this.enviarGif,
    this.figurinhas,
    this.emojis,
  });

  final Future<bool> Function() gifsDisponiveis;
  final Future<PaginaDeGifs> Function({String? termo, String? posicao}) listarGifs;
  final Future<Mensagem> Function(Gif gif, String? respondeA) enviarGif;
  final FigurinhasDoSeletor? figurinhas;
  final EmojisDoSeletor? emojis;
}

class ApiDoSeletor {
  const ApiDoSeletor({
    this.gifsDisponiveis = gifs.gifsDisponiveis,
    this.listarGifs = gifs.listarGifs,
    this.enviarGifNoCanal = gifs.enviarGifNoCanal,
    this.enviarGifNoSussurro = gifs.enviarGifNoSussurro,
    this.listarFigurinhas = figurinhas.listarFigurinhas,
    this.enviarFigurinha = figurinhas.enviarFigurinha,
    this.listarEmojisRecentes = emojis_recentes.listarEmojisRecentes,
    this.registrarEmojiRecente = emojis_recentes.registrarEmojiRecente,
  });

  final Future<bool> Function() gifsDisponiveis;
  final Future<PaginaDeGifs> Function({String? termo, String? posicao}) listarGifs;
  final Future<Mensagem> Function({required String canal, required Gif gif, String? respondeA}) enviarGifNoCanal;
  final Future<Mensagem> Function({required String conversa, required Gif gif, String? respondeA}) enviarGifNoSussurro;
  final Future<List<Figurinha>> Function({required String constelacao}) listarFigurinhas;
  final Future<Mensagem> Function({required String canal, required Figurinha figurinha, String? respondeA})
  enviarFigurinha;
  final List<String> Function() listarEmojisRecentes;
  final Future<List<String>> Function({required String emoji}) registrarEmojiRecente;

  EmojisDoSeletor get _emojis => EmojisDoSeletor(
    recentes: listarEmojisRecentes,
    registrar: (emoji) => registrarEmojiRecente(emoji: emoji),
  );

  EnvioDoSeletor paraCanal({required String canal, required String constelacao}) => EnvioDoSeletor(
    gifsDisponiveis: gifsDisponiveis,
    listarGifs: listarGifs,
    enviarGif: (gif, respondeA) => enviarGifNoCanal(canal: canal, gif: gif, respondeA: respondeA),
    figurinhas: FigurinhasDoSeletor(
      listar: () => listarFigurinhas(constelacao: constelacao),
      enviar: (figurinha, respondeA) => enviarFigurinha(canal: canal, figurinha: figurinha, respondeA: respondeA),
    ),
    emojis: _emojis,
  );

  EnvioDoSeletor paraSussurro(String conversa) => EnvioDoSeletor(
    gifsDisponiveis: gifsDisponiveis,
    listarGifs: listarGifs,
    enviarGif: (gif, respondeA) => enviarGifNoSussurro(conversa: conversa, gif: gif, respondeA: respondeA),
    emojis: _emojis,
  );
}
