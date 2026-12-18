import 'dart:async';

import 'package:astra_app/src/rust/api/ao_vivo.dart' show PresencaAoVivo;
import 'package:astra_app/src/rust/api/constelacoes.dart' show Canal, GrupoDeCanais;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros, Membro;
import 'package:astra_app/src/rust/api/voz_ao_vivo.dart' show PessoasNaSalaDeVoz, PresencaDeVoz;
import 'package:astra_app/tela_inicial/coluna_de_canais.dart';
import 'package:astra_app/voz.dart' show Voz;
import 'package:astra_ui/astra_ui.dart' show AvatarDeInicial, Espacos;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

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
  final pedidos = <List<String>>[];
  final abertos = <String>[];
  final entradas = <String>[];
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
                presencas: reconexoes.stream,
                carregarMembros: membrosDeTeste,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> montar([List<GrupoDeCanais> grupos = gruposComVoz]) async {
    await tester.pumpWidget(coluna(grupos));
    await tester.pump();
    await tester.pump();
  }

  Future<void> avisar(PresencaDeVoz novo) async {
    avisos.add(novo);
    await tester.idle();
    await tester.pump();
  }

  Future<void> encerrar() async {
    await tester.pumpWidget(const SizedBox());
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
}
