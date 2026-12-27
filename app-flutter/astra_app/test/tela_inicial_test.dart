import 'dart:async';

import 'package:astra_app/ao_vivo.dart' show AoVivo;
import 'package:astra_app/api_de_busca.dart' show ApiDeBusca;
import 'package:astra_app/api_de_fixadas.dart' show ApiDeFixadas;
import 'package:astra_app/api_de_sussurros.dart' show ApiDeSussurros;
import 'package:astra_app/api_do_seletor.dart' show ApiDoSeletor;
import 'package:astra_app/busca/dialogo_da_busca.dart' show CorpoDaBusca;
import 'package:astra_app/conversa.dart' show ColunaDaConversa;
import 'package:astra_app/edicao_do_perfil.dart' show EdicaoDoPerfil;
import 'package:astra_app/falha.dart' show Falha;
import 'package:astra_app/l10n/textos.dart' show Textos;
import 'package:astra_app/preferencias.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, PresencaAoVivo, TipoDeAviso, TipoDePresenca;
import 'package:astra_app/src/rust/api/busca.dart' show ResultadoDeBusca;
import 'package:astra_app/src/rust/api/constelacoes.dart' show Canal, Constelacao, GrupoDeCanais;
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show PerfilEditavel;
import 'package:astra_app/src/rust/api/figurinhas.dart' show Figurinha;
import 'package:astra_app/src/rust/api/gifs.dart' show Gif, PaginaDeGifs;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros, Membro;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/perfil.dart' show EstadoDePresenca, PerfilDaPessoa;
import 'package:astra_app/src/rust/api/perfil_ao_vivo.dart' show PerfilAoVivo;
import 'package:astra_app/src/rust/api/preferencias.dart' show Preferencias;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso, Usuario;
import 'package:astra_app/src/rust/api/sussurros.dart' show Sussurro;
import 'package:astra_app/src/rust/api/voz.dart' show EstadoDaVoz, FaseDaVoz, ParticipanteDaVoz;
import 'package:astra_app/src/rust/api/voz_ao_vivo.dart' show PessoasNaSalaDeVoz, PresencaDeVoz;
import 'package:astra_app/tela_inicial.dart';
import 'package:astra_app/tela_inicial/barra_de_voz.dart' show BarraDeVoz;
import 'package:astra_app/tela_inicial/coluna_de_canais.dart' show ColunaDeCanais;
import 'package:astra_app/titulo_da_coluna.dart' show TituloDaColuna;
import 'package:astra_app/voz.dart' show Voz;
import 'package:astra_ui/astra_ui.dart'
    show
        AvatarDeInicial,
        BarraLateral,
        Botao,
        BotaoDeVoltar,
        BotaoIcone,
        Cartao,
        CartaoDeMensagem,
        CelulaDeImagem,
        Cores,
        Duracoes,
        Espacos,
        Etiqueta,
        FaixaDoPerfil,
        ItemDaBarra,
        ItemDeLista,
        Medidas,
        PlacaDeCor,
        Presenca,
        SinalDePresenca,
        Tema,
        TemaDoAstra;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'apoio/textos_de_teste.dart';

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

Future<List<GrupoDeMembros>> semMembros({required String constelacao}) async => [];

Future<PerfilDaPessoa> semPerfil({required String pessoa}) =>
    throw StateError('pediu o perfil de $pessoa sem ninguém esperar');

Future<Mensagem> semEnvio({required String canal, required String conteudo, String? respondeA}) =>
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

const semSussurros = ApiDeSussurros(
  listar: _semLista,
  abrir: _semAbertura,
  listarMensagens: _semPagina,
  enviar: _semEnvioDeSussurro,
  apagar: _semExclusaoDeSussurro,
);

Future<DadosDaConta> semConta() => throw StateError('leu a conta sem ninguém esperar');

const perfilDeAna = PerfilEditavel(nome: 'Ana Souza', pronomes: 'ela/dela', sobreMim: 'Gosto de café.');

Future<PerfilEditavel> _perfilDeAnaPronto() async => perfilDeAna;

Future<PerfilEditavel> _salvarSemEfeito({required PerfilEditavel original, required PerfilEditavel novo}) async => novo;

const semEdicaoDoPerfil = EdicaoDoPerfil(obter: _perfilDeAnaPronto, salvar: _salvarSemEfeito);

void semAviso() {}

final semPreferencias = ValueNotifier(preferenciasPadrao);

void semGravar(Preferencias novas) => throw StateError('gravou a preferência sem ninguém esperar');

const semAoVivo = AoVivo(
  iniciar: _semEventos,
  iniciarPresenca: _semPresencas,
  iniciarPerfis: _semPerfis,
  parar: _nada,
  acompanhar: _ninguem,
  acompanharSussurro: _nenhuma,
);

const semVoz = Voz(
  lerPresenca: _semSalasDeVoz,
  iniciarPresenca: _semAvisosDeVoz,
  iniciar: _semEstadosDeVoz,
  entrar: _semEntradaNaVoz,
  sair: _nada,
  silenciar: _semSilencio,
  ensurdecer: _semSurdez,
);

Stream<EstadoDaVoz> _semEstadosDeVoz() => const Stream.empty();

void _semEntradaNaVoz({required String canal}) => throw StateError('entrou na voz em $canal sem ninguém esperar');

void _semSilencio({required bool silenciado}) => throw StateError('silenciou o microfone sem ninguém esperar');

void _semSurdez({required bool ensurdecido}) => throw StateError('ensurdeceu sem ninguém esperar');

Future<List<PessoasNaSalaDeVoz>> _semSalasDeVoz({required List<String> canais}) async => const [];

Stream<PresencaDeVoz> _semAvisosDeVoz() => const Stream.empty();

Future<Sussurro> _semAbertura({required String pessoa}) =>
    throw StateError('abriu o sussurro com $pessoa sem ninguém esperar');

Future<List<Sussurro>> _semLista() => throw StateError('listou os sussurros sem ninguém esperar');

Future<PaginaDeMensagens> _semPagina({required String conversa, String? antes}) =>
    throw StateError('leu o sussurro $conversa sem ninguém esperar');

Future<Mensagem> _semEnvioDeSussurro({required String conversa, required String conteudo, String? respondeA}) =>
    throw StateError('enviou "$conteudo" no sussurro $conversa sem ninguém esperar');

Future<void> _semExclusaoDeSussurro({required String conversa, required String mensagem}) =>
    throw StateError('apagou $mensagem no sussurro $conversa sem ninguém esperar');

Stream<MensagemAoVivo> _semEventos() => const Stream.empty();

Stream<PresencaAoVivo> _semPresencas() => const Stream.empty();

Stream<PerfilAoVivo> _semPerfis() => const Stream.empty();

int _ordemDaLista(Membro a, Membro b) {
  if (a.online != b.online) return a.online ? -1 : 1;
  return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
}

List<GrupoDeMembros> presencaDeTeste({
  required List<GrupoDeMembros> grupos,
  required String pessoa,
  required bool online,
}) => [
  for (final grupo in grupos)
    GrupoDeMembros(
      titulo: grupo.titulo,
      membros: [
        for (final membro in grupo.membros)
          Membro(
            id: membro.id,
            nome: membro.nome,
            online: membro.id == pessoa ? online : membro.online,
            cargos: membro.cargos,
          ),
      ]..sort(_ordemDaLista),
    ),
];

List<GrupoDeMembros> perfilNosMembrosDeTeste({required List<GrupoDeMembros> grupos, required PerfilAoVivo perfil}) => [
  for (final grupo in grupos)
    GrupoDeMembros(
      titulo: grupo.titulo,
      membros: [
        for (final membro in grupo.membros)
          membro.id == perfil.pessoa
              ? Membro(
                  id: membro.id,
                  nome: perfil.nome,
                  online: membro.online,
                  cargos: membro.cargos,
                  avatar: perfil.avatar,
                )
              : membro,
      ]..sort(_ordemDaLista),
    ),
];

List<Sussurro> perfilNosSussurrosDeTeste({required List<Sussurro> sussurros, required PerfilAoVivo perfil}) => [
  for (final sussurro in sussurros)
    sussurro.pessoa == perfil.pessoa
        ? Sussurro(id: sussurro.id, com: perfil.nome, pessoa: sussurro.pessoa, avatar: perfil.avatar)
        : sussurro,
];

void _nada() {}

void _ninguem({String? canal}) {}

void _nenhuma({String? conversa}) {}

class AoVivoFalso {
  final eventos = StreamController<MensagemAoVivo>();
  final presencas = StreamController<PresencaAoVivo>();
  final perfis = StreamController<PerfilAoVivo>();
  final acompanhados = <String?>[];
  final acompanhadosDeSussurro = <String?>[];
  var iniciadas = 0;
  var paradas = 0;

  AoVivo get ao => AoVivo(
    iniciar: () {
      iniciadas++;
      return eventos.stream;
    },
    iniciarPresenca: () => presencas.stream,
    iniciarPerfis: () => perfis.stream,
    perfilNosMembros: perfilNosMembrosDeTeste,
    perfilNosSussurros: perfilNosSussurrosDeTeste,
    parar: () => paradas++,
    acompanhar: ({canal}) => acompanhados.add(canal),
    acompanharSussurro: ({conversa}) => acompanhadosDeSussurro.add(conversa),
  );
}

class VozFalsa {
  final avisos = StreamController<PresencaDeVoz>.broadcast();
  final estados = StreamController<EstadoDaVoz>.broadcast();
  final pedidos = <List<String>>[];
  final comandos = <String>[];
  var naSala = const <PessoasNaSalaDeVoz>[];
  var iniciadas = 0;

  Voz get ao => Voz(
    lerPresenca: ({required canais}) async {
      pedidos.add(List.of(canais));
      return naSala;
    },
    iniciarPresenca: () => avisos.stream,
    iniciar: () {
      iniciadas++;
      return estados.stream;
    },
    entrar: ({required canal}) => comandos.add('entrar $canal'),
    sair: () => comandos.add('sair'),
    silenciar: ({required silenciado}) => comandos.add('silenciar $silenciado'),
    ensurdecer: ({required ensurdecido}) => comandos.add('ensurdecer $ensurdecido'),
  );

  Future<void> emitir(WidgetTester tester, EstadoDaVoz estado) async {
    estados.add(estado);
    await tester.idle();
    await tester.pump();
  }
}

Mensagem fala(String id, String autor, String texto, {String autorId = ''}) => Mensagem(
  id: id,
  autor: autor,
  autorId: autorId,
  conteudo: texto,
  criadaEm: DateTime.now().toUtc().toIso8601String(),
  editada: false,
  fixada: false,
  anexos: [],
);

Finder get conversa => find.byType(ColunaDaConversa);

Finder tituloDaConversa(String nome) => find.descendant(of: conversa, matching: find.text('# $nome'));

Constelacao numerada(int i) => Constelacao(id: 'c$i', nome: 'Constelação $i', membros: i, online: 0, grupos: const []);

Widget tela({
  required Future<List<Constelacao>> Function() listar,
  Future<List<Mensagem>> Function({required String canal}) mensagens = semMensagens,
  Future<List<GrupoDeMembros>> Function({required String constelacao}) membros = semMembros,
  Future<PerfilDaPessoa> Function({required String pessoa}) perfil = semPerfil,
  AplicarPresenca aplicarPresenca = presencaDeTeste,
  Future<PaginaDeMensagens> Function({required String canal, String? antes})? paginas,
  Future<Mensagem> Function({required String canal, required String conteudo, String? respondeA}) envio = semEnvio,
  Future<String> Function({required String canal, required String mensagem, required String conteudo}) edicao =
      semEdicao,
  Future<void> Function({required String canal, required String mensagem}) exclusao = semExclusao,
  VoidCallback? sair,
  AoVivo aoVivo = semAoVivo,
  Voz voz = semVoz,
  ApiDeSussurros sussurros = semSussurros,
  ApiDeBusca busca = const ApiDeBusca(),
  ApiDeFixadas fixadas = const ApiDeFixadas(),
  ApiDoSeletor? seletor,
  Future<DadosDaConta> Function() obterConta = semConta,
  EdicaoDoPerfil edicaoDoPerfil = semEdicaoDoPerfil,
  VoidCallback aoSalvarPerfil = semAviso,
  ValueNotifier<Preferencias>? preferencias,
  ValueChanged<Preferencias> aoMudarPreferencias = semGravar,
  Size tamanho = const Size(800, 600),
}) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(size: tamanho),
      child: FocusScope(
        child: TelaInicial(
          usuario: pessoa,
          sair: sair ?? () {},
          listarConstelacoes: listar,
          listarMembros: membros,
          obterPerfil: perfil,
          aplicarPresenca: aplicarPresenca,
          listarMensagens:
              paginas ??
              ({required canal, antes}) =>
                  mensagens(canal: canal).then((lista) => PaginaDeMensagens(mensagens: lista))..ignore(),
          enviarMensagem: envio,
          editarMensagem: edicao,
          apagarMensagem: exclusao,
          aoVivo: aoVivo,
          voz: voz,
          sussurros: sussurros,
          busca: busca,
          fixadas: fixadas,
          seletor: seletor,
          obterConta: obterConta,
          edicaoDoPerfil: edicaoDoPerfil,
          aoSalvarPerfil: aoSalvarPerfil,
          versao: () => '0.1.0',
          preferencias: preferencias ?? semPreferencias,
          aoMudarPreferencias: aoMudarPreferencias,
        ),
      ),
    ),
  ),
);

Finder get tileDeSussurros => find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == 'Sussurros');

Finder get tiles => find.byWidgetPredicate(
  (item) =>
      item is ItemDaBarra &&
      item.rotulo != 'Sussurros' &&
      item.rotulo != 'Buscar mensagens' &&
      item.rotulo != 'Configurações',
);

Finder get barras => find.byType(BarraLateral);

Future<void> passarMouse(WidgetTester tester, Finder alvo) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: const Offset(790, 590));
  addTearDown(mouse.removePointer);
  await mouse.moveTo(tester.getCenter(alvo));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
}

const gruposDeMembros = [
  GrupoDeMembros(
    titulo: 'Trickster',
    membros: [
      Membro(id: 'u2', nome: 'Beto', online: true, cargos: []),
      Membro(id: 'u3', nome: 'ana', online: false, cargos: []),
    ],
  ),
  GrupoDeMembros(
    titulo: 'Membros',
    membros: [Membro(id: 'u1', nome: 'Pessoa de Teste', online: true, cargos: [])],
  ),
];

Future<List<GrupoDeMembros>> comMembros({required String constelacao}) async => gruposDeMembros;

Future<void> abrirLarga(
  WidgetTester tester, {
  double largura = 1280,
  List<Constelacao> constelacoes = const [orbita],
  Future<List<GrupoDeMembros>> Function({required String constelacao}) membros = comMembros,
  Future<PerfilDaPessoa> Function({required String pessoa}) perfil = semPerfil,
  AoVivo aoVivo = semAoVivo,
  Voz voz = semVoz,
  AplicarPresenca aplicarPresenca = presencaDeTeste,
  ApiDeSussurros sussurros = semSussurros,
  VoidCallback aoSalvarPerfil = semAviso,
}) async {
  tester.view.physicalSize = Size(largura, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    tela(
      listar: () async => constelacoes,
      membros: membros,
      perfil: perfil,
      aoVivo: aoVivo,
      voz: voz,
      aplicarPresenca: aplicarPresenca,
      sussurros: sussurros,
      aoSalvarPerfil: aoSalvarPerfil,
      tamanho: Size(largura, 720),
    ),
  );
  await tester.pump();
  await tester.pump();
}

PerfilDaPessoa perfilCom({
  String nome = 'Beto Souza',
  String usuario = 'beto',
  String? pronomes,
  String? emojiDoRecado,
  String? recado,
  String? bio,
  String? cor,
  String? banner,
  int bannerPosicaoY = 50,
  int bannerEscala = 100,
  EstadoDePresenca estado = EstadoDePresenca.online,
  String criadoEm = '2026-03-15T12:00:00.000Z',
  int amigos = 0,
  int constelacoes = 0,
}) => PerfilDaPessoa(
  nome: nome,
  usuario: usuario,
  pronomes: pronomes,
  emojiDoRecado: emojiDoRecado,
  recado: recado,
  bio: bio,
  cor: cor,
  banner: banner,
  bannerPosicaoY: bannerPosicaoY,
  bannerEscala: bannerEscala,
  estado: estado,
  criadoEm: criadoEm,
  amigosEmComum: amigos,
  constelacoesEmComum: constelacoes,
);

Future<PerfilDaPessoa> Function({required String pessoa}) perfilFixo(PerfilDaPessoa perfil) =>
    ({required pessoa}) async => perfil;

final perfilCompleto = perfilCom(
  pronomes: 'ele/dele',
  emojiDoRecado: '☕',
  recado: 'em foco',
  bio: 'Gosto de café e de mapas antigos.',
  estado: EstadoDePresenca.ausente,
  amigos: 4,
  constelacoes: 2,
);

Finder get cartaoDosMembros => find.ancestor(of: find.text('Trickster · 2'), matching: find.byType(Cartao)).first;

void main() {
  setUpAll(prepararDatas);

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

    await tester.drag(find.byType(ListView).at(1), const Offset(0, -20000));
    await tester.pump();

    expect(tiles.at(39).hitTestable(), findsOneWidget);
    expect(find.text('Sair').hitTestable(), findsOneWidget);
  });

  testWidgets('o leitor de tela lê nome e contagens de cada constelação como um item só', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(tela(listar: () async => [orbita]));
    await tester.pump();

    expect(
      find.bySemanticsLabel('órbita, 12 membros · 3 online, toque de novo para ver os membros'),
      findsOneWidget,
    );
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

    final sussurros = tester.getRect(barras.at(0));
    final constelacoes = tester.getRect(barras.at(1));
    final rodape = tester.getRect(barras.at(2));
    expect(sussurros.left, Espacos.margemDaJanela);
    expect(sussurros.top, Espacos.margemDaJanela);
    expect(constelacoes.left, Espacos.margemDaJanela);
    expect(constelacoes.top, sussurros.bottom + Espacos.rodapeDoDialogo);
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
        localizationsDelegates: Textos.localizationsDelegates,
        supportedLocales: Textos.supportedLocales,
        builder: (context, _) => TelaInicial(
          usuario: pessoa,
          sair: () {},
          listarConstelacoes: () async => muitas,
          listarMembros: semMembros,
          obterPerfil: semPerfil,
          aplicarPresenca: presencaDeTeste,
          listarMensagens: ({required canal, antes}) async => const PaginaDeMensagens(mensagens: []),
          enviarMensagem: semEnvio,
          editarMensagem: semEdicao,
          apagarMensagem: semExclusao,
          aoVivo: semAoVivo,
          voz: semVoz,
          sussurros: semSussurros,
          obterConta: semConta,
          edicaoDoPerfil: semEdicaoDoPerfil,
          aoSalvarPerfil: semAviso,
          versao: () => '0.1.0',
          preferencias: semPreferencias,
          aoMudarPreferencias: semGravar,
        ),
      ),
    );
    await tester.pump();

    double posicao() => tester.state<ScrollableState>(find.byType(Scrollable).at(1)).position.pixels;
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
    expect(tester.widgetList<BarraLateral>(barras).elementAt(1).selecionado, 0);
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
    expect(tester.widgetList<BarraLateral>(barras).elementAt(1).selecionado, 1);
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('^Sala'))),
      matchesSemantics(
        label: 'Sala, 1 membro · 0 online, toque de novo para ver os membros',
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

  testWidgets('a linha de canal segue com 10 dp de respiro vertical e 12 dp dos lados', (tester) async {
    await tester.pumpWidget(tela(listar: () async => [orbita]));
    await tester.pump();

    final linha = tester.getRect(find.ancestor(of: find.text('# geral'), matching: find.byType(ItemDeLista)));
    final texto = tester.getRect(find.text('# geral'));
    expect(texto.top - linha.top, Espacos.cartaoY);
    expect(texto.left - linha.left, Espacos.cartaoX);
    expect(linha.bottom - texto.bottom, Espacos.cartaoY);
  });

  testWidgets('a coluna de canais é um cartão de 10 dp e cada canal fica um degrau acima, com 8 dp', (tester) async {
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
    expect((fundoDaColuna.decoration as BoxDecoration).borderRadius, BorderRadius.circular(10));
    expect((fundoDoCanal.decoration as BoxDecoration).borderRadius, BorderRadius.circular(8));
    expect((fundoDaColuna.decoration as BoxDecoration).color, Cores.base);
    expect((fundoDoCanal.decoration as BoxDecoration).color, Cores.raised);
  });

  testWidgets('a coluna de canais e o canal só ganham borda de repouso no alto contraste', (tester) async {
    Border? bordaDe(Finder cartao) =>
        (tester.widget<DecoratedBox>(find.descendant(of: cartao, matching: find.byType(DecoratedBox)).first).decoration
                    as BoxDecoration)
                .border
            as Border?;
    final coluna = find.ancestor(of: find.byType(ItemDeLista).first, matching: find.byType(Cartao));
    final canal = find.descendant(of: find.byType(ItemDeLista).first, matching: find.byType(Cartao));

    await tester.pumpWidget(tela(listar: () async => [orbita]));
    await tester.pump();
    expect(bordaDe(coluna), isNull);
    expect(bordaDe(canal), isNull);

    await tester.pumpWidget(
      TemaDoAstra(
        tema: Tema.altoContraste,
        child: tela(listar: () async => [orbita]),
      ),
    );
    await tester.pump();
    expect(bordaDe(coluna), Border.all(color: Cores.borderDimAlto));
    expect(bordaDe(canal), Border.all(color: Cores.borderDimAlto));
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

  group('pessoas nas salas de voz', () {
    VozFalsa vozComBeto() => VozFalsa()
      ..naSala = const [
        PessoasNaSalaDeVoz(canal: 'ch3', pessoas: ['u2']),
      ];

    testWidgets('quem está na sala aparece sob o canal de voz, com o nome da lista de membros', (tester) async {
      final voz = vozComBeto();
      addTearDown(voz.avisos.close);
      await abrirLarga(tester, largura: 800, membros: comMembros, voz: voz.ao);

      expect(voz.pedidos, [
        ['ch3'],
      ]);
      expect(find.text('Beto'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Beto')).dy,
        greaterThan(tester.getTopLeft(find.text('voz · Sala de estar')).dy),
      );
    });

    testWidgets('quem entra na sala depois aparece sem nova leitura', (tester) async {
      final voz = vozComBeto();
      addTearDown(voz.avisos.close);
      await abrirLarga(tester, largura: 800, membros: comMembros, voz: voz.ao);

      voz.avisos.add(const PresencaDeVoz(canal: 'ch3', pessoa: 'u1', entrou: true));
      await tester.idle();
      await tester.pump();

      expect(find.text('Pessoa de Teste'), findsOneWidget);
      expect(voz.pedidos, hasLength(1));
    });

    testWidgets('em janela estreita os membros tomam o lugar dos canais e, ao voltar, a sala é lida de novo', (
      tester,
    ) async {
      final voz = vozComBeto();
      addTearDown(voz.avisos.close);
      await abrirLarga(tester, largura: 800, membros: comMembros, voz: voz.ao);

      await tester.tap(tiles.first);
      await tester.pump();
      await tester.pump();
      expect(find.text('voz · Sala de estar'), findsNothing);

      await tester.tap(tiles.first);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.text('Beto'), findsOneWidget);
      expect(voz.pedidos, hasLength(2));
    });

    testWidgets('trocar para uma constelação sem voz não pergunta nada sobre salas', (tester) async {
      final voz = vozComBeto();
      addTearDown(voz.avisos.close);
      await abrirLarga(tester, largura: 800, constelacoes: [orbita, sala], membros: comMembros, voz: voz.ao);
      expect(voz.pedidos, hasLength(1));

      await tester.tap(tiles.at(1));
      await tester.pump();
      await tester.pump();

      expect(find.text('# papo'), findsOneWidget);
      expect(find.text('Beto'), findsNothing);
      expect(voz.pedidos, hasLength(1));
    });
  });

  group('barra de voz', () {
    EstadoDaVoz estadoDaVoz({
      FaseDaVoz fase = FaseDaVoz.naSala,
      String? canal = 'ch3',
      bool mudo = true,
      bool surdo = false,
      bool euFalando = false,
    }) => EstadoDaVoz(
      fase: fase,
      canal: canal,
      participantes: const [],
      euFalando: euFalando,
      mudo: mudo,
      surdo: surdo,
    );

    final barraDeVoz = find.byType(BarraDeVoz);

    Future<VozFalsa> abrirComVoz(WidgetTester tester, {double largura = 800}) async {
      final voz = VozFalsa();
      addTearDown(voz.estados.close);
      addTearDown(voz.avisos.close);
      await abrirLarga(tester, largura: largura, constelacoes: [orbita, sala], voz: voz.ao);
      return voz;
    }

    testWidgets('a voz do núcleo é iniciada uma vez ao abrir a tela e não há barra enquanto ninguém está numa sala', (
      tester,
    ) async {
      final voz = await abrirComVoz(tester);

      expect(voz.iniciadas, 1);
      expect(barraDeVoz, findsNothing);
    });

    testWidgets('entrar na sala mostra o nome dela e o ponto da entrada, e sair esconde a barra', (tester) async {
      final voz = await abrirComVoz(tester);

      await voz.emitir(tester, estadoDaVoz(fase: FaseDaVoz.entrando));
      await tester.pump();
      expect(find.descendant(of: barraDeVoz, matching: find.text('Sala de estar')), findsOneWidget);
      expect(find.descendant(of: barraDeVoz, matching: find.text('Entrando…')), findsOneWidget);

      await voz.emitir(tester, estadoDaVoz());
      await tester.pump();
      expect(find.descendant(of: barraDeVoz, matching: find.text('Conectado')), findsOneWidget);

      await voz.emitir(tester, estadoDaVoz(fase: FaseDaVoz.fora, canal: null));
      await tester.pump();
      expect(barraDeVoz, findsNothing);
    });

    testWidgets('quem fala na sala em que estou ganha o anel no avatar, eu inclusive, e só enquanto estou nela', (
      tester,
    ) async {
      final voz = VozFalsa()
        ..naSala = const [
          PessoasNaSalaDeVoz(canal: 'ch3', pessoas: ['u1', 'u2']),
        ];
      addTearDown(voz.estados.close);
      addTearDown(voz.avisos.close);
      await abrirLarga(tester, largura: 800, constelacoes: [orbita, sala], membros: comMembros, voz: voz.ao);
      final comAnel = find.byWidgetPredicate((item) => item is AvatarDeInicial && item.pequeno && item.falando);
      EstadoDaVoz estado({FaseDaVoz fase = FaseDaVoz.naSala, bool euFalando = false, bool betoFalando = false}) =>
          EstadoDaVoz(
            fase: fase,
            canal: 'ch3',
            participantes: [ParticipanteDaVoz(id: 'u2', falando: betoFalando, mudo: false, surdo: false)],
            euFalando: euFalando,
            mudo: false,
            surdo: false,
          );

      await voz.emitir(tester, estado());
      expect(comAnel, findsNothing);

      await voz.emitir(tester, estado(betoFalando: true));
      expect(comAnel, findsOneWidget);
      expect(tester.widget<AvatarDeInicial>(comAnel).nome, 'Beto');

      await voz.emitir(tester, estado(betoFalando: true, euFalando: true));
      expect(comAnel, findsNWidgets(2));

      await voz.emitir(tester, estado(betoFalando: true, euFalando: true, fase: FaseDaVoz.voltando));
      expect(comAnel, findsNothing);

      await voz.emitir(tester, estado(euFalando: true));
      expect(comAnel, findsOneWidget);

      await voz.emitir(tester, estado(fase: FaseDaVoz.fora, euFalando: true));
      expect(comAnel, findsNothing);
    });

    testWidgets('quem está mudo ou sem ouvir na sala ganha o ícone na linha, eu inclusive', (tester) async {
      final voz = VozFalsa()
        ..naSala = const [
          PessoasNaSalaDeVoz(canal: 'ch3', pessoas: ['u1', 'u2']),
        ];
      addTearDown(voz.estados.close);
      addTearDown(voz.avisos.close);
      await abrirLarga(tester, largura: 800, constelacoes: [orbita, sala], membros: comMembros, voz: voz.ao);
      EstadoDaVoz estado({bool eu = false, bool beto = false, bool sem = false}) => EstadoDaVoz(
        fase: FaseDaVoz.naSala,
        canal: 'ch3',
        participantes: [ParticipanteDaVoz(id: 'u2', falando: false, mudo: beto, surdo: sem)],
        euFalando: false,
        mudo: eu,
        surdo: false,
      );
      final linhaDoBeto = find.ancestor(of: find.text('Beto'), matching: find.byType(Row)).first;
      final microfones = find.descendant(of: find.byType(ColunaDeCanais), matching: find.byIcon(LucideIcons.micOff));

      await voz.emitir(tester, estado());
      expect(microfones, findsNothing);

      await voz.emitir(tester, estado(eu: true));
      expect(microfones, findsOneWidget);
      expect(find.descendant(of: linhaDoBeto, matching: microfones), findsNothing);

      await voz.emitir(tester, estado(eu: true, beto: true, sem: true));
      expect(microfones, findsNWidgets(2));
      expect(find.descendant(of: linhaDoBeto, matching: microfones), findsOneWidget);
      expect(find.descendant(of: linhaDoBeto, matching: find.byIcon(LucideIcons.headphoneOff)), findsOneWidget);

      await voz.emitir(
        tester,
        const EstadoDaVoz(
          fase: FaseDaVoz.fora,
          canal: null,
          participantes: [],
          euFalando: false,
          mudo: true,
          surdo: true,
        ),
      );
      expect(microfones, findsNothing);
    });

    testWidgets('a barra fica no pé da coluna da esquerda, com a largura dela e abaixo do cartão dos canais', (
      tester,
    ) async {
      final voz = await abrirComVoz(tester);
      await voz.emitir(tester, estadoDaVoz());
      await tester.pump();

      final canais = find.ancestor(of: find.text('# geral'), matching: find.byType(Cartao)).last;
      expect(tester.getSize(barraDeVoz).width, tester.getSize(canais).width);
      expect(tester.getTopLeft(barraDeVoz).dx, tester.getTopLeft(canais).dx);
      expect(tester.getBottomLeft(barraDeVoz).dy, 720 - Espacos.margemDaJanela);
      expect(
        tester.getTopLeft(barraDeVoz).dy - tester.getBottomLeft(canais).dy,
        greaterThanOrEqualTo(Espacos.rodapeDoDialogo),
      );
    });

    testWidgets('com a lista de canais cheia a barra fica a 8 dp dela e a lista rola por cima do resto', (
      tester,
    ) async {
      final voz = VozFalsa();
      addTearDown(voz.estados.close);
      addTearDown(voz.avisos.close);
      final cheia = Constelacao(
        id: 'c9',
        nome: 'Cheia',
        membros: 1,
        online: 1,
        grupos: [
          GrupoDeCanais(
            categoria: null,
            canais: [for (var i = 0; i < 40; i++) Canal(id: 'k$i', nome: 'canal $i', voz: false)],
          ),
        ],
      );
      await abrirLarga(tester, largura: 800, constelacoes: [cheia], voz: voz.ao);

      await voz.emitir(tester, estadoDaVoz(canal: 'k1'));
      await tester.pump();

      final canais = find.ancestor(of: find.text('# canal 0'), matching: find.byType(Cartao)).last;
      expect(tester.getTopLeft(barraDeVoz).dy - tester.getBottomLeft(canais).dy, Espacos.rodapeDoDialogo);
      expect(tester.getBottomLeft(barraDeVoz).dy, 720 - Espacos.margemDaJanela);
    });

    testWidgets('microfone e fone mandam o contrário do estado em que a chamada está', (tester) async {
      final voz = await abrirComVoz(tester);
      await voz.emitir(tester, estadoDaVoz());
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Reativar microfone'));
      await tester.tap(find.bySemanticsLabel('Ensurdecer'));
      expect(voz.comandos, ['silenciar false', 'ensurdecer true']);

      await voz.emitir(tester, estadoDaVoz(mudo: false, surdo: true));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Silenciar microfone'));
      await tester.tap(find.bySemanticsLabel('Voltar a ouvir'));
      expect(voz.comandos.skip(2), ['silenciar true', 'ensurdecer false']);
    });

    testWidgets('Sair da chamada pede para sair', (tester) async {
      final voz = await abrirComVoz(tester);
      await voz.emitir(tester, estadoDaVoz());
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Sair da chamada'));

      expect(voz.comandos, ['sair']);
    });

    testWidgets('em janela estreita a barra segue embaixo quando os membros tomam o lugar dos canais', (tester) async {
      final voz = await abrirComVoz(tester);
      await voz.emitir(tester, estadoDaVoz());
      await tester.pump();

      await tester.tap(tiles.first);
      await tester.pump();
      await tester.pump();

      expect(find.text('voz · Sala de estar'), findsNothing);
      expect(barraDeVoz, findsOneWidget);
    });

    testWidgets('trocar de constelação não derruba a barra nem muda o nome da sala', (tester) async {
      final voz = await abrirComVoz(tester);
      await voz.emitir(tester, estadoDaVoz());
      await tester.pump();

      await tester.tap(tiles.at(1));
      await tester.pump();
      await tester.pump();

      expect(find.text('# papo'), findsOneWidget);
      expect(find.descendant(of: barraDeVoz, matching: find.text('Sala de estar')), findsOneWidget);
    });

    testWidgets('sala que a lista não conhece aparece como Sala de voz', (tester) async {
      final voz = await abrirComVoz(tester);

      await voz.emitir(tester, estadoDaVoz(canal: 'desconhecido'));
      await tester.pump();

      expect(find.descendant(of: barraDeVoz, matching: find.text('Sala de voz')), findsOneWidget);
    });

    testWidgets('quem fala na sala não refaz a barra', (tester) async {
      final voz = await abrirComVoz(tester);
      await voz.emitir(tester, estadoDaVoz());
      await tester.pump();
      final antes = tester.widget<BarraDeVoz>(barraDeVoz);

      await voz.emitir(tester, estadoDaVoz(euFalando: true));
      await tester.pump();

      expect(identical(tester.widget<BarraDeVoz>(barraDeVoz), antes), isTrue);
    });

    testWidgets('sair da tela deixa a chamada e para de escutar o núcleo', (tester) async {
      final voz = await abrirComVoz(tester);
      await voz.emitir(tester, estadoDaVoz());
      expect(voz.estados.hasListener, isTrue);

      await tester.pumpWidget(const SizedBox());

      expect(voz.comandos, ['sair']);
      expect(voz.estados.hasListener, isFalse);
    });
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

  testWidgets('tocar no canal de voz pede para entrar na sala, sem abrir conversa nem pedir mensagens', (tester) async {
    final semantica = tester.ensureSemantics();
    final voz = VozFalsa();
    addTearDown(voz.estados.close);
    addTearDown(voz.avisos.close);
    var pedidos = 0;
    await tester.pumpWidget(
      tela(
        listar: () async => [orbita],
        voz: voz.ao,
        mensagens: ({required canal}) {
          pedidos++;
          return Future.value(const []);
        },
      ),
    );
    await tester.pump();

    expect(
      tester.getSemantics(find.bySemanticsLabel('Canal de voz Sala de estar')),
      matchesSemantics(
        label: 'Canal de voz Sala de estar',
        isButton: true,
        isFocusable: true,
        hasFocusAction: true,
        hasTapAction: true,
        hasSelectedState: true,
      ),
    );

    await tester.tap(find.text('voz · Sala de estar'));
    await tester.pumpAndSettle();

    expect(voz.comandos, ['entrar ch3']);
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
        envio: ({required canal, required conteudo, respondeA}) async {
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
        envio: ({required canal, required conteudo, respondeA}) async => fala('nova', 'Pessoa de Teste', conteudo),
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

    testWidgets('a mensagem de outra pessoa traz Responder e não traz Editar', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [dupla], mensagens: duas));
      await tester.pump();
      await abrirCanal(tester, 'prosa');

      await botaoDireito(tester, 'fala dela');

      expect(find.text('Responder'), findsOneWidget);
      expect(find.text('Editar'), findsNothing);
    });

    testWidgets('a mensagem do usuário da sessão traz Responder e Editar', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [dupla], mensagens: duas));
      await tester.pump();
      await abrirCanal(tester, 'prosa');

      await botaoDireito(tester, 'minha fala');

      expect(find.text('Responder'), findsOneWidget);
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
          envio: ({required canal, required conteudo, respondeA}) async =>
              fala('n', 'Pessoa de Teste', conteudo, autorId: 'u1'),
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
          aoVivo: AoVivo(
            iniciar: () => eventos.stream,
            iniciarPresenca: _semPresencas,
            iniciarPerfis: _semPerfis,
            parar: () {},
            acompanhar: ({canal}) {},
          ),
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
            fixada: false,
            anexos: [],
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
    for (final (largura, canais) in [(800.0, 320.0), (1279.0, 320.0), (480.0, 175.0)]) {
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

  group('membros da constelação', () {
    testWidgets('a 1280 dp aparece a coluna de membros e pede a lista da constelação aberta', (tester) async {
      final pedidas = <String>[];
      await abrirLarga(
        tester,
        membros: ({required constelacao}) {
          pedidas.add(constelacao);
          return comMembros(constelacao: constelacao);
        },
      );

      expect(find.text('Membros'), findsOneWidget);
      expect(find.text('Trickster · 2'), findsOneWidget);
      expect(find.text('Membros · 1'), findsOneWidget);
      expect(pedidas, ['c1']);
    });

    testWidgets('a 1279 dp a coluna não aparece e a lista nem é pedida', (tester) async {
      var pedidas = 0;
      await abrirLarga(
        tester,
        largura: 1279,
        membros: ({required constelacao}) {
          pedidas++;
          return comMembros(constelacao: constelacao);
        },
      );

      expect(find.text('Membros'), findsNothing);
      expect(find.text('Trickster · 2'), findsNothing);
      expect(pedidas, 0);
    });

    testWidgets('sem nenhuma constelação não há coluna de membros', (tester) async {
      var pedidas = 0;
      await abrirLarga(
        tester,
        constelacoes: const [],
        membros: ({required constelacao}) {
          pedidas++;
          return comMembros(constelacao: constelacao);
        },
      );

      expect(find.text('Membros'), findsNothing);
      expect(pedidas, 0);
    });

    testWidgets('os grupos e as pessoas saem na ordem que o núcleo entregou, com a contagem no título', (tester) async {
      await abrirLarga(tester);

      final topos = [
        for (final texto in ['Trickster · 2', 'Beto', 'ana', 'Membros · 1', 'Pessoa de Teste'])
          tester.getRect(find.descendant(of: cartaoDosMembros, matching: find.text(texto))).top,
      ];
      expect(topos, orderedEquals([...topos]..sort()));
      expect(topos.toSet().length, 5);
    });

    testWidgets('quem está offline fica esmaecido: avatar a 40% e nome em text3', (tester) async {
      await abrirLarga(tester);

      final online = tester.widget<Text>(find.descendant(of: cartaoDosMembros, matching: find.text('Beto')));
      final offline = tester.widget<Text>(find.descendant(of: cartaoDosMembros, matching: find.text('ana')));
      expect(online.style!.color, Cores.text1);
      expect(offline.style!.color, Cores.text3);

      double opacidadeDo(String inicial) => tester
          .widget<Opacity>(
            find.ancestor(
              of: find.descendant(of: cartaoDosMembros, matching: find.text(inicial)),
              matching: find.byType(Opacity),
            ),
          )
          .opacity;
      expect(opacidadeDo('B'), 1);
      expect(opacidadeDo('A'), 0.4);
    });

    testWidgets('o leitor de tela lê o nome e se a pessoa está online ou offline', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrirLarga(tester);

      expect(find.bySemanticsLabel('Beto, online'), findsOneWidget);
      expect(find.bySemanticsLabel('ana, offline'), findsOneWidget);
      expect(find.bySemanticsLabel('Pessoa de Teste, online'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('as linhas são clicáveis: cada uma tem ação de toque', (tester) async {
      await abrirLarga(tester);

      final linhas = tester.widgetList<ItemDeLista>(
        find.descendant(of: cartaoDosMembros, matching: find.byType(ItemDeLista)),
      );
      expect(linhas, hasLength(3));
      expect(linhas.every((linha) => linha.aoToque != null), isTrue);
    });

    testWidgets('a coluna tem 280 dp, fica 20 dp à direita da conversa e alinha o título com o dos canais', (
      tester,
    ) async {
      await abrirLarga(tester);
      await tester.tap(find.text('# geral'));
      await tester.pumpAndSettle();

      final cartao = tester.getRect(cartaoDosMembros);
      final area = tester.getRect(conversa);
      expect(cartao.width, 280);
      expect(cartao.right, 1280 - Espacos.margemDaJanela);
      expect(area.right + Espacos.respiroDoDialogo, cartao.left);
      expect(tester.getRect(find.text('Membros')).top, tester.getRect(find.text('Canais')).top);
    });

    testWidgets('sem canal aberto a coluna fica encostada na margem direita', (tester) async {
      await abrirLarga(tester);

      final cartao = tester.getRect(cartaoDosMembros);
      expect(cartao.width, 280);
      expect(cartao.right, 1280 - Espacos.margemDaJanela);
      expect(tester.getRect(find.byType(Cartao).first).right, lessThan(cartao.left));
    });

    testWidgets('a conversa abre sem estouro com a coluna ao lado e fica com mais de 500 dp', (tester) async {
      await abrirLarga(tester);
      await tester.tap(find.text('# geral'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getSize(conversa).width, greaterThan(500));
    });

    testWidgets('nome comprido é cortado numa linha só e a linha mantém a altura', (tester) async {
      await abrirLarga(
        tester,
        membros: ({required constelacao}) async => [
          GrupoDeMembros(
            titulo: 'Membros',
            membros: [
              Membro(id: 'u1', nome: 'Pessoa com um nome muito comprido ' * 5, online: true, cargos: []),
              const Membro(id: 'u2', nome: 'Ana', online: true, cargos: []),
            ],
          ),
        ],
      );

      final cartao = find.ancestor(of: find.text('Ana'), matching: find.byType(Cartao)).last;
      final nomeComprido = find.textContaining('Pessoa com um nome');
      expect(tester.getSize(nomeComprido).height, tester.getSize(find.text('Ana')).height);
      final linhas = find.descendant(of: cartao, matching: find.byType(ItemDeLista));
      final alturas = tester
          .widgetList<ItemDeLista>(linhas)
          .map((linha) => tester.getSize(find.byWidget(linha)).height);
      expect(tester.takeException(), isNull);
      expect(alturas.toSet(), hasLength(1));
    });

    testWidgets('a linha de membro mede 44 dp, com o avatar de 34 dp e 12 dp de cada lado', (tester) async {
      await abrirLarga(tester);

      final linhas = tester.widgetList<ItemDeLista>(
        find.descendant(of: cartaoDosMembros, matching: find.byType(ItemDeLista)),
      );
      expect(linhas, hasLength(3));
      for (final linha in linhas) {
        final retangulo = tester.getRect(find.byWidget(linha));
        final avatar = tester.getRect(
          find.descendant(of: find.byWidget(linha), matching: find.byType(AvatarDeInicial)),
        );
        expect(retangulo.height, 44);
        expect(avatar.size, const Size(34, 34));
        expect(avatar.left - retangulo.left, 12);
        expect(avatar.top - retangulo.top, 5);
      }
    });

    testWidgets('com um grupo só a coluna não mostra o título do grupo, só o nome da coluna', (tester) async {
      await abrirLarga(
        tester,
        membros: ({required constelacao}) async => const [
          GrupoDeMembros(
            titulo: 'Membros',
            membros: [
              Membro(id: 'u1', nome: 'Beto', online: true, cargos: []),
              Membro(id: 'u2', nome: 'Ana', online: false, cargos: []),
            ],
          ),
        ],
      );

      expect(find.text('Membros'), findsOneWidget);
      expect(find.text('Membros · 2'), findsNothing);
      expect(find.text('Beto'), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
    });

    testWidgets('um grupo só com cargo também fica sem título de grupo', (tester) async {
      await abrirLarga(
        tester,
        membros: ({required constelacao}) async => const [
          GrupoDeMembros(
            titulo: 'Trickster',
            membros: [Membro(id: 'u1', nome: 'Beto', online: true, cargos: [])],
          ),
        ],
      );

      expect(find.text('Trickster · 1'), findsNothing);
      expect(find.text('Beto'), findsOneWidget);
    });

    testWidgets('com um grupo só a primeira pessoa começa no respiro do cartão, sem folga de título', (tester) async {
      await abrirLarga(
        tester,
        membros: ({required constelacao}) async => const [
          GrupoDeMembros(
            titulo: 'Membros',
            membros: [Membro(id: 'u1', nome: 'Beto', online: true, cargos: [])],
          ),
        ],
      );

      final cartao = tester.getRect(find.ancestor(of: find.text('Beto'), matching: find.byType(Cartao)).last);
      final linha = tester.getRect(find.ancestor(of: find.text('Beto'), matching: find.byType(ItemDeLista)));
      expect(linha.top - cartao.top, Espacos.cartaoY);
    });

    testWidgets('o respiro: 4 dp do título à primeira pessoa, 8 dp entre pessoas e 20 dp entre grupos', (tester) async {
      await abrirLarga(tester);

      final linhas = tester
          .widgetList<ItemDeLista>(find.descendant(of: cartaoDosMembros, matching: find.byType(ItemDeLista)))
          .map((linha) => tester.getRect(find.byWidget(linha)))
          .toList();
      final titulo = tester.getRect(find.text('Trickster · 2'));
      final segundoTitulo = tester.getRect(find.text('Membros · 1'));
      expect(linhas.first.top - titulo.bottom, 4);
      expect(linhas[1].top - linhas[0].bottom, 8);
      expect(segundoTitulo.top - linhas[1].bottom, 20);
      expect(linhas[2].top - segundoTitulo.bottom, 4);
    });

    testWidgets('enquanto a lista não chega mostra Carregando membros e depois as pessoas', (tester) async {
      final chegada = Completer<List<GrupoDeMembros>>();
      await abrirLarga(tester, membros: ({required constelacao}) => chegada.future);

      expect(find.text('Carregando membros…'), findsOneWidget);
      expect(find.text('Trickster · 2'), findsNothing);

      chegada.complete(gruposDeMembros);
      await tester.pump();
      await tester.pump();

      expect(find.text('Carregando membros…'), findsNothing);
      expect(find.text('Trickster · 2'), findsOneWidget);
    });

    testWidgets('com falha mostra o erro e Tentar de novo pede a lista outra vez', (tester) async {
      var pedidas = 0;
      await abrirLarga(
        tester,
        membros: ({required constelacao}) {
          pedidas++;
          return pedidas == 1 ? Future.error(ErroDeAcesso.semConexao) : comMembros(constelacao: constelacao);
        },
      );

      expect(find.byType(Falha), findsOneWidget);
      expect(find.text('Trickster · 2'), findsNothing);

      await tester.tap(find.text('Tentar de novo'));
      await tester.pump();
      await tester.pump();

      expect(pedidas, 2);
      expect(find.byType(Falha), findsNothing);
      expect(find.text('Trickster · 2'), findsOneWidget);
    });

    testWidgets('trocar de constelação pede a lista da nova e esconde a da antiga', (tester) async {
      final pedidas = <String>[];
      await abrirLarga(
        tester,
        constelacoes: const [orbita, sala],
        membros: ({required constelacao}) async {
          pedidas.add(constelacao);
          return constelacao == 'c1'
              ? gruposDeMembros
              : const [
                  GrupoDeMembros(
                    titulo: 'Convidados',
                    membros: [Membro(id: 'u9', nome: 'Caio', online: false, cargos: [])],
                  ),
                ];
        },
      );
      expect(find.text('Trickster · 2'), findsOneWidget);

      await tester.tap(tiles.at(1));
      await tester.pump();
      await tester.pump();

      expect(pedidas, ['c1', 'c2']);
      expect(find.text('Trickster · 2'), findsNothing);
      expect(find.text('Caio'), findsOneWidget);
    });
  });

  group('membros no lugar dos canais em janela estreita', () {
    Future<void> tocarNaEscolhida(WidgetTester tester) async {
      await tester.tap(tiles.first);
      await tester.pump();
      await tester.pump();
    }

    testWidgets('tocar na constelação escolhida troca os canais pelos membros e tocar de novo devolve os canais', (
      tester,
    ) async {
      await abrirLarga(tester, largura: 800);
      expect(find.text('Canais'), findsOneWidget);
      expect(find.text('Membros'), findsNothing);

      await tocarNaEscolhida(tester);

      expect(find.text('Canais'), findsNothing);
      expect(find.text('# geral'), findsNothing);
      expect(find.text('Membros'), findsOneWidget);
      expect(find.text('Trickster · 2'), findsOneWidget);

      await tocarNaEscolhida(tester);

      expect(find.text('Canais'), findsOneWidget);
      expect(find.text('# geral'), findsOneWidget);
      expect(find.text('Membros'), findsNothing);
    });

    testWidgets('a coluna de membros ocupa o retângulo dos canais e a conversa não se mexe', (tester) async {
      await abrirLarga(tester, largura: 800);
      await tester.tap(find.text('# geral'));
      await tester.pumpAndSettle();
      final canais = tester.getRect(find.byType(Cartao).first);
      final area = tester.getRect(conversa);

      await tocarNaEscolhida(tester);

      final membros = tester.getRect(cartaoDosMembros);
      expect((membros.left, membros.top, membros.width), (canais.left, canais.top, 320));
      expect(tester.getRect(conversa), area);
      expect(tester.takeException(), isNull);
    });

    testWidgets('cada abertura da coluna relê a lista da constelação escolhida', (tester) async {
      final pedidas = <String>[];
      await abrirLarga(
        tester,
        largura: 800,
        constelacoes: const [orbita, sala],
        membros: ({required constelacao}) {
          pedidas.add(constelacao);
          return comMembros(constelacao: constelacao);
        },
      );
      expect(pedidas, isEmpty);

      await tocarNaEscolhida(tester);
      await tocarNaEscolhida(tester);
      await tocarNaEscolhida(tester);

      expect(pedidas, ['c1', 'c1']);
    });

    testWidgets('escolher outra constelação com os membros abertos volta para os canais dela', (tester) async {
      final pedidas = <String>[];
      await abrirLarga(
        tester,
        largura: 800,
        constelacoes: const [orbita, sala],
        membros: ({required constelacao}) {
          pedidas.add(constelacao);
          return comMembros(constelacao: constelacao);
        },
      );
      await tocarNaEscolhida(tester);
      expect(find.text('Membros'), findsOneWidget);

      await tester.tap(tiles.at(1));
      await tester.pumpAndSettle();

      expect(find.text('Canais'), findsOneWidget);
      expect(find.text('# papo'), findsOneWidget);
      expect(find.text('Membros'), findsNothing);

      await tester.tap(tiles.at(1));
      await tester.pump();
      await tester.pump();

      expect(pedidas, ['c1', 'c2']);
      expect(find.text('Membros'), findsOneWidget);
    });

    testWidgets('a 1280 dp o toque na constelação escolhida não faz nada e a coluna segue ao lado dos canais', (
      tester,
    ) async {
      var pedidas = 0;
      await abrirLarga(
        tester,
        membros: ({required constelacao}) {
          pedidas++;
          return comMembros(constelacao: constelacao);
        },
      );

      await tocarNaEscolhida(tester);

      expect(find.text('Canais'), findsOneWidget);
      expect(find.text('Membros'), findsOneWidget);
      expect(pedidas, 1);
    });

    testWidgets('o toque a 1280 dp não deixa os membros abertos para quando a janela estreitar', (tester) async {
      await abrirLarga(tester);
      await tocarNaEscolhida(tester);

      tester.view.physicalSize = const Size(800, 720);
      await tester.pumpWidget(tela(listar: () async => [orbita], membros: comMembros, tamanho: const Size(800, 720)));
      await tester.pump();
      await tester.pump();

      expect(find.text('Canais'), findsOneWidget);
      expect(find.text('Membros'), findsNothing);
    });

    testWidgets('alargar a janela com os membros abertos devolve os canais e mantém a coluna da direita', (
      tester,
    ) async {
      await abrirLarga(tester, largura: 800);
      await tocarNaEscolhida(tester);
      expect(find.text('Canais'), findsNothing);

      tester.view.physicalSize = const Size(1280, 720);
      await tester.pumpWidget(tela(listar: () async => [orbita], membros: comMembros, tamanho: const Size(1280, 720)));
      await tester.pump();
      await tester.pump();

      expect(find.text('Canais'), findsOneWidget);
      expect(find.text('Membros'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('o balão da escolhida diz o que o próximo toque faz e a dica cabe em 220 dp', (tester) async {
      await abrirLarga(tester, largura: 800, constelacoes: const [orbita, sala]);

      await passarMouse(tester, tiles.first);

      final dica = find.text('Toque de novo para ver os membros');
      expect(dica, findsOneWidget);
      expect(tester.getSize(dica).width, lessThanOrEqualTo(220));
      expect(tester.takeException(), isNull);
    });

    testWidgets('o balão de outra constelação não traz a dica', (tester) async {
      await abrirLarga(tester, largura: 800, constelacoes: const [orbita, sala]);

      await passarMouse(tester, tiles.at(1));

      expect(find.text('1 membro · 0 online'), findsOneWidget);
      expect(find.textContaining('Toque de novo'), findsNothing);
    });

    testWidgets('com os membros abertos o balão oferece voltar aos canais', (tester) async {
      await abrirLarga(tester, largura: 800);
      await tocarNaEscolhida(tester);

      await passarMouse(tester, tiles.first);

      expect(find.text('Toque de novo para ver os canais'), findsOneWidget);
      expect(find.text('Toque de novo para ver os membros'), findsNothing);
    });

    testWidgets('a 1280 dp o balão não traz dica', (tester) async {
      await abrirLarga(tester);

      await passarMouse(tester, tiles.first);

      expect(find.text('12 membros · 3 online'), findsOneWidget);
      expect(find.textContaining('Toque de novo'), findsNothing);
    });

    testWidgets('o leitor de tela lê a dica da escolhida, muda com a coluna aberta e a 1280 dp não lê dica', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await abrirLarga(tester, largura: 800);
      expect(
        find.bySemanticsLabel('órbita, 12 membros · 3 online, toque de novo para ver os membros'),
        findsOneWidget,
      );

      await tocarNaEscolhida(tester);
      expect(
        find.bySemanticsLabel('órbita, 12 membros · 3 online, toque de novo para ver os canais'),
        findsOneWidget,
      );

      tester.view.physicalSize = const Size(1280, 720);
      await tester.pumpWidget(tela(listar: () async => [orbita], membros: comMembros, tamanho: const Size(1280, 720)));
      await tester.pump();
      expect(find.bySemanticsLabel('órbita, 12 membros · 3 online'), findsOneWidget);
      semantica.dispose();
    });
  });

  group('presença ao vivo na coluna de membros', () {
    late AoVivoFalso aoVivo;

    setUp(() => aoVivo = AoVivoFalso());
    tearDown(() {
      unawaited(aoVivo.eventos.close());
      unawaited(aoVivo.presencas.close());
    });

    PresencaAoVivo mudou(String pessoa, {required bool online}) =>
        PresencaAoVivo(tipo: TipoDePresenca.mudou, pessoa: pessoa, online: online);

    const reconectou = PresencaAoVivo(tipo: TipoDePresenca.reconectou, pessoa: '', online: false);

    Future<void> entregar(WidgetTester tester, PresencaAoVivo aviso) async {
      aoVivo.presencas.add(aviso);
      await tester.pump();
      await tester.pump();
    }

    List<String> ordem(WidgetTester tester) {
      final topos = {
        for (final nome in ['Beto', 'ana', 'Pessoa de Teste'])
          nome: tester.getRect(find.descendant(of: cartaoDosMembros, matching: find.text(nome))).top,
      };
      return topos.keys.toList()..sort((a, b) => topos[a]!.compareTo(topos[b]!));
    }

    Color corDo(WidgetTester tester, String nome) =>
        tester.widget<Text>(find.descendant(of: cartaoDosMembros, matching: find.text(nome))).style!.color!;

    testWidgets('quem fica offline desce, esmaece e a lista não é pedida de novo', (tester) async {
      var pedidas = 0;
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        membros: ({required constelacao}) {
          pedidas++;
          return comMembros(constelacao: constelacao);
        },
      );
      expect(ordem(tester), ['Beto', 'ana', 'Pessoa de Teste']);

      await entregar(tester, mudou('u2', online: false));

      expect(ordem(tester), ['ana', 'Beto', 'Pessoa de Teste']);
      expect(corDo(tester, 'Beto'), Cores.text3);
      expect(pedidas, 1);
      expect(find.text('Carregando membros…'), findsNothing);
    });

    testWidgets('quem fica online sobe e volta à cor normal', (tester) async {
      await abrirLarga(tester, aoVivo: aoVivo.ao);
      expect(corDo(tester, 'ana'), Cores.text3);

      await entregar(tester, mudou('u3', online: true));

      expect(ordem(tester), ['ana', 'Beto', 'Pessoa de Teste']);
      expect(corDo(tester, 'ana'), Cores.text1);
    });

    testWidgets('o leitor de tela passa a ler o estado novo', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrirLarga(tester, aoVivo: aoVivo.ao);

      await entregar(tester, mudou('u2', online: false));

      expect(find.bySemanticsLabel('Beto, offline'), findsOneWidget);
      expect(find.bySemanticsLabel('Beto, online'), findsNothing);
      semantica.dispose();
    });

    testWidgets('a ponte recebe a lista que está na tela, a pessoa e o estado do aviso', (tester) async {
      final chamadas = <(List<GrupoDeMembros>, String, bool)>[];
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        aplicarPresenca: ({required grupos, required pessoa, required online}) {
          chamadas.add((grupos, pessoa, online));
          return grupos;
        },
      );

      await entregar(tester, mudou('u3', online: true));

      expect(chamadas, [(gruposDeMembros, 'u3', true)]);
    });

    testWidgets('aviso de quem não está na lista passa sem mudar nada', (tester) async {
      await abrirLarga(tester, aoVivo: aoVivo.ao);

      await entregar(tester, mudou('fantasma', online: true));

      expect(ordem(tester), ['Beto', 'ana', 'Pessoa de Teste']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reconectar relê em silêncio: a lista antiga fica na tela até a nova chegar', (tester) async {
      final segunda = Completer<List<GrupoDeMembros>>();
      var pedidas = 0;
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        membros: ({required constelacao}) {
          pedidas++;
          return pedidas == 1 ? comMembros(constelacao: constelacao) : segunda.future;
        },
      );

      await entregar(tester, reconectou);

      expect(pedidas, 2);
      expect(find.text('Carregando membros…'), findsNothing);
      expect(ordem(tester), ['Beto', 'ana', 'Pessoa de Teste']);

      segunda.complete(const [
        GrupoDeMembros(
          titulo: 'Trickster',
          membros: [
            Membro(id: 'u3', nome: 'ana', online: true, cargos: []),
            Membro(id: 'u2', nome: 'Beto', online: false, cargos: []),
          ],
        ),
        GrupoDeMembros(
          titulo: 'Membros',
          membros: [Membro(id: 'u1', nome: 'Pessoa de Teste', online: true, cargos: [])],
        ),
      ]);
      await tester.pump();
      await tester.pump();

      expect(ordem(tester), ['ana', 'Beto', 'Pessoa de Teste']);
      expect(corDo(tester, 'Beto'), Cores.text3);
    });

    testWidgets('reconectar com a releitura falhando mantém a lista e não mostra erro', (tester) async {
      var pedidas = 0;
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        membros: ({required constelacao}) {
          pedidas++;
          return pedidas == 1 ? comMembros(constelacao: constelacao) : Future.error(ErroDeAcesso.semConexao);
        },
      );

      await entregar(tester, reconectou);

      expect(pedidas, 2);
      expect(find.byType(Falha), findsNothing);
      expect(ordem(tester), ['Beto', 'ana', 'Pessoa de Teste']);
    });

    testWidgets('reconectar depois de a primeira leitura falhar tenta de novo sem o botão', (tester) async {
      var pedidas = 0;
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        membros: ({required constelacao}) {
          pedidas++;
          return pedidas == 1 ? Future.error(ErroDeAcesso.semConexao) : comMembros(constelacao: constelacao);
        },
      );
      expect(find.byType(Falha), findsOneWidget);

      await entregar(tester, reconectou);

      expect(pedidas, 2);
      expect(find.byType(Falha), findsNothing);
      expect(ordem(tester), ['Beto', 'ana', 'Pessoa de Teste']);
    });

    testWidgets('a leitura velha que termina depois da nova é descartada', (tester) async {
      final primeira = Completer<List<GrupoDeMembros>>();
      var pedidas = 0;
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        membros: ({required constelacao}) {
          pedidas++;
          return pedidas == 1 ? primeira.future : comMembros(constelacao: constelacao);
        },
      );
      expect(find.text('Carregando membros…'), findsOneWidget);

      await entregar(tester, reconectou);
      expect(ordem(tester), ['Beto', 'ana', 'Pessoa de Teste']);

      primeira.complete(const [
        GrupoDeMembros(
          titulo: 'Velha',
          membros: [Membro(id: 'u9', nome: 'Caio', online: true, cargos: [])],
        ),
      ]);
      await tester.pump();
      await tester.pump();

      expect(find.text('Velha · 1'), findsNothing);
      expect(ordem(tester), ['Beto', 'ana', 'Pessoa de Teste']);
    });

    testWidgets('a leitura velha que falha depois de a nova começar é ignorada', (tester) async {
      final primeira = Completer<List<GrupoDeMembros>>();
      final segunda = Completer<List<GrupoDeMembros>>();
      var pedidas = 0;
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        membros: ({required constelacao}) {
          pedidas++;
          return pedidas == 1 ? primeira.future : segunda.future;
        },
      );
      await entregar(tester, reconectou);

      primeira.completeError(ErroDeAcesso.semConexao);
      await tester.pump();
      await tester.pump();

      expect(find.byType(Falha), findsNothing);
      expect(find.text('Carregando membros…'), findsOneWidget);

      segunda.complete(gruposDeMembros);
      await tester.pump();
      await tester.pump();

      expect(ordem(tester), ['Beto', 'ana', 'Pessoa de Teste']);
    });

    testWidgets('a releitura descarta o aviso guardado antes de ela começar', (tester) async {
      final primeira = Completer<List<GrupoDeMembros>>();
      final segunda = Completer<List<GrupoDeMembros>>();
      var pedidas = 0;
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        membros: ({required constelacao}) {
          pedidas++;
          return pedidas == 1 ? primeira.future : segunda.future;
        },
      );
      await entregar(tester, mudou('u2', online: false));
      await entregar(tester, reconectou);

      segunda.complete(gruposDeMembros);
      await tester.pump();
      await tester.pump();

      expect(ordem(tester), ['Beto', 'ana', 'Pessoa de Teste']);
      expect(corDo(tester, 'Beto'), Cores.text1);
    });

    testWidgets('aviso que chega enquanto a lista carrega vale quando ela chegar', (tester) async {
      final espera = Completer<List<GrupoDeMembros>>();
      await abrirLarga(tester, aoVivo: aoVivo.ao, membros: ({required constelacao}) => espera.future);
      expect(find.text('Carregando membros…'), findsOneWidget);

      await entregar(tester, mudou('u2', online: false));
      espera.complete(gruposDeMembros);
      await tester.pump();
      await tester.pump();

      expect(ordem(tester), ['ana', 'Beto', 'Pessoa de Teste']);
      expect(corDo(tester, 'Beto'), Cores.text3);
    });

    testWidgets('aviso que chega durante a releitura vale também sobre a lista nova', (tester) async {
      final segunda = Completer<List<GrupoDeMembros>>();
      var pedidas = 0;
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        membros: ({required constelacao}) {
          pedidas++;
          return pedidas == 1 ? comMembros(constelacao: constelacao) : segunda.future;
        },
      );
      await entregar(tester, reconectou);

      await entregar(tester, mudou('u3', online: true));
      expect(corDo(tester, 'ana'), Cores.text1);

      segunda.complete(gruposDeMembros);
      await tester.pump();
      await tester.pump();

      expect(corDo(tester, 'ana'), Cores.text1);
      expect(ordem(tester), ['ana', 'Beto', 'Pessoa de Teste']);
    });

    testWidgets('trocar de constelação recomeça com a lista da nova e o aviso vale só para ela', (tester) async {
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        constelacoes: const [orbita, sala],
        membros: ({required constelacao}) async => constelacao == 'c1'
            ? gruposDeMembros
            : const [
                GrupoDeMembros(
                  titulo: 'Convidados',
                  membros: [
                    Membro(id: 'u9', nome: 'Caio', online: true, cargos: []),
                    Membro(id: 'u3', nome: 'Duda', online: true, cargos: []),
                  ],
                ),
              ],
      );
      await tester.tap(tiles.at(1));
      await tester.pump();
      await tester.pump();

      await entregar(tester, mudou('u9', online: false));

      final caio = tester.getRect(find.text('Caio')).top;
      final duda = tester.getRect(find.text('Duda')).top;
      expect(duda, lessThan(caio));
      expect(find.text('Trickster · 2'), findsNothing);
    });

    testWidgets('sair da tela cancela a assinatura da presença', (tester) async {
      await abrirLarga(tester, aoVivo: aoVivo.ao);
      expect(aoVivo.presencas.hasListener, isTrue);

      await tester.pumpWidget(const SizedBox());

      expect(aoVivo.presencas.hasListener, isFalse);
    });
  });

  group('perfil ao vivo na coluna de membros', () {
    late AoVivoFalso aoVivo;

    setUp(() => aoVivo = AoVivoFalso());
    tearDown(() {
      unawaited(aoVivo.eventos.close());
      unawaited(aoVivo.presencas.close());
      unawaited(aoVivo.perfis.close());
    });

    const trio = [
      GrupoDeMembros(
        titulo: 'Trickster',
        membros: [
          Membro(id: 'u2', nome: 'Beto', online: true, cargos: []),
          Membro(id: 'u3', nome: 'ana', online: false, cargos: []),
          Membro(id: 'u4', nome: 'Duda', online: false, cargos: []),
        ],
      ),
    ];

    Future<List<GrupoDeMembros>> comTrio({required String constelacao}) async => trio;

    const reconectou = PresencaAoVivo(tipo: TipoDePresenca.reconectou, pessoa: '', online: false);

    Future<void> entregar(WidgetTester tester, PerfilAoVivo perfil) async {
      aoVivo.perfis.add(perfil);
      await tester.pump();
      await tester.pump();
    }

    Future<void> reconectar(WidgetTester tester) async {
      aoVivo.presencas.add(reconectou);
      await tester.pump();
      await tester.pump();
    }

    List<String> ordem(WidgetTester tester, List<String> nomes) {
      final topos = {for (final nome in nomes) nome: tester.getTopLeft(find.text(nome)).dy};
      return topos.keys.toList()..sort((a, b) => topos[a]!.compareTo(topos[b]!));
    }

    testWidgets('o nome novo troca o da linha e o antigo some', (tester) async {
      await abrirLarga(tester, aoVivo: aoVivo.ao);

      await entregar(tester, const PerfilAoVivo(pessoa: 'u3', nome: 'Ana Souza'));

      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('ana'), findsNothing);
    });

    testWidgets('o nome novo reordena a lista do grupo pelo nome', (tester) async {
      await abrirLarga(tester, aoVivo: aoVivo.ao, membros: comTrio);
      expect(ordem(tester, ['Beto', 'ana', 'Duda']), ['Beto', 'ana', 'Duda']);

      await entregar(tester, const PerfilAoVivo(pessoa: 'u3', nome: 'Zélia'));

      expect(ordem(tester, ['Beto', 'Duda', 'Zélia']), ['Beto', 'Duda', 'Zélia']);
    });

    testWidgets('a ponte recebe a lista que está na tela e o perfil do aviso', (tester) async {
      final chamadas = <(List<GrupoDeMembros>, PerfilAoVivo)>[];
      const perfil = PerfilAoVivo(pessoa: 'u3', nome: 'Ana Souza', avatar: 'https://cdn.exemplo/ana.webp');
      final aoVivoDaPonte = AoVivo(
        iniciar: _semEventos,
        iniciarPresenca: _semPresencas,
        iniciarPerfis: () => aoVivo.perfis.stream,
        parar: () {},
        perfilNosMembros: ({required grupos, required perfil}) {
          chamadas.add((grupos, perfil));
          return grupos;
        },
      );
      await abrirLarga(tester, aoVivo: aoVivoDaPonte);

      await entregar(tester, perfil);

      expect(chamadas, [(gruposDeMembros, perfil)]);
    });

    testWidgets('aviso de quem não está na lista passa sem mudar nada', (tester) async {
      await abrirLarga(tester, aoVivo: aoVivo.ao, membros: comTrio);

      await entregar(tester, const PerfilAoVivo(pessoa: 'fantasma', nome: 'Zélia'));

      expect(ordem(tester, ['Beto', 'ana', 'Duda']), ['Beto', 'ana', 'Duda']);
      expect(find.text('Zélia'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('aviso que chega enquanto a lista carrega vale quando ela chegar', (tester) async {
      final espera = Completer<List<GrupoDeMembros>>();
      await abrirLarga(tester, aoVivo: aoVivo.ao, membros: ({required constelacao}) => espera.future);
      expect(find.text('Carregando membros…'), findsOneWidget);

      await entregar(tester, const PerfilAoVivo(pessoa: 'u3', nome: 'Ana Souza'));
      espera.complete(gruposDeMembros);
      await tester.pump();
      await tester.pump();

      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('ana'), findsNothing);
    });

    testWidgets('aviso que chega durante a releitura vale também sobre a lista nova', (tester) async {
      final segunda = Completer<List<GrupoDeMembros>>();
      var pedidas = 0;
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        membros: ({required constelacao}) {
          pedidas++;
          return pedidas == 1 ? comMembros(constelacao: constelacao) : segunda.future;
        },
      );
      await reconectar(tester);

      await entregar(tester, const PerfilAoVivo(pessoa: 'u3', nome: 'Ana Souza'));
      expect(find.text('Ana Souza'), findsOneWidget);

      segunda.complete(gruposDeMembros);
      await tester.pump();
      await tester.pump();

      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('ana'), findsNothing);
    });

    testWidgets('a releitura descarta o aviso guardado antes de ela começar', (tester) async {
      final primeira = Completer<List<GrupoDeMembros>>();
      final segunda = Completer<List<GrupoDeMembros>>();
      var pedidas = 0;
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        membros: ({required constelacao}) {
          pedidas++;
          return pedidas == 1 ? primeira.future : segunda.future;
        },
      );
      await entregar(tester, const PerfilAoVivo(pessoa: 'u3', nome: 'Ana Souza'));
      await reconectar(tester);

      segunda.complete(gruposDeMembros);
      await tester.pump();
      await tester.pump();

      expect(find.text('ana'), findsOneWidget);
      expect(find.text('Ana Souza'), findsNothing);
    });

    testWidgets('o aviso do próprio perfil pede ao app reler o usuário', (tester) async {
      var pedidos = 0;
      await abrirLarga(tester, aoVivo: aoVivo.ao, aoSalvarPerfil: () => pedidos++);

      await entregar(tester, const PerfilAoVivo(pessoa: 'u1', nome: 'Pessoa Nova'));

      expect(pedidos, 1);
      expect(find.text('Pessoa Nova'), findsOneWidget);
    });

    testWidgets('o aviso de outra pessoa não pede nada ao app', (tester) async {
      var pedidos = 0;
      await abrirLarga(tester, aoVivo: aoVivo.ao, aoSalvarPerfil: () => pedidos++);

      await entregar(tester, const PerfilAoVivo(pessoa: 'u3', nome: 'Ana Souza'));

      expect(pedidos, 0);
    });

    testWidgets('depois de trocar de constelação o aviso não mexe na coluna que saiu', (tester) async {
      await abrirLarga(
        tester,
        aoVivo: aoVivo.ao,
        constelacoes: const [orbita, sala],
        membros: ({required constelacao}) async => constelacao == 'c1'
            ? gruposDeMembros
            : const [
                GrupoDeMembros(
                  titulo: 'Convidados',
                  membros: [Membro(id: 'u9', nome: 'Caio', online: true, cargos: [])],
                ),
              ],
      );
      await tester.tap(tiles.at(1));
      await tester.pump();
      await tester.pump();

      await entregar(tester, const PerfilAoVivo(pessoa: 'u3', nome: 'Ana Souza'));

      expect(tester.takeException(), isNull);
      expect(find.text('Caio'), findsOneWidget);
    });

    testWidgets('sair da tela cancela a assinatura dos perfis', (tester) async {
      await abrirLarga(tester, aoVivo: aoVivo.ao);
      expect(aoVivo.perfis.hasListener, isTrue);

      await tester.pumpWidget(const SizedBox());

      expect(aoVivo.perfis.hasListener, isFalse);
    });
  });

  group('perfil do membro na coluna', () {
    Finder linhaDe(String nome) => find.ancestor(of: find.text(nome), matching: find.byType(ItemDeLista));

    Finder cartaoDaColuna(String texto) => find.ancestor(of: find.text(texto), matching: find.byType(Cartao)).first;

    Future<void> abrirOPerfil(
      WidgetTester tester, {
      String nome = 'Beto',
      Future<PerfilDaPessoa> Function({required String pessoa})? perfil,
      Future<List<GrupoDeMembros>> Function({required String constelacao}) membros = comMembros,
      List<Constelacao> constelacoes = const [orbita],
      double largura = 1280,
    }) async {
      await abrirLarga(
        tester,
        largura: largura,
        membros: membros,
        constelacoes: constelacoes,
        perfil: perfil ?? perfilFixo(perfilCompleto),
      );
      if (largura < 1280) {
        await tester.tap(tiles.first);
        await tester.pump();
        await tester.pump();
      }
      await tester.tap(linhaDe(nome));
      await tester.pump();
      await tester.pump();
    }

    SinalDePresenca sinal(WidgetTester tester) => tester.widget<SinalDePresenca>(find.byType(SinalDePresenca));

    testWidgets('tocar num membro troca a lista pelo cartão e o título vira ← Membros', (tester) async {
      await abrirOPerfil(tester);

      expect(find.text('← Membros'), findsOneWidget);
      expect(find.text('Membros'), findsNothing);
      expect(find.text('Trickster · 2'), findsNothing);
      expect(find.text('ana'), findsNothing);
      expect(find.text('Beto Souza'), findsOneWidget);
    });

    testWidgets('o perfil pedido é o do id do membro tocado', (tester) async {
      final pedidos = <String>[];
      await abrirOPerfil(
        tester,
        nome: 'ana',
        perfil: ({required pessoa}) async {
          pedidos.add(pessoa);
          return perfilCompleto;
        },
      );

      expect(pedidos, ['u3']);
    });

    testWidgets('a linha de membro é um botão com o nome e a presença e ação de toque', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrirLarga(tester);

      expect(
        tester.getSemantics(linhaDe('Beto')),
        matchesSemantics(
          label: 'Beto, online',
          isButton: true,
          isFocusable: true,
          hasSelectedState: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      semantica.dispose();
    });

    testWidgets('enquanto o perfil não chega aparece Carregando perfil…', (tester) async {
      final espera = Completer<PerfilDaPessoa>();
      await abrirOPerfil(tester, perfil: ({required pessoa}) => espera.future);

      expect(find.text('Carregando perfil…'), findsOneWidget);
      expect(find.text('Beto Souza'), findsNothing);

      espera.complete(perfilCompleto);
      await tester.pump();
      await tester.pump();

      expect(find.text('Carregando perfil…'), findsNothing);
      expect(find.text('Beto Souza'), findsOneWidget);
    });

    testWidgets('perfil que falha mostra o erro e Tentar de novo repete o pedido', (tester) async {
      var pedidos = 0;
      await abrirOPerfil(
        tester,
        perfil: ({required pessoa}) {
          pedidos++;
          return pedidos == 1 ? Future.error(ErroDeAcesso.semConexao) : Future.value(perfilCompleto);
        },
      );

      expect(find.byType(Falha), findsOneWidget);
      expect(find.text('Beto Souza'), findsNothing);
      expect(find.text('← Membros'), findsOneWidget);

      await tester.tap(find.text('Tentar de novo'));
      await tester.pump();
      await tester.pump();

      expect(pedidos, 2);
      expect(find.byType(Falha), findsNothing);
      expect(find.text('Beto Souza'), findsOneWidget);
    });

    testWidgets('o cartão mostra nome, usuário com pronomes, vínculos, recado, bio e desde', (tester) async {
      await abrirOPerfil(tester);

      expect(find.text('Beto Souza'), findsOneWidget);
      expect(find.text('@beto · ele/dele'), findsOneWidget);
      expect(find.text('4 amigos em comum · 2 constelações em comum'), findsOneWidget);
      expect(find.text('☕ em foco'), findsOneWidget);
      expect(find.text('Gosto de café e de mapas antigos.'), findsOneWidget);
      expect(find.text('nas estrelas desde março de 2026'), findsOneWidget);
    });

    testWidgets('no singular os vínculos dizem 1 amigo e 1 constelação', (tester) async {
      await abrirOPerfil(tester, perfil: perfilFixo(perfilCom(amigos: 1, constelacoes: 1)));

      expect(find.text('1 amigo em comum · 1 constelação em comum'), findsOneWidget);
    });

    testWidgets('com só um tipo de vínculo a linha mostra só ele', (tester) async {
      await abrirOPerfil(tester, perfil: perfilFixo(perfilCom(constelacoes: 3)));

      expect(find.text('3 constelações em comum'), findsOneWidget);
      expect(find.textContaining('amigo'), findsNothing);
    });

    testWidgets('o que o perfil não tem some: pronomes, vínculos, recado, bio e cargos', (tester) async {
      await abrirOPerfil(tester, perfil: perfilFixo(perfilCom()));

      expect(find.text('@beto'), findsOneWidget);
      expect(find.textContaining('em comum'), findsNothing);
      expect(find.text('Cargos'), findsNothing);
      expect(find.byType(Etiqueta), findsNothing);
      expect(find.textContaining('nas estrelas desde'), findsOneWidget);
      final aninhados = find.descendant(of: cartaoDaColuna('@beto'), matching: find.byType(Cartao));
      expect(aninhados, findsOneWidget);
      expect(find.descendant(of: find.byType(PlacaDeCor), matching: aninhados), findsOneWidget);
    });

    testWidgets('só o recado aparece sem espaço na frente', (tester) async {
      await abrirOPerfil(tester, perfil: perfilFixo(perfilCom(recado: 'em foco')));

      expect(find.text('em foco'), findsOneWidget);
    });

    testWidgets('só o emoji do recado aparece sozinho', (tester) async {
      await abrirOPerfil(tester, perfil: perfilFixo(perfilCom(emojiDoRecado: '☕')));

      expect(find.text('☕'), findsOneWidget);
    });

    testWidgets('data de criação ilegível esconde a linha de desde', (tester) async {
      await abrirOPerfil(tester, perfil: perfilFixo(perfilCom(criadoEm: 'ontem')));

      expect(find.text('Beto Souza'), findsOneWidget);
      expect(find.textContaining('nas estrelas desde'), findsNothing);
    });

    for (final (estado, presenca) in [
      (EstadoDePresenca.online, Presenca.online),
      (EstadoDePresenca.ausente, Presenca.ausente),
      (EstadoDePresenca.naoPerturbe, Presenca.naoPerturbe),
      (EstadoDePresenca.offline, Presenca.offline),
    ]) {
      testWidgets('o estado ${estado.name} do perfil vira o sinal ${presenca.name}', (tester) async {
        await abrirOPerfil(tester, perfil: perfilFixo(perfilCom(estado: estado)));

        expect(sinal(tester).presenca, presenca);
      });
    }

    testWidgets('o sinal de presença fica logo depois do nome, a 8 dp, centrado na linha dele', (tester) async {
      await abrirOPerfil(tester);

      final nome = tester.getRect(find.text('Beto Souza'));
      final marca = tester.getRect(find.byType(SinalDePresenca));
      expect(marca.size, const Size.square(10));
      expect(marca.left - nome.right, Espacos.rodapeDoDialogo);
      expect(marca.center.dy, closeTo(nome.center.dy, 1));
    });

    final faixa = find.descendant(of: find.byType(FaixaDoPerfil), matching: find.byType(PlacaDeCor));

    testWidgets('a faixa de 80 dp abre o cartão, a 12 dp da esquerda e 10 dp do alto', (tester) async {
      await abrirOPerfil(tester);

      final coluna = tester.getRect(cartaoDaColuna('Beto Souza'));
      final retangulo = tester.getRect(faixa);
      expect(retangulo.height, Medidas.faixaDoPerfil);
      expect(retangulo.left - coluna.left, Espacos.cartaoX);
      expect(retangulo.top - coluna.top, Espacos.cartaoY);
      expect(retangulo.right, coluna.right - Espacos.cartaoX);
    });

    testWidgets('o avatar de 64 dp fica sobre a borda de baixo da faixa', (tester) async {
      await abrirOPerfil(tester);

      final retangulo = tester.getRect(faixa);
      final avatar = tester.getRect(find.byType(AvatarDeInicial));
      expect(avatar.size, const Size.square(64));
      expect(avatar.center.dy, retangulo.bottom);
      expect(avatar.left - retangulo.left, Espacos.cartaoX + Medidas.anelDoAvatar);
      expect(find.descendant(of: find.byType(AvatarDeInicial), matching: find.text('B')), findsOneWidget);
    });

    testWidgets('a cor do perfil pinta a faixa do cartão', (tester) async {
      await abrirOPerfil(tester, perfil: perfilFixo(perfilCom(cor: '#3a7bd5')));

      expect(tester.widget<PlacaDeCor>(faixa).cor, const Color(0xFF3A7BD5));
    });

    testWidgets('sem cor a faixa é o degrau neutro, sem cor nenhuma', (tester) async {
      await abrirOPerfil(tester);

      expect(tester.widget<PlacaDeCor>(faixa).cor, isNull);
      expect(find.descendant(of: faixa, matching: find.byType(Cartao)), findsOneWidget);
    });

    testWidgets('os cargos do membro viram etiquetas sob o título Cargos, na ordem recebida', (tester) async {
      await abrirOPerfil(
        tester,
        membros: ({required constelacao}) async => const [
          GrupoDeMembros(
            titulo: 'Trickster',
            membros: [
              Membro(id: 'u2', nome: 'Beto', online: true, cargos: ['Trickster', 'Bot']),
            ],
          ),
        ],
      );

      expect(find.text('Cargos'), findsOneWidget);
      expect(find.byType(Etiqueta), findsNWidgets(2));
      expect(
        tester.widgetList<Etiqueta>(find.byType(Etiqueta)).map((etiqueta) => etiqueta.texto),
        ['Trickster', 'Bot'],
      );
    });

    testWidgets('nome comprido no cartão é cortado em uma linha, sem estourar a coluna', (tester) async {
      await abrirOPerfil(tester, perfil: perfilFixo(perfilCom(nome: 'Beto Souza com um nome comprido ' * 4)));

      final nome = tester.widget<Text>(find.textContaining('Beto Souza com um'));
      expect(nome.maxLines, 1);
      expect(nome.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a bio longa é cortada em 3 linhas', (tester) async {
      await abrirOPerfil(tester, perfil: perfilFixo(perfilCom(bio: 'palavra ' * 80)));

      final bio = tester.widget<Text>(find.textContaining('palavra palavra'));
      expect(bio.maxLines, 3);
      expect(bio.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tocar em ← Membros devolve a lista com todos os membros', (tester) async {
      await abrirOPerfil(tester);

      await tester.tap(find.text('← Membros'));
      await tester.pump();

      expect(find.text('Membros'), findsOneWidget);
      expect(find.text('← Membros'), findsNothing);
      expect(find.text('Trickster · 2'), findsOneWidget);
      expect(find.text('Beto Souza'), findsNothing);
      expect(find.text('Beto'), findsOneWidget);
    });

    testWidgets('o Esc devolve a lista', (tester) async {
      await abrirOPerfil(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(find.text('Membros'), findsOneWidget);
      expect(find.text('Trickster · 2'), findsOneWidget);
      expect(find.text('Beto Souza'), findsNothing);
    });

    testWidgets('o Esc com a lista aberta não faz nada e não quebra', (tester) async {
      await abrirLarga(tester, perfil: perfilFixo(perfilCompleto));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(find.text('Trickster · 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('o botão de voltar se apresenta ao leitor de tela como Voltar para Membros', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrirOPerfil(tester);

      expect(find.bySemanticsLabel('Voltar para Membros'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('o cartão abre com o foco no botão de voltar e a lista devolve o foco ao membro aberto', (
      tester,
    ) async {
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      await abrirOPerfil(tester);

      final foco = FocusManager.instance.primaryFocus!;
      expect(
        find.descendant(of: find.byType(BotaoDeVoltar), matching: find.byElementPredicate((e) => e == foco.context)),
        findsOneWidget,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump();

      final devolvido = FocusManager.instance.primaryFocus!;
      expect(
        find.descendant(of: linhaDe('Beto'), matching: find.byElementPredicate((e) => e == devolvido.context)),
        findsOneWidget,
      );
    });

    testWidgets('trocar de constelação fecha o cartão e mostra a lista da nova', (tester) async {
      await abrirOPerfil(tester, constelacoes: const [orbita, sala]);
      expect(find.text('Beto Souza'), findsOneWidget);

      await tester.tap(tiles.at(1));
      await tester.pump();
      await tester.pump();

      expect(find.text('Beto Souza'), findsNothing);
      expect(find.text('← Membros'), findsNothing);
      expect(find.text('Trickster · 2'), findsOneWidget);
    });

    testWidgets('em janela estreita o cartão ocupa o retângulo dos canais, de 320 dp', (tester) async {
      await abrirLarga(tester, largura: 800, perfil: perfilFixo(perfilCompleto));
      final canais = tester.getRect(find.byType(Cartao).first);

      await tester.tap(tiles.first);
      await tester.pump();
      await tester.pump();
      await tester.tap(linhaDe('Beto'));
      await tester.pump();
      await tester.pump();

      final cartao = tester.getRect(find.byType(Cartao).first);
      expect(find.text('Beto Souza'), findsOneWidget);
      expect(cartao.left, canais.left);
      expect(cartao.width, 320);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'em janela estreita tocar na constelação com o cartão aberto devolve os canais e reabrir mostra a lista',
      (
        tester,
      ) async {
        await abrirOPerfil(tester, largura: 800);

        await tester.tap(tiles.first);
        await tester.pump();
        await tester.pump();
        expect(find.text('Canais'), findsOneWidget);
        expect(find.text('Beto Souza'), findsNothing);

        await tester.tap(tiles.first);
        await tester.pump();
        await tester.pump();
        expect(find.text('Trickster · 2'), findsOneWidget);
        expect(find.text('← Membros'), findsNothing);
      },
    );

    testWidgets('a presença que chega com o cartão aberto não o fecha nem o altera', (tester) async {
      final aoVivo = AoVivoFalso();
      await abrirLarga(tester, aoVivo: aoVivo.ao, perfil: perfilFixo(perfilCompleto));
      await tester.tap(linhaDe('Beto'));
      await tester.pump();
      await tester.pump();

      aoVivo.presencas.add(const PresencaAoVivo(tipo: TipoDePresenca.mudou, pessoa: 'u2', online: false));
      await tester.pump();
      await tester.pump();

      expect(find.text('Beto Souza'), findsOneWidget);
      expect(sinal(tester).presenca, Presenca.ausente);
      await tester.tap(find.text('← Membros'));
      await tester.pump();
      expect(find.text('Beto'), findsOneWidget);
    });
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

  group('sussurrar a partir do perfil', () {
    const beto = Sussurro(id: 'd9', com: 'Beto');
    const recusa = 'Não é possível conversar com essa pessoa.';

    late AoVivoFalso aoVivo;

    setUp(() => aoVivo = AoVivoFalso());
    tearDown(() => aoVivo.eventos.close());

    ApiDeSussurros api({
      Future<Sussurro> Function({required String pessoa}) abrir = _semAbertura,
      Future<List<Sussurro>> Function()? listar,
    }) => ApiDeSussurros(
      listar: listar ?? () async => [beto],
      abrir: abrir,
      listarMensagens: ({required conversa, antes}) async =>
          PaginaDeMensagens(mensagens: [fala('m1', 'Beto Souza', 'oi, tudo bem?', autorId: 'u2')]),
      enviar: _semEnvioDeSussurro,
      apagar: _semExclusaoDeSussurro,
    );

    Future<void> abrirOPerfil(WidgetTester tester, ApiDeSussurros sussurros, {String nome = 'Beto'}) async {
      await abrirLarga(tester, sussurros: sussurros, aoVivo: aoVivo.ao, perfil: perfilFixo(perfilCompleto));
      await tester.tap(find.ancestor(of: find.text(nome), matching: find.byType(ItemDeLista)));
      await tester.pump();
      await tester.pump();
    }

    Future<void> sussurrar(WidgetTester tester) async {
      await tester.tap(find.text('Sussurrar'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('o cartão de outra pessoa traz o botão Sussurrar', (tester) async {
      await abrirOPerfil(tester, api());

      expect(find.widgetWithText(Botao, 'Sussurrar'), findsOneWidget);
    });

    testWidgets('o cartão da própria pessoa não traz o botão', (tester) async {
      await abrirOPerfil(tester, api(), nome: 'Pessoa de Teste');

      expect(find.text('Beto Souza'), findsOneWidget);
      expect(find.text('Sussurrar'), findsNothing);
    });

    testWidgets('o botão só aparece depois que o perfil carrega', (tester) async {
      final espera = Completer<PerfilDaPessoa>();
      await abrirLarga(tester, sussurros: api(), aoVivo: aoVivo.ao, perfil: ({required pessoa}) => espera.future);
      await tester.tap(find.ancestor(of: find.text('Beto'), matching: find.byType(ItemDeLista)));
      await tester.pump();

      expect(find.text('Sussurrar'), findsNothing);

      espera.complete(perfilCompleto);
      await tester.pump();

      expect(find.text('Sussurrar'), findsOneWidget);
    });

    testWidgets('para o leitor de tela o botão é um item próprio e o resto do cartão não vira botão', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrirOPerfil(tester, api());

      expect(
        tester.getSemantics(find.widgetWithText(Botao, 'Sussurrar')),
        isSemantics(label: 'Sussurrar', isButton: true),
      );
      expect(tester.getSemantics(find.text('Beto Souza')).flagsCollection.isButton, isFalse);
      semantica.dispose();
    });

    testWidgets('tocar pede a conversa com o id do membro e abre os sussurros com ela aberta', (tester) async {
      final pedidos = <String>[];
      await abrirOPerfil(
        tester,
        api(
          abrir: ({required pessoa}) async {
            pedidos.add(pessoa);
            return beto;
          },
        ),
      );

      await sussurrar(tester);
      await tester.pumpAndSettle();

      expect(pedidos, ['u2']);
      expect(find.text('Sussurros'), findsOneWidget);
      expect(find.descendant(of: conversa, matching: find.text('Beto')), findsOneWidget);
      expect(find.text('Escreva para Beto…'), findsOneWidget);
      expect(find.text('oi, tudo bem?'), findsOneWidget);
      expect(aoVivo.acompanhadosDeSussurro, ['d9']);
      expect(find.text('← Membros'), findsNothing);
    });

    testWidgets('a lista é lida depois da abertura e a conversa nova aparece nela, selecionada', (tester) async {
      final ordem = <String>[];
      await abrirOPerfil(
        tester,
        api(
          abrir: ({required pessoa}) async {
            ordem.add('abriu');
            return beto;
          },
          listar: () async {
            ordem.add('listou');
            return [beto, const Sussurro(id: 'd1', com: 'Maria')];
          },
        ),
      );

      await sussurrar(tester);
      await tester.pumpAndSettle();

      expect(ordem, ['abriu', 'listou']);
      final linhas = tester.widgetList<ItemDeLista>(find.byType(ItemDeLista));
      expect(linhas.map((linha) => linha.selecionado), [true, false]);
    });

    testWidgets('a recusa do servidor aparece em vermelho sob o botão e o cartão continua aberto', (tester) async {
      await abrirOPerfil(tester, api(abrir: ({required pessoa}) => Future.error(ErroDeAcesso.recusado)));

      await sussurrar(tester);

      final texto = tester.widget<Text>(find.text(recusa));
      expect(texto.style?.color, Cores.danger);
      expect(tester.getTopLeft(find.text(recusa)).dy, greaterThan(tester.getBottomLeft(find.text('Sussurrar')).dy));
      expect(find.text('← Membros'), findsOneWidget);
      expect(find.text('Sussurros'), findsNothing);
      expect(aoVivo.acompanhadosDeSussurro, isEmpty);
    });

    testWidgets('depois da recusa o botão continua disponível', (tester) async {
      var pedidos = 0;
      await abrirOPerfil(
        tester,
        api(
          abrir: ({required pessoa}) {
            pedidos++;
            return Future.error(ErroDeAcesso.recusado);
          },
        ),
      );

      await sussurrar(tester);
      await sussurrar(tester);

      expect(pedidos, 2);
      expect(find.text(recusa), findsOneWidget);
    });

    testWidgets('a recusa é anunciada pelo leitor de tela como região viva', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrirOPerfil(tester, api(abrir: ({required pessoa}) => Future.error(ErroDeAcesso.recusado)));

      await sussurrar(tester);

      expect(
        tester.getSemantics(find.text(recusa)),
        matchesSemantics(label: recusa, isLiveRegion: true),
      );
      semantica.dispose();
    });

    testWidgets('outro tipo de falha mostra o texto do servidor, não o da recusa', (tester) async {
      await abrirOPerfil(tester, api(abrir: ({required pessoa}) => Future.error(ErroDeAcesso.semConexao)));

      await sussurrar(tester);

      expect(find.textContaining('Não foi possível alcançar o servidor'), findsOneWidget);
      expect(find.text(recusa), findsNothing);
    });

    testWidgets('erro que não é do núcleo vira o texto genérico do servidor', (tester) async {
      await abrirOPerfil(tester, api(abrir: ({required pessoa}) => Future.error(StateError('quebrou'))));

      await sussurrar(tester);

      expect(find.textContaining('O servidor não respondeu como esperado'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('com a abertura em curso o botão não aceita outro toque', (tester) async {
      final espera = Completer<Sussurro>();
      var pedidos = 0;
      await abrirOPerfil(
        tester,
        api(
          abrir: ({required pessoa}) {
            pedidos++;
            return espera.future;
          },
        ),
      );

      await sussurrar(tester);
      await sussurrar(tester);

      expect(pedidos, 1);

      espera.complete(beto);
      await tester.pumpAndSettle();

      expect(pedidos, 1);
      expect(find.text('Escreva para Beto…'), findsOneWidget);
    });

    testWidgets('tentar de novo apaga a recusa anterior enquanto espera', (tester) async {
      final espera = Completer<Sussurro>();
      var pedidos = 0;
      await abrirOPerfil(
        tester,
        api(
          abrir: ({required pessoa}) {
            pedidos++;
            return pedidos == 1 ? Future.error(ErroDeAcesso.recusado) : espera.future;
          },
        ),
      );

      await sussurrar(tester);
      expect(find.text(recusa), findsOneWidget);

      await sussurrar(tester);

      expect(find.text(recusa), findsNothing);
      espera.complete(beto);
      await tester.pumpAndSettle();
    });

    testWidgets('a resposta que chega com a tela já fechada não derruba nada', (tester) async {
      final espera = Completer<Sussurro>();
      await abrirOPerfil(tester, api(abrir: ({required pessoa}) => espera.future));
      await sussurrar(tester);

      await tester.pumpWidget(const SizedBox());
      espera.complete(beto);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(aoVivo.acompanhados, isEmpty);
      expect(aoVivo.acompanhadosDeSussurro, isEmpty);
    });

    testWidgets('a falha que chega com a tela já fechada não derruba nada', (tester) async {
      final espera = Completer<Sussurro>();
      await abrirOPerfil(tester, api(abrir: ({required pessoa}) => espera.future));
      await sussurrar(tester);

      await tester.pumpWidget(const SizedBox());
      espera.completeError(ErroDeAcesso.recusado);
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('voltar a uma constelação e reabrir os sussurros não traz a conversa de volta', (tester) async {
      await abrirOPerfil(tester, api(abrir: ({required pessoa}) async => beto));
      await sussurrar(tester);
      await tester.pumpAndSettle();
      expect(conversa, findsOneWidget);

      await tester.tap(tiles.first);
      await tester.pumpAndSettle();
      await tester.tap(tileDeSussurros);
      await tester.pumpAndSettle();

      expect(conversa, findsNothing);
      expect(find.text('Sussurros'), findsOneWidget);
    });
  });

  group('sussurros', () {
    const maria = Sussurro(id: 'd1', com: 'Maria');
    const joao = Sussurro(id: 'd2', com: 'João');

    late AoVivoFalso aoVivo;

    setUp(() => aoVivo = AoVivoFalso());
    tearDown(() => aoVivo.eventos.close());

    Future<PaginaDeMensagens> duas({required String conversa, String? antes}) async => PaginaDeMensagens(
      mensagens: [
        fala('m1', 'Pessoa de Teste', 'minha fala', autorId: 'u1'),
        fala('m2', 'Maria', 'fala dela', autorId: 'u2'),
      ],
    );

    ApiDeSussurros api({
      Future<List<Sussurro>> Function()? listar,
      Future<PaginaDeMensagens> Function({required String conversa, String? antes})? paginas,
      Future<Mensagem> Function({required String conversa, required String conteudo, String? respondeA})? envio,
      Future<void> Function({required String conversa, required String mensagem})? exclusao,
    }) => ApiDeSussurros(
      listar: listar ?? () async => [maria, joao],
      listarMensagens: paginas ?? duas,
      enviar: envio ?? _semEnvioDeSussurro,
      apagar: exclusao ?? _semExclusaoDeSussurro,
    );

    Future<void> abrirSussurros(WidgetTester tester, ApiDeSussurros sussurros) async {
      await tester.pumpWidget(tela(listar: () async => [orbita, sala], sussurros: sussurros, aoVivo: aoVivo.ao));
      await tester.pump();
      await tester.tap(tileDeSussurros);
      await tester.pumpAndSettle();
    }

    Future<void> abrirConversa(WidgetTester tester, String nome) async {
      await tester.tap(find.text(nome).first);
      await tester.pumpAndSettle();
    }

    Future<void> botaoDireito(WidgetTester tester, String texto) async {
      await tester.tapAt(tester.getCenter(find.text(texto)), buttons: kSecondaryButton);
      await tester.pump();
    }

    String escrito(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).controller.text;

    MensagemAoVivo aviso(String conversa, Mensagem mensagem, {TipoDeAviso tipo = TipoDeAviso.nova}) =>
        MensagemAoVivo(canal: conversa, tipo: tipo, mensagem: mensagem);

    testWidgets('o botão fica no topo da barra, com a inicial e o nome "Sussurros" para o leitor de tela', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(tela(listar: () async => [orbita, sala], aoVivo: aoVivo.ao));
      await tester.pump();

      expect(tester.getTopLeft(tileDeSussurros).dy, lessThan(tester.getTopLeft(tiles.first).dy));
      expect(find.descendant(of: tileDeSussurros, matching: find.text('S')), findsOneWidget);
      expect(find.bySemanticsLabel('Sussurros'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('tocar no botão troca os canais pela lista de conversas e passa a seleção para ele', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [orbita, sala], sussurros: api(), aoVivo: aoVivo.ao));
      await tester.pump();
      expect(find.text('# geral'), findsOneWidget);

      await tester.tap(tileDeSussurros);
      await tester.pumpAndSettle();

      expect(find.text('# geral'), findsNothing);
      expect(find.text('Sussurros'), findsOneWidget);
      expect(find.text('Maria'), findsOneWidget);
      expect(find.text('João'), findsOneWidget);
      expect(tester.widgetList<BarraLateral>(barras).elementAt(0).selecionado, 0);
      expect(tester.widgetList<BarraLateral>(barras).elementAt(1).selecionado, isNull);
      expect(tester.widgetList<ItemDaBarra>(tiles).where((tile) => tile.selecionado), isEmpty);
    });

    testWidgets('as linhas seguem a ordem da API e o leitor de tela lê "Sussurro com" e o nome', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrirSussurros(tester, api());

      expect(tester.getTopLeft(find.text('Maria')).dy, lessThan(tester.getTopLeft(find.text('João')).dy));
      expect(find.bySemanticsLabel('Sussurro com Maria'), findsOneWidget);
      expect(find.bySemanticsLabel('Sussurro com João'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('enquanto a lista carrega aparece o aviso, e sem conversas o texto de estado vazio', (tester) async {
      final chegada = Completer<List<Sussurro>>();
      await tester.pumpWidget(
        tela(
          listar: () async => [orbita],
          sussurros: api(listar: () => chegada.future),
          aoVivo: aoVivo.ao,
        ),
      );
      await tester.pump();
      await tester.tap(tileDeSussurros);
      await tester.pump();
      expect(find.text('Carregando sussurros…'), findsOneWidget);

      chegada.complete(const []);
      await tester.pumpAndSettle();

      expect(find.text('Carregando sussurros…'), findsNothing);
      expect(find.text('Você ainda não tem sussurros.'), findsOneWidget);
    });

    testWidgets('lista que falha mostra o erro e tentar de novo lê outra vez', (tester) async {
      var leituras = 0;
      await abrirSussurros(
        tester,
        api(
          listar: () async {
            leituras++;
            if (leituras == 1) throw ErroDeAcesso.semConexao;
            return [maria];
          },
        ),
      );
      expect(find.byType(Falha), findsOneWidget);

      await tester.tap(find.widgetWithText(Botao, 'Tentar de novo'));
      await tester.pumpAndSettle();

      expect(leituras, 2);
      expect(find.text('Maria'), findsOneWidget);
    });

    testWidgets('abrir uma conversa mostra o nome sem "#", a dica "Escreva para" e passa a acompanhá-la', (
      tester,
    ) async {
      await abrirSussurros(tester, api());

      await abrirConversa(tester, 'Maria');

      final titulo = find.descendant(of: conversa, matching: find.byType(TituloDaColuna)).first;
      expect(tester.getTopLeft(titulo).dy, tester.getTopLeft(conversa).dy);
      expect(tester.getSize(titulo).height, Medidas.alvoMinimo);
      expect(find.descendant(of: titulo, matching: find.text('Maria')), findsOneWidget);
      expect(find.text('# Maria'), findsNothing);
      expect(find.text('Escreva para Maria…'), findsOneWidget);
      expect(find.text('fala dela'), findsOneWidget);
      expect(aoVivo.acompanhadosDeSussurro, ['d1']);
    });

    testWidgets('a conversa aberta não traz o alfinete das fixadas nem Fixar mensagem no menu', (tester) async {
      await abrirSussurros(tester, api());
      await abrirConversa(tester, 'Maria');

      await botaoDireito(tester, 'fala dela');

      expect(find.text('Responder'), findsOneWidget);
      expect(find.text('Fixar mensagem'), findsNothing);
      expect(find.byType(BotaoIcone), findsNothing);
    });

    testWidgets('tocar de novo na conversa aberta não repete a leitura nem o acompanhamento', (tester) async {
      var leituras = 0;
      await abrirSussurros(
        tester,
        api(
          paginas: ({required conversa, antes}) {
            leituras++;
            return duas(conversa: conversa);
          },
        ),
      );

      await abrirConversa(tester, 'Maria');
      await tester.tap(find.text('Maria').first);
      await tester.pumpAndSettle();

      expect(leituras, 1);
      expect(aoVivo.acompanhadosDeSussurro, ['d1']);
    });

    testWidgets('trocar de conversa lê as mensagens da nova e passa a acompanhá-la', (tester) async {
      final lidas = <String>[];
      await abrirSussurros(
        tester,
        api(
          paginas: ({required conversa, antes}) {
            lidas.add(conversa);
            return duas(conversa: conversa);
          },
        ),
      );

      await abrirConversa(tester, 'Maria');
      await abrirConversa(tester, 'João');

      expect(lidas, ['d1', 'd2']);
      expect(aoVivo.acompanhadosDeSussurro, ['d1', 'd2']);
      expect(find.text('Escreva para João…'), findsOneWidget);
    });

    testWidgets('enviar manda a conversa aberta e o texto, e a mensagem enviada aparece', (tester) async {
      final envios = <(String, String, String?)>[];
      await abrirSussurros(
        tester,
        api(
          envio: ({required conversa, required conteudo, respondeA}) async {
            envios.add((conversa, conteudo, respondeA));
            return fala('n1', 'Pessoa de Teste', conteudo, autorId: 'u1');
          },
        ),
      );
      await abrirConversa(tester, 'João');

      await tester.tap(find.byType(EditableText));
      await tester.enterText(find.byType(EditableText), 'em segredo');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(envios, [('d2', 'em segredo', null)]);
      expect(find.text('em segredo'), findsOneWidget);
    });

    testWidgets('responder leva o id da mensagem original', (tester) async {
      final envios = <(String, String, String?)>[];
      await abrirSussurros(
        tester,
        api(
          envio: ({required conversa, required conteudo, respondeA}) async {
            envios.add((conversa, conteudo, respondeA));
            return fala('n1', 'Pessoa de Teste', conteudo, autorId: 'u1');
          },
        ),
      );
      await abrirConversa(tester, 'Maria');

      await botaoDireito(tester, 'fala dela');
      await tester.tap(find.text('Responder'));
      await tester.pump();
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'concordo');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(envios, [('d1', 'concordo', 'm2')]);
    });

    testWidgets('a mensagem própria traz Responder e Apagar, sem Editar', (tester) async {
      await abrirSussurros(tester, api());
      await abrirConversa(tester, 'Maria');

      await botaoDireito(tester, 'minha fala');

      expect(find.text('Responder'), findsOneWidget);
      expect(find.text('Apagar'), findsOneWidget);
      expect(find.text('Editar'), findsNothing);
    });

    testWidgets('a mensagem da outra pessoa traz só Responder', (tester) async {
      await abrirSussurros(tester, api());
      await abrirConversa(tester, 'Maria');

      await botaoDireito(tester, 'fala dela');

      expect(find.text('Responder'), findsOneWidget);
      expect(find.text('Apagar'), findsNothing);
      expect(find.text('Editar'), findsNothing);
    });

    testWidgets('apagar manda a conversa aberta e o id da mensagem só depois da confirmação', (tester) async {
      final exclusoes = <(String, String)>[];
      await abrirSussurros(
        tester,
        api(exclusao: ({required conversa, required mensagem}) async => exclusoes.add((conversa, mensagem))),
      );
      await abrirConversa(tester, 'Maria');

      await botaoDireito(tester, 'minha fala');
      await tester.tap(find.text('Apagar'));
      await tester.pump();
      await tester.pump();
      expect(exclusoes, isEmpty);
      await tester.tap(find.widgetWithText(Botao, 'Apagar'));
      await tester.pumpAndSettle();

      expect(exclusoes, [('d1', 'm1')]);
      expect(find.text('minha fala'), findsNothing);
    });

    testWidgets('mensagem ao vivo da conversa aberta aparece e a de outra conversa não', (tester) async {
      await abrirSussurros(tester, api());
      await abrirConversa(tester, 'Maria');

      aoVivo.eventos
        ..add(aviso('d1', fala('a1', 'Maria', 'chegou agora', autorId: 'u2')))
        ..add(aviso('d2', fala('b1', 'João', 'em outra conversa', autorId: 'u3')));
      await tester.pumpAndSettle();

      expect(find.text('chegou agora'), findsOneWidget);
      expect(find.text('em outra conversa'), findsNothing);
    });

    testWidgets('mensagem apagada ao vivo some da conversa aberta', (tester) async {
      await abrirSussurros(tester, api());
      await abrirConversa(tester, 'Maria');

      aoVivo.eventos.add(aviso('d1', fala('m2', '', ''), tipo: TipoDeAviso.apagada));
      await tester.pumpAndSettle();

      expect(find.text('fala dela'), findsNothing);
      expect(find.text('minha fala'), findsOneWidget);
    });

    testWidgets('o rascunho de cada conversa fica guardado enquanto se troca de conversa', (tester) async {
      await abrirSussurros(tester, api());
      await abrirConversa(tester, 'Maria');
      await tester.enterText(find.byType(EditableText), 'a meio com a Maria');
      await tester.pump();

      await abrirConversa(tester, 'João');
      expect(escrito(tester), '');
      await abrirConversa(tester, 'Maria');

      expect(escrito(tester), 'a meio com a Maria');
    });

    testWidgets('abrir os sussurros deixa de acompanhar o canal que estava aberto', (tester) async {
      await tester.pumpWidget(tela(listar: () async => [orbita], sussurros: api(), aoVivo: aoVivo.ao));
      await tester.pump();
      await tester.tap(find.text('# geral'));
      await tester.pumpAndSettle();

      await tester.tap(tileDeSussurros);
      await tester.pumpAndSettle();

      expect(aoVivo.acompanhados, ['ch1', null]);
      expect(find.text('# geral'), findsNothing);
    });

    testWidgets('voltar a uma constelação deixa de acompanhar a conversa e mostra os canais dela', (tester) async {
      await abrirSussurros(tester, api());
      await abrirConversa(tester, 'Maria');

      await tester.tap(tiles.at(0));
      await tester.pumpAndSettle();

      expect(aoVivo.acompanhadosDeSussurro, ['d1', null]);
      expect(find.text('# geral'), findsOneWidget);
      expect(find.text('Maria'), findsNothing);
      expect(tester.widgetList<BarraLateral>(barras).elementAt(0).selecionado, isNull);
      expect(tester.widgetList<BarraLateral>(barras).elementAt(1).selecionado, 0);
    });

    testWidgets('sair da tela deixa de acompanhar a conversa aberta', (tester) async {
      await abrirSussurros(tester, api());
      await abrirConversa(tester, 'Maria');

      await tester.pumpWidget(const SizedBox());

      expect(aoVivo.acompanhadosDeSussurro, ['d1', null]);
    });

    testWidgets('entrar de novo nos sussurros lê a lista outra vez', (tester) async {
      var leituras = 0;
      await abrirSussurros(
        tester,
        api(
          listar: () async {
            leituras++;
            return [maria];
          },
        ),
      );
      await tester.tap(tiles.at(0));
      await tester.pumpAndSettle();

      await tester.tap(tileDeSussurros);
      await tester.pumpAndSettle();

      expect(leituras, 2);
    });

    group('perfil ao vivo', () {
      const mariaDeU2 = Sussurro(id: 'd1', com: 'Maria', pessoa: 'u2');
      const joaoDeU4 = Sussurro(id: 'd2', com: 'João', pessoa: 'u4');

      Future<void> entregar(WidgetTester tester, PerfilAoVivo perfil) async {
        aoVivo.perfis.add(perfil);
        await tester.pumpAndSettle();
      }

      testWidgets('a linha da conversa com a pessoa ganha o nome novo e as outras ficam', (tester) async {
        await abrirSussurros(tester, api(listar: () async => [mariaDeU2, joaoDeU4]));

        await entregar(tester, const PerfilAoVivo(pessoa: 'u2', nome: 'Maria Souza'));

        expect(find.text('Maria Souza'), findsOneWidget);
        expect(find.text('Maria'), findsNothing);
        expect(find.text('João'), findsOneWidget);
      });

      testWidgets('a conversa sem pessoa conhecida nunca é tocada', (tester) async {
        await abrirSussurros(tester, api());

        await entregar(tester, const PerfilAoVivo(pessoa: 'u2', nome: 'Maria Souza'));

        expect(find.text('Maria'), findsOneWidget);
        expect(find.text('Maria Souza'), findsNothing);
      });

      testWidgets('o aviso de quem não tem conversa passa sem mudar nada', (tester) async {
        await abrirSussurros(tester, api(listar: () async => [mariaDeU2, joaoDeU4]));

        await entregar(tester, const PerfilAoVivo(pessoa: 'fantasma', nome: 'Zélia'));

        expect(find.text('Maria'), findsOneWidget);
        expect(find.text('João'), findsOneWidget);
        expect(find.text('Zélia'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a conversa aberta ganha o título novo sem ler as mensagens de novo', (tester) async {
        var leituras = 0;
        await abrirSussurros(
          tester,
          api(
            listar: () async => [mariaDeU2, joaoDeU4],
            paginas: ({required conversa, antes}) {
              leituras++;
              return duas(conversa: conversa);
            },
          ),
        );
        await abrirConversa(tester, 'Maria');

        await entregar(tester, const PerfilAoVivo(pessoa: 'u2', nome: 'Maria Souza'));

        expect(find.descendant(of: conversa, matching: find.text('Maria Souza')), findsOneWidget);
        expect(find.text('Escreva para Maria Souza…'), findsOneWidget);
        expect(leituras, 1);
      });

      testWidgets('depois de sair dos sussurros o aviso deixa de mexer na lista', (tester) async {
        await abrirSussurros(tester, api(listar: () async => [mariaDeU2, joaoDeU4]));
        await tester.tap(tiles.at(0));
        await tester.pumpAndSettle();

        await entregar(tester, const PerfilAoVivo(pessoa: 'u2', nome: 'Maria Souza'));

        expect(tester.takeException(), isNull);
        expect(find.text('Maria Souza'), findsNothing);
      });

      testWidgets('o aviso que chega enquanto a lista carrega vale quando ela chegar', (tester) async {
        final espera = Completer<List<Sussurro>>();
        await tester.pumpWidget(
          tela(
            listar: () async => [orbita, sala],
            sussurros: api(listar: () => espera.future),
            aoVivo: aoVivo.ao,
          ),
        );
        await tester.pump();
        await tester.tap(tileDeSussurros);
        await tester.pump();
        expect(find.text('Carregando sussurros…'), findsOneWidget);

        await entregar(tester, const PerfilAoVivo(pessoa: 'u2', nome: 'Maria Souza'));
        espera.complete([mariaDeU2, joaoDeU4]);
        await tester.pumpAndSettle();

        expect(find.text('Maria Souza'), findsOneWidget);
        expect(find.text('Maria'), findsNothing);
      });

      testWidgets('a releitura descarta o aviso guardado antes de ela começar', (tester) async {
        final primeira = Completer<List<Sussurro>>();
        var leituras = 0;
        await tester.pumpWidget(
          tela(
            listar: () async => [orbita, sala],
            sussurros: api(
              listar: () {
                leituras++;
                return leituras == 1 ? primeira.future : Future.value([mariaDeU2, joaoDeU4]);
              },
            ),
            aoVivo: aoVivo.ao,
          ),
        );
        await tester.pump();
        await tester.tap(tileDeSussurros);
        await tester.pump();
        await entregar(tester, const PerfilAoVivo(pessoa: 'u2', nome: 'Maria Souza'));

        aoVivo.eventos.add(aviso('d9', fala('m9', 'Ana', 'primeira vez')));
        await tester.pumpAndSettle();

        expect(find.text('Maria'), findsOneWidget);
        expect(find.text('Maria Souza'), findsNothing);
      });
    });

    group('lista viva', () {
      const ana = Sussurro(id: 'd3', com: 'Ana');

      List<String> ordem(WidgetTester tester, List<String> nomes) {
        final topos = {for (final nome in nomes) nome: tester.getTopLeft(find.text(nome).first).dy};
        return topos.keys.toList()..sort((a, b) => topos[a]!.compareTo(topos[b]!));
      }

      testWidgets('mensagem numa conversa mais abaixo a leva para o topo, sem reler a lista', (tester) async {
        var leituras = 0;
        await abrirSussurros(
          tester,
          api(
            listar: () async {
              leituras++;
              return [maria, joao];
            },
          ),
        );

        aoVivo.eventos.add(aviso('d2', fala('m9', 'João', 'subiu')));
        await tester.pumpAndSettle();

        expect(ordem(tester, ['Maria', 'João']), ['João', 'Maria']);
        expect(leituras, 1);
      });

      testWidgets('mensagem na conversa que já é a primeira não muda nada nem relê a lista', (tester) async {
        var leituras = 0;
        await abrirSussurros(
          tester,
          api(
            listar: () async {
              leituras++;
              return [maria, joao];
            },
          ),
        );

        aoVivo.eventos.add(aviso('d1', fala('m9', 'Maria', 'de novo')));
        await tester.pumpAndSettle();

        expect(ordem(tester, ['Maria', 'João']), ['Maria', 'João']);
        expect(leituras, 1);
      });

      testWidgets('a conversa que subiu mantém a ordem relativa das outras', (tester) async {
        await abrirSussurros(tester, api(listar: () async => [maria, joao, ana]));

        aoVivo.eventos.add(aviso('d3', fala('m9', 'Ana', 'subiu')));
        await tester.pumpAndSettle();

        expect(ordem(tester, ['Maria', 'João', 'Ana']), ['Ana', 'Maria', 'João']);
      });

      testWidgets('conversa nova de outra pessoa faz reler a lista e aparece no topo', (tester) async {
        var leituras = 0;
        await abrirSussurros(
          tester,
          api(
            listar: () async {
              leituras++;
              return leituras == 1 ? [maria, joao] : [ana, maria, joao];
            },
          ),
        );
        expect(find.text('Ana'), findsNothing);

        aoVivo.eventos.add(aviso('d3', fala('m9', 'Ana', 'primeira vez')));
        await tester.pumpAndSettle();

        expect(leituras, 2);
        expect(ordem(tester, ['Maria', 'João', 'Ana']), ['Ana', 'Maria', 'João']);
      });

      testWidgets('durante a releitura a lista antiga continua na tela, sem "Carregando"', (tester) async {
        final segunda = Completer<List<Sussurro>>();
        var leituras = 0;
        await abrirSussurros(
          tester,
          api(
            listar: () {
              leituras++;
              return leituras == 1 ? Future.value([maria]) : segunda.future;
            },
          ),
        );

        aoVivo.eventos.add(aviso('d3', fala('m9', 'Ana', 'primeira vez')));
        await tester.pump();

        expect(find.text('Maria'), findsOneWidget);
        expect(find.text('Carregando sussurros…'), findsNothing);

        segunda.complete([ana, maria]);
        await tester.pumpAndSettle();

        expect(find.text('Ana'), findsOneWidget);
      });

      testWidgets('se a releitura falhar a lista antiga fica e nenhuma falha aparece', (tester) async {
        var leituras = 0;
        await abrirSussurros(
          tester,
          api(
            listar: () {
              leituras++;
              return leituras == 1 ? Future.value([maria]) : Future.error(ErroDeAcesso.semConexao);
            },
          ),
        );

        aoVivo.eventos.add(aviso('d3', fala('m9', 'Ana', 'primeira vez')));
        await tester.pumpAndSettle();

        expect(find.text('Maria'), findsOneWidget);
        expect(find.byType(Falha), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('lista vazia que recebe a primeira conversa passa a mostrá-la', (tester) async {
        var leituras = 0;
        await abrirSussurros(
          tester,
          api(
            listar: () async {
              leituras++;
              return leituras == 1 ? [] : [ana];
            },
          ),
        );
        expect(find.text('Você ainda não tem sussurros.'), findsOneWidget);

        aoVivo.eventos.add(aviso('d3', fala('m9', 'Ana', 'oi')));
        await tester.pumpAndSettle();

        expect(find.text('Você ainda não tem sussurros.'), findsNothing);
        expect(find.text('Ana'), findsOneWidget);
      });

      testWidgets('aviso que chega durante a primeira leitura faz ler de novo e vale a leitura mais nova', (
        tester,
      ) async {
        final primeira = Completer<List<Sussurro>>();
        var leituras = 0;
        await tester.pumpWidget(
          tela(
            listar: () async => [orbita, sala],
            sussurros: api(
              listar: () {
                leituras++;
                return leituras == 1 ? primeira.future : Future.value([ana, maria]);
              },
            ),
            aoVivo: aoVivo.ao,
          ),
        );
        await tester.pump();
        await tester.tap(tileDeSussurros);
        await tester.pump();

        aoVivo.eventos.add(aviso('d3', fala('m9', 'Ana', 'oi')));
        await tester.pump();
        await tester.pump();
        primeira.complete([maria]);
        await tester.pumpAndSettle();

        expect(leituras, 2);
        expect(ordem(tester, ['Maria', 'Ana']), ['Ana', 'Maria']);
      });

      testWidgets('aviso de mensagem apagada não reordena nem relê', (tester) async {
        var leituras = 0;
        await abrirSussurros(
          tester,
          api(
            listar: () async {
              leituras++;
              return [maria, joao];
            },
          ),
        );

        aoVivo.eventos.add(aviso('d2', fala('m9', 'João', ''), tipo: TipoDeAviso.apagada));
        await tester.pumpAndSettle();

        expect(ordem(tester, ['Maria', 'João']), ['Maria', 'João']);
        expect(leituras, 1);
      });

      testWidgets('a conversa aberta continua aberta e selecionada quando outra sobe', (tester) async {
        await abrirSussurros(tester, api());
        await abrirConversa(tester, 'Maria');

        aoVivo.eventos.add(aviso('d2', fala('m9', 'João', 'subiu')));
        await tester.pumpAndSettle();

        expect(find.text('Escreva para Maria…'), findsOneWidget);
        final linhas = tester.widgetList<ItemDeLista>(find.byType(ItemDeLista)).toList();
        expect(linhas.map((linha) => linha.selecionado), [false, true]);
      });

      testWidgets('depois de sair dos sussurros os avisos deixam de mexer na lista', (tester) async {
        var leituras = 0;
        await abrirSussurros(
          tester,
          api(
            listar: () async {
              leituras++;
              return [maria];
            },
          ),
        );
        await tester.tap(tiles.at(0));
        await tester.pumpAndSettle();

        aoVivo.eventos.add(aviso('d3', fala('m9', 'Ana', 'oi')));
        await tester.pumpAndSettle();

        expect(leituras, 1);
      });
    });
  });

  group('busca de mensagens', () {
    late AoVivoFalso aoVivo;
    late List<String> termos;
    late List<String> lidas;
    const papo = Canal(id: 'ch9', nome: 'papo', voz: false);

    setUp(() {
      aoVivo = AoVivoFalso();
      termos = [];
      lidas = [];
    });
    tearDown(() => aoVivo.eventos.close());

    ResultadoDeBusca achadoEm(String mensagem, {required Constelacao onde, required Canal canal}) => ResultadoDeBusca(
      mensagem: mensagem,
      canal: canal.id,
      nomeDoCanal: canal.nome,
      constelacao: onde.id,
      nomeDaConstelacao: onde.nome,
      autor: 'Zélia Souza',
      conteudo: 'o achado está aqui',
      criadaEm: '2026-12-20T14:30:00Z',
    );

    ApiDeBusca busca(List<ResultadoDeBusca> achados) => ApiDeBusca(
      buscar: ({required termo}) async {
        termos.add(termo);
        return achados;
      },
    );

    Future<PaginaDeMensagens> historico({required String canal, String? antes}) async {
      lidas.add(canal);
      return PaginaDeMensagens(
        mensagens: [for (var i = 0; i < 40; i++) fala('$canal-m$i', 'Ana', 'fala $i', autorId: 'u2')],
      );
    }

    Future<void> abrir(
      WidgetTester tester,
      ApiDeBusca api, {
      List<Constelacao> constelacoes = const [orbita, sala],
      ApiDeSussurros sussurros = semSussurros,
    }) async {
      await tester.pumpWidget(
        tela(listar: () async => constelacoes, paginas: historico, busca: api, aoVivo: aoVivo.ao, sussurros: sussurros),
      );
      await tester.pump();
    }

    final lupa = find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == 'Buscar mensagens');

    final campoDaBusca = find.descendant(of: find.byType(CorpoDaBusca), matching: find.byType(EditableText));

    Future<void> ctrlF(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pump();
      await tester.pump();
    }

    Future<void> procurar(WidgetTester tester, String termo) async {
      await tester.enterText(campoDaBusca, termo);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
    }

    Future<void> escolherAchado(WidgetTester tester) async {
      await tester.tap(find.text('Zélia Souza'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 1));
    }

    bool? destacada(WidgetTester tester, String id) {
      final cartao = find.descendant(of: find.byKey(ValueKey(id)), matching: find.byType(CartaoDeMensagem));
      return cartao.evaluate().isEmpty ? null : tester.widget<CartaoDeMensagem>(cartao).destacada;
    }

    testWidgets('a lupa da barra tem nome para o leitor de tela e abre a busca', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester, busca(const []));
      expect(find.bySemanticsLabel('Buscar mensagens'), findsOneWidget);
      expect(find.byType(CorpoDaBusca), findsNothing);

      await tester.tap(lupa);
      await tester.pump();
      await tester.pump();

      expect(find.byType(CorpoDaBusca), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('a lupa fica no grupo de cima, abaixo de Sussurros, e não vira a seleção da barra', (tester) async {
      await abrir(tester, busca(const []));
      expect(tester.getTopLeft(lupa).dy, greaterThan(tester.getTopLeft(tileDeSussurros).dy));
      expect(tester.getTopLeft(lupa).dy, lessThan(tester.getTopLeft(tiles.first).dy));
      await tester.tap(lupa);
      await tester.pump();
      expect(tester.widgetList<BarraLateral>(barras).elementAt(0).selecionado, isNull);
    });

    testWidgets('Ctrl+F abre a busca e uma segunda vez com ela aberta não abre outra', (tester) async {
      await abrir(tester, busca(const []));
      await ctrlF(tester);
      expect(find.byType(CorpoDaBusca), findsOneWidget);

      await ctrlF(tester);
      expect(find.byType(CorpoDaBusca), findsOneWidget);
    });

    testWidgets('soltar o F com o Ctrl ainda apertado não conta como atalho tratado', (tester) async {
      await abrir(tester, busca(const []));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF), isTrue);
      await tester.pump();
      await tester.pump();
      expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF), isFalse);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    });

    testWidgets('F sem Ctrl não abre a busca', (tester) async {
      await abrir(tester, busca(const []));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pump();
      expect(find.byType(CorpoDaBusca), findsNothing);
    });

    testWidgets('com as configurações abertas, Ctrl+F não abre a busca', (tester) async {
      await abrir(tester, busca(const []));
      await tester.tap(find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == 'Configurações'));
      await tester.pumpAndSettle();

      await ctrlF(tester);

      expect(find.byType(CorpoDaBusca), findsNothing);
    });

    testWidgets('depois de fechar com Esc, Ctrl+F abre de novo e nada na conversa mudou', (tester) async {
      await abrir(tester, busca(const []));
      await ctrlF(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(CorpoDaBusca), findsNothing);
      expect(conversa, findsNothing);
      expect(lidas, isEmpty);

      await ctrlF(tester);
      expect(find.byType(CorpoDaBusca), findsOneWidget);
    });

    testWidgets('escolher um achado de outra constelação abre o canal dela e leva à mensagem', (tester) async {
      await abrir(tester, busca([achadoEm('ch9-m5', onde: sala, canal: papo)]));
      await ctrlF(tester);
      await procurar(tester, 'achado');
      expect(termos, ['achado']);

      await escolherAchado(tester);

      expect(find.byType(CorpoDaBusca), findsNothing);
      expect(tituloDaConversa('papo'), findsOneWidget);
      expect(lidas, ['ch9']);
      expect(aoVivo.acompanhados.last, 'ch9');
      expect(destacada(tester, 'ch9-m5'), isTrue);
    });

    testWidgets('achado no canal que já está aberto não recarrega o canal e leva à mensagem', (tester) async {
      await abrir(tester, busca([achadoEm('ch1-m5', onde: orbita, canal: orbita.grupos.first.canais.first)]));
      await tester.tap(find.text('# geral'));
      await tester.pumpAndSettle();
      expect(lidas, ['ch1']);
      expect(destacada(tester, 'ch1-m5'), isNull);

      await ctrlF(tester);
      await procurar(tester, 'achado');
      await escolherAchado(tester);

      expect(lidas, ['ch1']);
      expect(destacada(tester, 'ch1-m5'), isTrue);
    });

    testWidgets('achado em outro canal da mesma constelação troca de canal sem sair da constelação', (tester) async {
      final avisos = dupla.grupos.first.canais.last;
      await abrir(
        tester,
        busca([achadoEm('chB-m5', onde: dupla, canal: avisos)]),
        constelacoes: [dupla],
      );
      await tester.tap(find.text('# prosa'));
      await tester.pumpAndSettle();

      await ctrlF(tester);
      await procurar(tester, 'achado');
      await escolherAchado(tester);

      expect(lidas, ['chA', 'chB']);
      expect(tituloDaConversa('avisos'), findsOneWidget);
      expect(destacada(tester, 'chB-m5'), isTrue);
    });

    testWidgets('achado escolhido de dentro dos sussurros volta para os canais e leva à mensagem', (tester) async {
      final sussurros = ApiDeSussurros(
        listar: () async => const <Sussurro>[],
        listarMensagens: _semPagina,
        enviar: _semEnvioDeSussurro,
        apagar: _semExclusaoDeSussurro,
      );
      await abrir(
        tester,
        busca([achadoEm('ch9-m5', onde: sala, canal: papo)]),
        sussurros: sussurros,
      );
      await tester.tap(tileDeSussurros);
      await tester.pumpAndSettle();
      expect(find.text('# geral'), findsNothing);

      await ctrlF(tester);
      await procurar(tester, 'achado');
      await escolherAchado(tester);

      expect(tester.widgetList<BarraLateral>(barras).elementAt(0).selecionado, isNull);
      expect(tituloDaConversa('papo'), findsOneWidget);
      expect(destacada(tester, 'ch9-m5'), isTrue);
    });

    testWidgets('achado na constelação que estava escolhida, vindo dos sussurros, também volta para os canais', (
      tester,
    ) async {
      final sussurros = ApiDeSussurros(
        listar: () async => const <Sussurro>[],
        listarMensagens: _semPagina,
        enviar: _semEnvioDeSussurro,
        apagar: _semExclusaoDeSussurro,
      );
      await abrir(
        tester,
        busca([achadoEm('ch1-m5', onde: orbita, canal: orbita.grupos.first.canais.first)]),
        sussurros: sussurros,
      );
      await tester.tap(tileDeSussurros);
      await tester.pumpAndSettle();
      expect(find.text('# geral'), findsNothing);

      await ctrlF(tester);
      await procurar(tester, 'achado');
      await escolherAchado(tester);

      expect(tester.widgetList<BarraLateral>(barras).elementAt(0).selecionado, isNull);
      expect(tituloDaConversa('geral'), findsOneWidget);
      expect(destacada(tester, 'ch1-m5'), isTrue);
    });

    testWidgets('voltar depois ao mesmo canal não repete o pulo', (tester) async {
      await abrir(tester, busca([achadoEm('ch9-m5', onde: sala, canal: papo)]));
      await ctrlF(tester);
      await procurar(tester, 'achado');
      await escolherAchado(tester);
      await tester.pump(Duracoes.destaqueDaMensagem);
      await tester.pump(Duracoes.estado);
      expect(destacada(tester, 'ch9-m5'), isFalse);

      await tester.tap(tiles.first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('# geral'));
      await tester.pumpAndSettle();
      await tester.tap(tiles.at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('# papo'));
      await tester.pumpAndSettle();

      expect(lidas, ['ch9', 'ch1', 'ch9']);
      expect(destacada(tester, 'ch9-m5'), isNot(isTrue));
    });

    testWidgets('depois de sair da tela, Ctrl+F não faz nada nem lança erro', (tester) async {
      await abrir(tester, busca(const []));
      await tester.pumpWidget(const SizedBox());

      await ctrlF(tester);

      expect(tester.takeException(), isNull);
    });

    testWidgets('achado de um canal que a lista não tem não muda nada e não lança erro', (tester) async {
      const fantasma = Canal(id: 'zzz', nome: 'fantasma', voz: false);
      await abrir(tester, busca([achadoEm('zzz-m1', onde: sala, canal: fantasma)]));
      await ctrlF(tester);
      await procurar(tester, 'achado');

      await escolherAchado(tester);

      expect(conversa, findsNothing);
      expect(lidas, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  group('mensagens fixadas pela tela inicial', () {
    late List<String> fixados;
    late List<String> lidas;

    setUp(() {
      fixados = [];
      lidas = [];
    });

    Future<List<Mensagem>> duas({required String canal}) async => [
      fala('m1', 'Pessoa de Teste', 'minha fala', autorId: 'u1'),
      fala('m2', 'Outra', 'fala dela', autorId: 'u2'),
    ];

    ApiDeFixadas api() => ApiDeFixadas(
      fixar: ({required canal, required mensagem}) async => fixados.add('$canal/$mensagem'),
      desafixar: ({required canal, required mensagem}) async => fixados.add('desafixou $canal/$mensagem'),
      listar: ({required canal}) async {
        lidas.add(canal);
        return [fala('m2', 'Outra', 'fala dela', autorId: 'u2')];
      },
    );

    Future<void> abrirAvisos(WidgetTester tester) async {
      await tester.pumpWidget(tela(listar: () async => [dupla], mensagens: duas, fixadas: api()));
      await tester.pump();
      await tester.tap(find.text('# avisos'));
      await tester.pumpAndSettle();
    }

    testWidgets('Fixar no menu manda o canal aberto e o id da mensagem', (tester) async {
      await abrirAvisos(tester);

      await tester.tapAt(tester.getCenter(find.text('fala dela')), buttons: kSecondaryButton);
      await tester.pump();
      await tester.tap(find.text('Fixar mensagem'));
      await tester.pumpAndSettle();

      expect(fixados, ['chB/m2']);
    });

    testWidgets('o título de cada coluna é uma linha de 24 dp, na coluna de canais, de membros e da conversa', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        tela(listar: () async => [dupla], mensagens: duas, fixadas: api(), tamanho: const Size(1280, 720)),
      );
      await tester.pump();
      await tester.tap(find.text('# avisos'));
      await tester.pumpAndSettle();

      final titulos = find.byType(TituloDaColuna);
      expect(titulos, findsNWidgets(3));
      for (final titulo in titulos.evaluate()) {
        expect(tester.getSize(find.byWidget(titulo.widget)).height, Medidas.alvoMinimo);
      }
    });

    testWidgets('o alfinete do cabeçalho abre o painel com as fixadas do canal aberto', (tester) async {
      await abrirAvisos(tester);

      await tester.tap(find.byType(BotaoIcone));
      await tester.pumpAndSettle();

      expect(lidas, ['chB']);
      expect(find.text('Mensagens fixadas'), findsOneWidget);
    });

    testWidgets('trocar de canal leva o alfinete a ler o canal novo', (tester) async {
      await abrirAvisos(tester);
      await tester.tap(find.text('# prosa'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(BotaoIcone));
      await tester.pumpAndSettle();

      expect(lidas, ['chA']);
    });
  });

  group('seletor de GIF e figurinhas pela tela inicial', () {
    const maria = Sussurro(id: 'd1', com: 'Maria', pessoa: 'u2');
    late List<String> pedidos;
    late AoVivoFalso aoVivo;

    setUp(() {
      pedidos = [];
      aoVivo = AoVivoFalso();
    });
    tearDown(() => unawaited(aoVivo.eventos.close()));

    Gif gifDe(String id) => Gif(
      id: id,
      titulo: 'gato $id',
      miniatura: 'https://giphy.exemplo/$id/pequeno.gif',
      url: 'https://giphy.exemplo/$id/inteiro.gif',
      largura: 480,
      altura: 270,
      tamanho: BigInt.from(1000),
    );

    Figurinha figurinhaDe(String id) => Figurinha(
      id: id,
      nome: 'aceno $id',
      url: '/uploads/$id.png',
      imagem: 'https://astra.exemplo/uploads/$id.png',
      largura: 128,
      altura: 128,
    );

    Mensagem enviada(String id) => fala(id, 'Pessoa de Teste', 'enviada $id', autorId: 'u1');

    ApiDoSeletor api() => ApiDoSeletor(
      gifsDisponiveis: () async => true,
      listarGifs: ({termo, posicao}) async => PaginaDeGifs(gifs: [gifDe('g1')]),
      enviarGifNoCanal: ({required canal, required gif, respondeA}) async {
        pedidos.add('gif canal $canal ${gif.id}');
        return enviada('n1');
      },
      enviarGifNoSussurro: ({required conversa, required gif, respondeA}) async {
        pedidos.add('gif sussurro $conversa ${gif.id}');
        return enviada('n2');
      },
      listarFigurinhas: ({required constelacao}) async {
        pedidos.add('lista figurinhas $constelacao');
        return [figurinhaDe('f1')];
      },
      enviarFigurinha: ({required canal, required figurinha, respondeA}) async {
        pedidos.add('figurinha canal $canal ${figurinha.id}');
        return enviada('n3');
      },
      listarEmojisRecentes: () => ['🔥'],
      registrarEmojiRecente: ({required emoji}) async {
        pedidos.add('recente $emoji');
        return [emoji];
      },
    );

    Finder botaoDoSeletor() =>
        find.byWidgetPredicate((item) => item is BotaoIcone && item.rotulo == 'GIF e figurinhas');

    Future<void> abrirAvisos(WidgetTester tester, {ApiDoSeletor? seletor}) async {
      await tester.pumpWidget(tela(listar: () async => [dupla], seletor: seletor));
      await tester.pump();
      await tester.tap(find.text('# avisos'));
      await tester.pumpAndSettle();
    }

    Future<void> abrirOSeletor(WidgetTester tester) async {
      await tester.tap(botaoDoSeletor());
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
    }

    testWidgets('sem a API do seletor a conversa não tem o botão', (tester) async {
      await abrirAvisos(tester);

      expect(botaoDoSeletor(), findsNothing);
    });

    testWidgets('um GIF escolhido no canal vai para o canal aberto', (tester) async {
      await abrirAvisos(tester, seletor: api());

      await abrirOSeletor(tester);
      await tester.tap(find.byWidgetPredicate((item) => item is CelulaDeImagem && item.rotulo == 'gato g1'));
      await tester.pumpAndSettle();

      expect(pedidos, ['lista figurinhas c4', 'gif canal chB g1']);
      expect(find.text('enviada n1'), findsOneWidget);
    });

    testWidgets('as figurinhas vêm da constelação do canal aberto e a escolhida vai para o canal', (tester) async {
      await abrirAvisos(tester, seletor: api());

      await abrirOSeletor(tester);
      await tester.tap(find.text('Figurinhas'));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      await tester.tap(find.byWidgetPredicate((item) => item is CelulaDeImagem && item.rotulo == 'aceno f1'));
      await tester.pumpAndSettle();

      expect(pedidos, ['lista figurinhas c4', 'figurinha canal chB f1']);
      expect(find.text('enviada n3'), findsOneWidget);
    });

    Finder botaoDeEmoji() => find.byWidgetPredicate((item) => item is BotaoIcone && item.rotulo == 'Emojis');

    testWidgets('o botão de emoji aparece no canal, ao lado do botão de GIF', (tester) async {
      await abrirAvisos(tester, seletor: api());

      expect(botaoDeEmoji(), findsOneWidget);
      expect(tester.getTopLeft(botaoDeEmoji()).dx, lessThan(tester.getTopLeft(botaoDoSeletor()).dx));
    });

    testWidgets('um emoji escolhido entra no campo, nos recentes abertos primeiro, e vira recente', (tester) async {
      await abrirAvisos(tester, seletor: api());

      await tester.tap(botaoDeEmoji());
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      await tester.tap(find.byWidgetPredicate((item) => item is BotaoIcone && item.rotulo == '🔥'));
      await tester.pump();

      expect(tester.widget<EditableText>(find.byType(EditableText).first).controller.text, '🔥');
      expect(pedidos, contains('recente 🔥'));

      await tester.tap(find.byWidgetPredicate((item) => item is BotaoIcone && item.rotulo == 'Rostos'));
      await tester.pump();
      await tester.tap(find.byWidgetPredicate((item) => item is BotaoIcone && item.rotulo == '😎'));
      await tester.pump();

      expect(tester.widget<EditableText>(find.byType(EditableText).first).controller.text, '🔥😎');
      expect(pedidos, contains('recente 😎'));
    });

    testWidgets('o sussurro também tem o botão de emoji', (tester) async {
      final sussurros = ApiDeSussurros(
        listar: () async => [maria],
        listarMensagens: ({required conversa, antes}) async => const PaginaDeMensagens(mensagens: []),
        enviar: ({required conversa, required conteudo, respondeA}) => throw StateError('enviou "$conteudo"'),
        apagar: ({required conversa, required mensagem}) => throw StateError('apagou $mensagem'),
      );
      await tester.pumpWidget(
        tela(listar: () async => [orbita, sala], sussurros: sussurros, aoVivo: aoVivo.ao, seletor: api()),
      );
      await tester.pump();
      await tester.tap(tileDeSussurros);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maria').first);
      await tester.pumpAndSettle();

      expect(botaoDeEmoji(), findsOneWidget);
      expect(botaoDoSeletor(), findsOneWidget);
    });

    testWidgets('sem a API do seletor também não há botão de emoji', (tester) async {
      await abrirAvisos(tester);

      expect(botaoDeEmoji(), findsNothing);
    });

    testWidgets('no sussurro só há GIFs, e o GIF vai para a conversa aberta', (tester) async {
      final sussurros = ApiDeSussurros(
        listar: () async => [maria],
        listarMensagens: ({required conversa, antes}) async => const PaginaDeMensagens(mensagens: []),
        enviar: ({required conversa, required conteudo, respondeA}) => throw StateError('enviou "$conteudo"'),
        apagar: ({required conversa, required mensagem}) => throw StateError('apagou $mensagem'),
      );
      await tester.pumpWidget(
        tela(listar: () async => [orbita, sala], sussurros: sussurros, aoVivo: aoVivo.ao, seletor: api()),
      );
      await tester.pump();
      await tester.tap(tileDeSussurros);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maria').first);
      await tester.pumpAndSettle();

      await abrirOSeletor(tester);
      expect(find.text('Figurinhas'), findsNothing);
      await tester.tap(find.byWidgetPredicate((item) => item is CelulaDeImagem && item.rotulo == 'gato g1'));
      await tester.pumpAndSettle();

      expect(pedidos, ['gif sussurro d1 g1']);
      expect(find.text('enviada n2'), findsOneWidget);
    });
  });
}
