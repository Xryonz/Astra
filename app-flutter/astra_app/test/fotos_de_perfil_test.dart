import 'dart:async';

import 'package:astra_app/ao_vivo.dart' show AoVivo;
import 'package:astra_app/api_de_sussurros.dart' show ApiDeSussurros;
import 'package:astra_app/conversa.dart' show ColunaDaConversa;
import 'package:astra_app/perfil.dart';
import 'package:astra_app/src/rust/api/banner_do_perfil.dart' show BannerDoPerfil;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros, Membro;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/perfil.dart' show EstadoDePresenca, PerfilDaPessoa;
import 'package:astra_app/src/rust/api/perfil_ao_vivo.dart' show PerfilAoVivo;
import 'package:astra_app/src/rust/api/sussurros.dart' show Sussurro;
import 'package:astra_app/tela_inicial/area_dos_sussurros.dart' show AreaDosSussurros;
import 'package:astra_app/tela_inicial/coluna_de_membros.dart';
import 'package:astra_ui/astra_ui.dart' show AvatarDeInicial, FaixaDoPerfil, PlacaDeCor, ProvedorDeImagens;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/imagens_de_teste.dart';
import 'apoio/textos_de_teste.dart';
import 'tela_inicial_test.dart' show perfilNosMembrosDeTeste, perfilNosSussurrosDeTeste;

const enderecoDaFoto = 'https://astra.exemplo/uploads/ana.webp';
const enderecoDoBanner = 'https://astra.exemplo/uploads/banner-ana.webp';

PerfilDaPessoa perfilCom({String? avatar, BannerDoPerfil? banner}) => PerfilDaPessoa(
  nome: 'Ana Souza',
  usuario: 'ana',
  avatar: avatar,
  banner: banner,
  estado: EstadoDePresenca.online,
  criadoEm: '2026-03-15T12:00:00.000Z',
  amigosEmComum: 0,
  constelacoesEmComum: 0,
);

Widget cenario(ImagensDeTeste imagens, Widget filho) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: ProvedorDeImagens(
      fabrica: imagens.fabrica,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(400, 600)),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 280, child: filho),
        ),
      ),
    ),
  ),
);

Widget colunaDeMembros(
  ImagensDeTeste imagens,
  List<Membro> membros, {
  Stream<PerfilAoVivo> perfis = const Stream.empty(),
}) => cenario(
  imagens,
  ColunaDeMembros(
    carregar: () async => [GrupoDeMembros(titulo: 'Membros', membros: membros)],
    carregarPerfil: (pessoa) async => perfilCom(),
    presencas: const Stream.empty(),
    aplicarPresenca: ({required grupos, required pessoa, required online}) => grupos,
    perfis: perfis,
    aplicarPerfil: perfilNosMembrosDeTeste,
    meuId: 'u0',
    aoSussurrar: (pessoa) async {},
  ),
);

Finder get fotosNaTela => find.descendant(of: find.byType(AvatarDeInicial), matching: find.byType(RawImage));

Finder get fotosAnimadas => find.descendant(of: find.byType(AvatarDeInicial), matching: find.byType(Image));

Mensagem falaDe(String autor, {String? avatar}) => Mensagem(
  id: 'm1',
  autor: autor,
  autorId: 'u2',
  avatar: avatar,
  conteudo: 'bom dia',
  criadaEm: DateTime.now().toUtc().toIso8601String(),
  editada: false,
  fixada: false,
  anexos: const [],
);

Widget conversa(ImagensDeTeste imagens, Mensagem mensagem) => cenario(
  imagens,
  SizedBox(
    height: 600,
    child: ColunaDaConversa(
      canal: 'c1',
      nome: 'geral',
      mensagens: Future.value(PaginaDeMensagens(mensagens: [mensagem])),
      anteriores: (_) => throw StateError('pediu mensagens anteriores'),
      aoVivo: const Stream.empty(),
      tentarDeNovo: () {},
      enviar: (_, _) => throw StateError('enviou'),
      meuId: 'eu',
      apagar: (_) => throw StateError('apagou'),
      rascunho: '',
      guardarRascunho: (_) {},
    ),
  ),
);

Widget sussurros(
  ImagensDeTeste imagens,
  List<Sussurro> conversas, {
  Stream<PerfilAoVivo> perfis = const Stream.empty(),
}) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: ProvedorDeImagens(
      fabrica: imagens.fabrica,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(900, 600)),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 900,
            height: 600,
            child: AreaDosSussurros(
              api: ApiDeSussurros(
                listar: () async => conversas,
                abrir: ({required pessoa}) => throw StateError('abriu'),
                listarMensagens: ({required conversa, antes}) => throw StateError('listou mensagens'),
                enviar: ({required conversa, required conteudo, respondeA}) => throw StateError('enviou'),
                apagar: ({required conversa, required mensagem}) => throw StateError('apagou'),
              ),
              aoVivo: AoVivo(
                iniciar: () => const Stream.empty(),
                iniciarPresenca: () => const Stream.empty(),
                parar: () {},
                acompanhar: ({canal}) {},
                acompanharSussurro: ({conversa}) {},
                perfilNosSussurros: perfilNosSussurrosDeTeste,
              ),
              novas: const Stream.empty(),
              perfis: perfis,
              meuId: 'eu',
              rascunhos: {},
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  setUpAll(prepararDatas);

  group('foto na lista de sussurros', () {
    testWidgets('a conversa com foto mostra a foto parada e a sem foto mantém a inicial', (tester) async {
      final imagens = await prepararImagens(tester);

      await tester.pumpWidget(
        sussurros(imagens, const [
          Sussurro(id: 'd1', com: 'Ana', avatar: enderecoDaFoto),
          Sussurro(id: 'd2', com: 'Beto'),
        ]),
      );
      await tester.pump();
      await tester.pump();

      expect(imagens.pedidos, [enderecoDaFoto]);
      expect(fotosNaTela, findsOneWidget);
      expect(fotosAnimadas, findsNothing);
      expect(find.descendant(of: find.byType(AvatarDeInicial), matching: find.text('B')), findsOneWidget);
      expect(find.descendant(of: find.byType(AvatarDeInicial), matching: find.text('A')), findsNothing);
    });

    testWidgets('o perfil novo com foto troca a inicial pela foto na conversa que já estava na lista', (tester) async {
      final imagens = await prepararImagens(tester);
      final perfis = StreamController<PerfilAoVivo>();
      addTearDown(perfis.close);
      await tester.pumpWidget(
        sussurros(imagens, const [Sussurro(id: 'd1', com: 'Ana', pessoa: 'u2')], perfis: perfis.stream),
      );
      await tester.pump();
      await tester.pump();
      expect(fotosNaTela, findsNothing);

      perfis.add(const PerfilAoVivo(pessoa: 'u2', nome: 'Ana', avatar: enderecoDaFoto));
      await tester.pump();
      await tester.pump();

      expect(imagens.pedidos, [enderecoDaFoto]);
      expect(fotosNaTela, findsOneWidget);
      expect(fotosAnimadas, findsNothing);
    });

    testWidgets('o perfil novo sem foto devolve a inicial à conversa', (tester) async {
      final imagens = await prepararImagens(tester);
      final perfis = StreamController<PerfilAoVivo>();
      addTearDown(perfis.close);
      await tester.pumpWidget(
        sussurros(imagens, const [
          Sussurro(id: 'd1', com: 'Ana', pessoa: 'u2', avatar: enderecoDaFoto),
        ], perfis: perfis.stream),
      );
      await tester.pump();
      await tester.pump();
      expect(fotosNaTela, findsOneWidget);

      perfis.add(const PerfilAoVivo(pessoa: 'u2', nome: 'Ana'));
      await tester.pump();
      await tester.pump();

      expect(fotosNaTela, findsNothing);
      expect(find.descendant(of: find.byType(AvatarDeInicial), matching: find.text('A')), findsOneWidget);
    });
  });

  group('foto do autor na conversa', () {
    testWidgets('a mensagem de quem tem foto mostra a foto parada no lugar da inicial', (tester) async {
      final imagens = await prepararImagens(tester);

      await tester.pumpWidget(conversa(imagens, falaDe('Ana', avatar: enderecoDaFoto)));
      await tester.pump();
      await tester.pump();

      expect(imagens.pedidos, contains(enderecoDaFoto));
      expect(fotosNaTela, findsOneWidget);
      expect(fotosAnimadas, findsNothing);
      expect(find.descendant(of: find.byType(AvatarDeInicial), matching: find.text('A')), findsNothing);
    });

    testWidgets('a mensagem de quem não tem foto mantém a inicial e nada é pedido', (tester) async {
      final imagens = await prepararImagens(tester);

      await tester.pumpWidget(conversa(imagens, falaDe('Ana')));
      await tester.pump();
      await tester.pump();

      expect(imagens.pedidos, isEmpty);
      expect(fotosNaTela, findsNothing);
      expect(find.descendant(of: find.byType(AvatarDeInicial), matching: find.text('A')), findsOneWidget);
    });
  });

  group('foto na lista de membros', () {
    testWidgets('quem tem foto mostra a foto no lugar da inicial', (tester) async {
      final imagens = await prepararImagens(tester);

      await tester.pumpWidget(
        colunaDeMembros(imagens, const [
          Membro(id: 'u2', nome: 'Ana', online: true, cargos: [], avatar: enderecoDaFoto),
        ]),
      );
      await tester.pump();
      await tester.pump();

      expect(imagens.pedidos, contains(enderecoDaFoto));
      expect(fotosNaTela, findsOneWidget);
      expect(find.text('A'), findsNothing);
    });

    testWidgets('quem não tem foto continua com a inicial e nada é pedido', (tester) async {
      final imagens = await prepararImagens(tester);

      await tester.pumpWidget(
        colunaDeMembros(imagens, const [Membro(id: 'u2', nome: 'Ana', online: true, cargos: [])]),
      );
      await tester.pump();
      await tester.pump();

      expect(imagens.pedidos, isEmpty);
      expect(fotosNaTela, findsNothing);
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('na lista a foto fica parada: só o primeiro quadro, sem a imagem animada', (tester) async {
      final imagens = await prepararImagens(tester);

      await tester.pumpWidget(
        colunaDeMembros(imagens, const [
          Membro(id: 'u2', nome: 'Ana', online: true, cargos: [], avatar: enderecoDaFoto),
        ]),
      );
      await tester.pump();
      await tester.pump();

      expect(fotosAnimadas, findsNothing);
    });

    testWidgets('o perfil novo com foto troca a inicial pela foto na lista', (tester) async {
      final imagens = await prepararImagens(tester);
      final perfis = StreamController<PerfilAoVivo>();
      addTearDown(perfis.close);
      await tester.pumpWidget(
        colunaDeMembros(imagens, const [
          Membro(id: 'u2', nome: 'Ana', online: true, cargos: []),
        ], perfis: perfis.stream),
      );
      await tester.pump();
      await tester.pump();
      expect(fotosNaTela, findsNothing);

      perfis.add(const PerfilAoVivo(pessoa: 'u2', nome: 'Ana', avatar: enderecoDaFoto));
      await tester.pump();
      await tester.pump();

      expect(imagens.pedidos, [enderecoDaFoto]);
      expect(fotosNaTela, findsOneWidget);
      expect(fotosAnimadas, findsNothing);
    });

    testWidgets('o perfil novo sem foto devolve a inicial ao membro', (tester) async {
      final imagens = await prepararImagens(tester);
      final perfis = StreamController<PerfilAoVivo>();
      addTearDown(perfis.close);
      await tester.pumpWidget(
        colunaDeMembros(imagens, const [
          Membro(id: 'u2', nome: 'Ana', online: true, cargos: [], avatar: enderecoDaFoto),
        ], perfis: perfis.stream),
      );
      await tester.pump();
      await tester.pump();
      expect(fotosNaTela, findsOneWidget);

      perfis.add(const PerfilAoVivo(pessoa: 'u2', nome: 'Ana'));
      await tester.pump();
      await tester.pump();

      expect(fotosNaTela, findsNothing);
      expect(find.text('A'), findsOneWidget);
    });
  });

  group('foto no cartão de perfil', () {
    Future<void> abrir(WidgetTester tester, ImagensDeTeste imagens, PerfilDaPessoa perfil) async {
      await tester.pumpWidget(
        cenario(
          imagens,
          PerfilDoMembro(
            membro: const Membro(id: 'u2', nome: 'Ana', online: true, cargos: []),
            carregar: () async => perfil,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('quem tem foto mostra a foto no avatar grande', (tester) async {
      final imagens = await prepararImagens(tester);

      await abrir(tester, imagens, perfilCom(avatar: enderecoDaFoto));

      expect(imagens.pedidos, contains(enderecoDaFoto));
      expect(fotosNaTela, findsOneWidget);
      expect(find.text('A'), findsNothing);
    });

    testWidgets('no cartão a foto é a animada', (tester) async {
      final imagens = await prepararImagens(tester);

      await abrir(tester, imagens, perfilCom(avatar: enderecoDaFoto));

      expect(fotosAnimadas, findsOneWidget);
    });

    testWidgets('sem foto o avatar grande mantém a inicial', (tester) async {
      final imagens = await prepararImagens(tester);

      await abrir(tester, imagens, perfilCom());

      expect(imagens.pedidos, isEmpty);
      expect(fotosNaTela, findsNothing);
      expect(find.text('A'), findsOneWidget);
    });
  });

  group('banner no cartão de perfil', () {
    final quadroDoBanner = find.descendant(
      of: find.byType(FaixaDoPerfil),
      matching: find.byWidgetPredicate((widget) => widget is RawImage && widget.fit == BoxFit.contain),
    );

    Future<void> abrir(WidgetTester tester, ImagensDeTeste imagens, PerfilDaPessoa perfil) async {
      await tester.pumpWidget(
        cenario(
          imagens,
          PerfilDoMembro(
            membro: const Membro(id: 'u2', nome: 'Ana', online: true, cargos: []),
            carregar: () async => perfil,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('quem tem banner mostra a imagem sobre a faixa, com o zoom e a posição guardados', (tester) async {
      final imagens = await prepararImagens(tester);

      await abrir(
        tester,
        imagens,
        perfilCom(banner: const BannerDoPerfil(url: enderecoDoBanner, posicaoY: 20, escala: 150)),
      );

      expect(imagens.pedidos, [enderecoDoBanner]);
      expect(quadroDoBanner, findsOneWidget);
      final faixa = tester.widget<FaixaDoPerfil>(find.byType(FaixaDoPerfil));
      expect((faixa.imagem, faixa.escala, faixa.posicaoY), (enderecoDoBanner, 150, 20));
    });

    testWidgets('sem banner a faixa fica só com a cor ou o degrau de superfície, sem pedir imagem', (tester) async {
      final imagens = await prepararImagens(tester);

      await abrir(tester, imagens, perfilCom());

      expect(imagens.pedidos, isEmpty);
      expect(quadroDoBanner, findsNothing);
      expect(find.descendant(of: find.byType(FaixaDoPerfil), matching: find.byType(PlacaDeCor)), findsOneWidget);
    });

    testWidgets('foto e banner são duas imagens pedidas, cada uma no seu lugar', (tester) async {
      final imagens = await prepararImagens(tester);

      await abrir(
        tester,
        imagens,
        perfilCom(
          avatar: enderecoDaFoto,
          banner: const BannerDoPerfil(url: enderecoDoBanner, posicaoY: 50, escala: 100),
        ),
      );

      expect(imagens.pedidos, containsAll([enderecoDaFoto, enderecoDoBanner]));
      expect(quadroDoBanner, findsOneWidget);
      expect(fotosNaTela, findsOneWidget);
    });
  });
}
