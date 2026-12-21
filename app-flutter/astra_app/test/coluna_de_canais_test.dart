import 'dart:async';

import 'package:astra_app/src/rust/api/ao_vivo.dart' show PresencaAoVivo;
import 'package:astra_app/src/rust/api/constelacoes.dart' show Canal, GrupoDeCanais;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros, Membro;
import 'package:astra_app/src/rust/api/voz_ao_vivo.dart' show PessoasNaSalaDeVoz, PresencaDeVoz;
import 'package:astra_app/tela_inicial/coluna_de_canais.dart';
import 'package:astra_app/tela_inicial/na_chamada.dart';
import 'package:astra_app/voz.dart' show Voz;
import 'package:astra_ui/astra_ui.dart' show AvatarDeInicial, Cores, Espacos, Medidas, ProvedorDeImagens;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'apoio/imagens_de_teste.dart';
import 'apoio/textos_de_teste.dart';

const geral = Canal(id: 'ch1', nome: 'geral', voz: false);
const estar = Canal(id: 'v1', nome: 'Sala de estar', voz: true);
const jogos = Canal(id: 'v2', nome: 'Jogos', voz: true);

const gruposComVoz = [
  GrupoDeCanais(categoria: null, canais: [geral]),
  GrupoDeCanais(categoria: 'Encontros', canais: [estar, jogos]),
];

const soTexto = [
  GrupoDeCanais(categoria: null, canais: [geral]),
];

Membro membro(String id, String nome) => Membro(id: id, nome: nome, online: true, cargos: const []);

Future<List<GrupoDeMembros>> membrosDeTeste() async => [
  GrupoDeMembros(
    titulo: 'Membros',
    membros: [membro('u1', 'Zeca'), membro('u2', 'ana')],
  ),
];

PessoasNaSalaDeVoz sala(String canal, List<String> pessoas) => PessoasNaSalaDeVoz(canal: canal, pessoas: pessoas);

PresencaDeVoz aviso(String canal, String pessoa, {required bool entrou}) =>
    PresencaDeVoz(canal: canal, pessoa: pessoa, entrou: entrou);

class Cena {
  Cena(this.tester);

  final WidgetTester tester;
  final avisos = StreamController<PresencaDeVoz>.broadcast();
  final reconexoes = StreamController<PresencaAoVivo>.broadcast();
  final naChamada = ValueNotifier<NaChamada>(NaChamada.ninguem);
  final pedidos = <List<String>>[];
  final abertos = <String>[];
  final entradas = <String>[];
  Future<List<GrupoDeMembros>> Function() membros = membrosDeTeste;
  ImagensDeTeste? imagens;
  List<PessoasNaSalaDeVoz> naSala = [
    sala('v1', ['u2', 'u1']),
  ];

  Voz get voz => Voz(
    lerPresenca: ({required canais}) async {
      pedidos.add(List.of(canais));
      return naSala;
    },
    iniciarPresenca: () => avisos.stream,
  );

  Widget coluna(List<GrupoDeCanais> grupos) => comTextos(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(800, 600)),
        child: FocusScope(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 320,
              child: ColunaDeCanais(
                grupos: grupos,
                aberto: null,
                aoAbrir: (canal) => abertos.add(canal.id),
                aoEntrarNaVoz: (canal) => entradas.add(canal.id),
                voz: voz,
                naChamada: naChamada,
                presencas: reconexoes.stream,
                carregarMembros: membros,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> montar([List<GrupoDeCanais> grupos = gruposComVoz]) async {
    final arvore = coluna(grupos);
    await tester.pumpWidget(
      switch (imagens) {
        final fabrica? => ProvedorDeImagens(fabrica: fabrica.fabrica, child: arvore),
        null => arvore,
      },
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> avisar(PresencaDeVoz novo) async {
    avisos.add(novo);
    await tester.idle();
    await tester.pump();
  }

  Future<void> falar(
    String? canal,
    Set<String> ids, {
    Set<String> mudos = const {},
    Set<String> surdos = const {},
  }) async {
    naChamada.value = NaChamada(canal: canal, falando: ids, mudos: mudos, surdos: surdos);
    await tester.pump();
  }

  Future<void> encerrar() async {
    await tester.pumpWidget(const SizedBox());
    naChamada.dispose();
    await avisos.close();
    await reconexoes.close();
  }
}

Finder get avatares => find.byWidgetPredicate((item) => item is AvatarDeInicial && item.pequeno);

void main() {
  late Cena cena;

  testWidgets('quem está na sala de voz aparece sob o canal, com avatar pequeno e o nome em ordem', (tester) async {
    cena = Cena(tester);
    await cena.montar();

    expect(find.text('ana'), findsOneWidget);
    expect(find.text('Zeca'), findsOneWidget);
    expect(avatares, findsNWidgets(2));
    expect(tester.getTopLeft(find.text('ana')).dy, lessThan(tester.getTopLeft(find.text('Zeca')).dy));
    expect(tester.getTopLeft(find.text('voz · Sala de estar')).dy, lessThan(tester.getTopLeft(find.text('ana')).dy));
    expect(
      tester.getTopLeft(avatares.first).dx,
      tester.getTopLeft(find.text('voz · Sala de estar')).dx + Espacos.cartaoX,
    );
    await cena.encerrar();
  });

  testWidgets('quem está na sala e tem foto mostra a foto parada, e quem não tem mantém a inicial', (tester) async {
    cena = Cena(tester);
    cena.imagens = await prepararImagens(tester);
    cena.membros = () async => [
      GrupoDeMembros(
        titulo: 'Membros',
        membros: [
          const Membro(id: 'u1', nome: 'Zeca', online: true, cargos: [], avatar: 'https://cdn.exemplo/zeca.webp'),
          membro('u2', 'ana'),
        ],
      ),
    ];
    await cena.montar();

    expect(cena.imagens!.pedidos, ['https://cdn.exemplo/zeca.webp']);
    expect(find.descendant(of: avatares, matching: find.byType(RawImage)), findsOneWidget);
    expect(find.descendant(of: avatares, matching: find.text('A')), findsOneWidget);
    expect(find.descendant(of: avatares, matching: find.text('Z')), findsNothing);
    await cena.encerrar();
  });

  testWidgets('a sala vazia e o canal de texto não ganham linha de pessoa', (tester) async {
    cena = Cena(tester);
    await cena.montar();

    expect(find.text('# geral'), findsOneWidget);
    expect(find.text('voz · Jogos'), findsOneWidget);
    expect(avatares, findsNWidgets(2));
    await cena.encerrar();
  });

  testWidgets('quem entra ou sai da sala aparece e some na hora, sem nova leitura', (tester) async {
    cena = Cena(tester);
    await cena.montar();
    expect(cena.pedidos, hasLength(1));

    await cena.avisar(aviso('v2', 'u1', entrou: true));
    expect(find.text('Zeca'), findsNWidgets(2));
    expect(avatares, findsNWidgets(3));

    await cena.avisar(aviso('v1', 'u1', entrou: false));
    expect(find.text('Zeca'), findsOneWidget);
    expect(avatares, findsNWidgets(2));
    expect(cena.pedidos, hasLength(1));
    await cena.encerrar();
  });

  testWidgets('quem não está na lista de membros aparece como pessoa desconhecida', (tester) async {
    cena = Cena(tester);
    cena.naSala = [
      sala('v2', ['u9']),
    ];
    await cena.montar();

    expect(find.text('Pessoa desconhecida'), findsOneWidget);
    expect(avatares, findsOneWidget);
    await cena.encerrar();
  });

  testWidgets('a leitura pede só os canais de voz, todos numa chamada', (tester) async {
    cena = Cena(tester);
    await cena.montar();

    expect(cena.pedidos, [
      ['v1', 'v2'],
    ]);
    await cena.encerrar();
  });

  testWidgets('sem canal de voz não pede nada ao núcleo', (tester) async {
    cena = Cena(tester);
    await cena.montar(soTexto);

    expect(cena.pedidos, isEmpty);
    expect(find.text('# geral'), findsOneWidget);
    await cena.encerrar();
  });

  testWidgets('o leitor de tela ouve o canal de voz com quem está dentro', (tester) async {
    final semantica = tester.ensureSemantics();
    cena = Cena(tester);
    await cena.montar();

    expect(find.bySemanticsLabel('Canal de voz Sala de estar, com ana, Zeca'), findsOneWidget);
    expect(find.bySemanticsLabel('Canal de voz Jogos'), findsOneWidget);
    expect(find.bySemanticsLabel('Canal de texto geral'), findsOneWidget);
    await cena.encerrar();
    semantica.dispose();
  });

  testWidgets('tocar no canal de texto abre a conversa, e tocar no canal de voz pede para entrar na sala', (
    tester,
  ) async {
    cena = Cena(tester);
    await cena.montar();

    await tester.tap(find.text('voz · Sala de estar'));
    await tester.pump();
    expect(cena.entradas, ['v1']);
    expect(cena.abertos, isEmpty);

    await tester.tap(find.text('# geral'));
    await tester.pump();
    expect(cena.abertos, ['ch1']);
    expect(cena.entradas, ['v1']);
    await cena.encerrar();
  });

  testWidgets('trocar a lista de canais de voz lê de novo, e mudar só o nome de um canal não lê', (tester) async {
    cena = Cena(tester);
    await cena.montar();
    expect(cena.pedidos, hasLength(1));

    await tester.pumpWidget(
      cena.coluna(const [
        GrupoDeCanais(
          categoria: 'Encontros',
          canais: [
            Canal(id: 'v1', nome: 'Sala grande', voz: true),
            jogos,
          ],
        ),
      ]),
    );
    await tester.pump();
    expect(cena.pedidos, hasLength(1));

    await tester.pumpWidget(
      cena.coluna(const [
        GrupoDeCanais(
          categoria: 'Encontros',
          canais: [
            estar,
            jogos,
            Canal(id: 'v3', nome: 'Música', voz: true),
          ],
        ),
      ]),
    );
    await tester.pump();
    await tester.pump();
    expect(cena.pedidos.last, ['v1', 'v2', 'v3']);
    expect(cena.pedidos, hasLength(2));
    await cena.encerrar();
  });

  testWidgets('sair da tela cancela a escuta dos avisos de voz', (tester) async {
    cena = Cena(tester);
    await cena.montar();
    expect(cena.avisos.hasListener, isTrue);
    expect(cena.reconexoes.hasListener, isTrue);

    await tester.pumpWidget(const SizedBox());

    expect(cena.avisos.hasListener, isFalse);
    expect(cena.reconexoes.hasListener, isFalse);
    await cena.encerrar();
  });

  group('quem fala', () {
    Finder falando() => find.byWidgetPredicate((item) => item is AvatarDeInicial && item.pequeno && item.falando);

    testWidgets('só quem fala na sala em que estou ganha o anel, e some quando para', (tester) async {
      cena = Cena(tester);
      await cena.montar();
      expect(falando(), findsNothing);

      await cena.falar('v1', {'u2'});

      expect(falando(), findsOneWidget);
      final anel = tester.widget<AvatarDeInicial>(falando());
      expect(anel.nome, 'ana');

      await cena.falar('v1', {'u2', 'u1'});
      expect(falando(), findsNWidgets(2));

      await cena.falar('v1', {});
      expect(falando(), findsNothing);
      await cena.encerrar();
    });

    testWidgets('quem fala em outra sala, ou fora de qualquer sala, não ganha anel na sala errada', (tester) async {
      cena = Cena(tester);
      await cena.montar();

      await cena.falar('v2', {'u1', 'u2'});
      expect(falando(), findsNothing);

      await cena.falar(null, {'u1'});
      expect(falando(), findsNothing);
      await cena.encerrar();
    });

    testWidgets('o anel não mexe nas linhas nem pede nova leitura da presença', (tester) async {
      cena = Cena(tester);
      await cena.montar();
      final antes = [
        for (final nome in ['ana', 'Zeca']) tester.getTopLeft(find.text(nome)),
      ];
      final alturaAntes = tester.getSize(find.byType(ColunaDeCanais)).height;

      await cena.falar('v1', {'u2', 'u1'});

      expect([
        for (final nome in ['ana', 'Zeca']) tester.getTopLeft(find.text(nome)),
      ], antes);
      expect(tester.getSize(find.byType(ColunaDeCanais)).height, alturaAntes);
      expect(cena.pedidos, hasLength(1));
      await cena.encerrar();
    });

    testWidgets('o leitor de tela ouve falando ao lado do nome de quem fala', (tester) async {
      final semantica = tester.ensureSemantics();
      cena = Cena(tester);
      await cena.montar();

      await cena.falar('v1', {'u2'});

      expect(find.bySemanticsLabel('Canal de voz Sala de estar, com ana (falando), Zeca'), findsOneWidget);
      await cena.falar('v1', {});
      expect(find.bySemanticsLabel('Canal de voz Sala de estar, com ana, Zeca'), findsOneWidget);
      semantica.dispose();
      await cena.encerrar();
    });

    testWidgets('pessoa desconhecida que fala também leva falando no rótulo', (tester) async {
      final semantica = tester.ensureSemantics();
      cena = Cena(tester);
      cena.naSala = [
        sala('v2', ['u9']),
      ];
      await cena.montar();

      await cena.falar('v2', {'u9'});

      expect(find.bySemanticsLabel('Canal de voz Jogos, com Pessoa desconhecida (falando)'), findsOneWidget);
      semantica.dispose();
      await cena.encerrar();
    });
  });

  group('mudo e sem ouvir', () {
    final microfoneCortado = find.byIcon(LucideIcons.micOff);
    final fonesCortados = find.byIcon(LucideIcons.headphoneOff);

    testWidgets('cada ícone aparece só em quem está naquele estado, e nada aparece sem estado', (tester) async {
      cena = Cena(tester);
      await cena.montar();
      expect(microfoneCortado, findsNothing);
      expect(fonesCortados, findsNothing);

      await cena.falar('v1', {}, mudos: {'u2'});
      expect(microfoneCortado, findsOneWidget);
      expect(fonesCortados, findsNothing);

      await cena.falar('v1', {}, surdos: {'u1'});
      expect(microfoneCortado, findsNothing);
      expect(fonesCortados, findsOneWidget);

      await cena.falar('v1', {}, mudos: {'u1', 'u2'}, surdos: {'u2'});
      expect(microfoneCortado, findsNWidgets(2));
      expect(fonesCortados, findsOneWidget);

      await cena.falar('v1', {});
      expect(microfoneCortado, findsNothing);
      expect(fonesCortados, findsNothing);
      await cena.encerrar();
    });

    testWidgets('o ícone vai no fim da linha de quem está mudo, alinhado entre as linhas e centrado no avatar', (
      tester,
    ) async {
      cena = Cena(tester);
      await cena.montar();

      await cena.falar('v1', {}, mudos: {'u1', 'u2'});

      final icones = tester.widgetList<Icon>(microfoneCortado).toList();
      expect(icones, hasLength(2));
      final (primeiro, segundo) = (tester.getRect(microfoneCortado.at(0)), tester.getRect(microfoneCortado.at(1)));
      expect(primeiro.right, segundo.right);
      expect(primeiro.left, greaterThan(tester.getTopRight(find.text('ana')).dx));
      expect(primeiro.size, const Size.square(14));
      expect(primeiro.center.dy, tester.getCenter(avatares.at(0)).dy);
      expect(segundo.center.dy, tester.getCenter(avatares.at(1)).dy);
      await cena.encerrar();
    });

    testWidgets('o ícone tem 14 dp na cor terciária, e o microfone vem antes dos fones, a 4 dp', (tester) async {
      cena = Cena(tester);
      await cena.montar();

      await cena.falar('v1', {}, mudos: {'u2'}, surdos: {'u2'});

      final microfone = tester.widget<Icon>(microfoneCortado);
      final fones = tester.widget<Icon>(fonesCortados);
      expect((microfone.size, microfone.color), (Medidas.iconeNaSala, Cores.text3));
      expect((fones.size, fones.color), (14.0, Cores.text3));
      expect(Medidas.iconeNaSala, 14);
      final (aEsquerda, aDireita) = (tester.getRect(microfoneCortado), tester.getRect(fonesCortados));
      expect(aEsquerda.right + Espacos.respiroDoMenu, aDireita.left);
      await cena.encerrar();
    });

    testWidgets('os ícones não mexem nas linhas, na altura da coluna nem na leitura da presença', (tester) async {
      cena = Cena(tester);
      await cena.montar();
      final antes = [
        for (final nome in ['ana', 'Zeca']) tester.getTopLeft(find.text(nome)),
      ];
      final alturaAntes = tester.getSize(find.byType(ColunaDeCanais)).height;

      await cena.falar('v1', {}, mudos: {'u1', 'u2'}, surdos: {'u1', 'u2'});

      expect([
        for (final nome in ['ana', 'Zeca']) tester.getTopLeft(find.text(nome)),
      ], antes);
      expect(tester.getSize(find.byType(ColunaDeCanais)).height, alturaAntes);
      expect(cena.pedidos, hasLength(1));
      await cena.encerrar();
    });

    testWidgets('quem está mudo ou sem ouvir em outra sala, ou fora de sala, não ganha ícone na sala errada', (
      tester,
    ) async {
      cena = Cena(tester);
      await cena.montar();

      await cena.falar('v2', {}, mudos: {'u1', 'u2'}, surdos: {'u1', 'u2'});
      expect(microfoneCortado, findsNothing);
      expect(fonesCortados, findsNothing);

      await cena.falar(null, {}, mudos: {'u1'}, surdos: {'u1'});
      expect(microfoneCortado, findsNothing);
      expect(fonesCortados, findsNothing);
      await cena.encerrar();
    });

    testWidgets('o leitor de tela ouve o estado ao lado do nome, na ordem falando, mudo, sem ouvir', (tester) async {
      final semantica = tester.ensureSemantics();
      cena = Cena(tester);
      await cena.montar();

      await cena.falar('v1', {}, mudos: {'u2'});
      expect(find.bySemanticsLabel('Canal de voz Sala de estar, com ana (mudo), Zeca'), findsOneWidget);

      await cena.falar('v1', {}, surdos: {'u1'});
      expect(find.bySemanticsLabel('Canal de voz Sala de estar, com ana, Zeca (sem ouvir)'), findsOneWidget);

      await cena.falar('v1', {'u2'}, mudos: {'u2'}, surdos: {'u2'});
      expect(
        find.bySemanticsLabel('Canal de voz Sala de estar, com ana (falando, mudo, sem ouvir), Zeca'),
        findsOneWidget,
      );
      semantica.dispose();
      await cena.encerrar();
    });
  });
}
