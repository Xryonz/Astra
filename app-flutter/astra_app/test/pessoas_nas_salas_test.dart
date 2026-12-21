import 'dart:async';

import 'package:astra_app/src/rust/api/ao_vivo.dart' show PresencaAoVivo, TipoDePresenca;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros, Membro;
import 'package:astra_app/src/rust/api/voz_ao_vivo.dart' show PessoasNaSalaDeVoz, PresencaDeVoz;
import 'package:astra_app/tela_inicial/pessoas_nas_salas.dart';
import 'package:astra_app/voz.dart' show Voz;
import 'package:flutter_test/flutter_test.dart';

Membro membro(String id, String nome) => Membro(id: id, nome: nome, online: true, cargos: const []);

Future<List<GrupoDeMembros>> membrosDeTeste() async => [
  GrupoDeMembros(
    titulo: 'Membros',
    membros: [membro('u1', 'Zeca'), membro('u2', 'ana'), membro('u3', 'Caio')],
  ),
];

PessoasNaSalaDeVoz sala(String canal, List<String> pessoas) => PessoasNaSalaDeVoz(canal: canal, pessoas: pessoas);

PresencaDeVoz aviso(String canal, String pessoa, {required bool entrou}) =>
    PresencaDeVoz(canal: canal, pessoa: pessoa, entrou: entrou);

const reconexao = PresencaAoVivo(tipo: TipoDePresenca.reconectou, pessoa: '', online: true);

class Cenario {
  Cenario({this.leitura = _leituraPadrao, this.membros = membrosDeTeste}) {
    final voz = Voz(
      lerPresenca: ({required canais}) {
        pedidos.add(List.of(canais));
        return leitura(canais);
      },
      iniciarPresenca: () => avisos.stream,
    );
    pessoas = PessoasNasSalas(voz: voz, presencas: reconexoes.stream);
    pessoas.addListener(() => notificacoes++);
  }

  Future<List<PessoasNaSalaDeVoz>> Function(List<String> canais) leitura;
  Future<List<GrupoDeMembros>> Function() membros;
  final avisos = StreamController<PresencaDeVoz>.broadcast();
  final reconexoes = StreamController<PresencaAoVivo>.broadcast();
  final pedidos = <List<String>>[];
  var pedidosDeMembros = 0;
  late final PessoasNasSalas pessoas;
  var notificacoes = 0;

  static Future<List<PessoasNaSalaDeVoz>> _leituraPadrao(List<String> canais) async => [
    sala('v1', ['u2', 'u1']),
    sala('v2', ['u3']),
  ];

  Future<void> observar([List<String> canais = const ['v1', 'v2', 'v3']]) async {
    pessoas.observar(
      canais: canais,
      membros: () {
        pedidosDeMembros++;
        return membros();
      },
    );
    await pumpEventQueue();
  }

  Future<void> avisar(PresencaDeVoz a) async {
    avisos.add(a);
    await pumpEventQueue();
  }

  List<String?> nomes(String canal) => pessoas.de(canal).map((pessoa) => pessoa.nome).toList();

  void encerrar() {
    pessoas.dispose();
    unawaited(avisos.close());
    unawaited(reconexoes.close());
  }
}

void main() {
  late Cenario cenario;

  tearDown(() => cenario.encerrar());

  test('a leitura inicial traz quem está em cada sala, com o nome, em ordem alfabética sem distinguir caixa', () async {
    cenario = Cenario();
    await cenario.observar();

    expect(cenario.nomes('v1'), ['ana', 'Zeca']);
    expect(cenario.nomes('v2'), ['Caio']);
    expect(cenario.pessoas.de('v1').map((pessoa) => pessoa.id), ['u2', 'u1']);
    expect(cenario.nomes('v3'), isEmpty);
    expect(cenario.pedidos, [
      ['v1', 'v2', 'v3'],
    ]);
  });

  test('a foto do membro acompanha o nome, e quem não tem foto ou não é membro fica sem ela', () async {
    cenario = Cenario(
      leitura: (canais) async => [
        sala('v1', ['u9', 'u1', 'u2']),
      ],
      membros: () async => [
        GrupoDeMembros(
          titulo: 'Membros',
          membros: [
            const Membro(id: 'u1', nome: 'Zeca', online: true, cargos: [], avatar: 'https://cdn.exemplo/zeca.webp'),
            membro('u2', 'ana'),
          ],
        ),
      ],
    );
    await cenario.observar();

    expect(cenario.pessoas.de('v1').map((pessoa) => (pessoa.id, pessoa.avatar)), [
      ('u2', null),
      ('u1', 'https://cdn.exemplo/zeca.webp'),
      ('u9', null),
    ]);
  });

  test('quem não está na lista de membros fica sem nome e depois dos outros', () async {
    cenario = Cenario(
      leitura: (canais) async => [
        sala('v1', ['u9', 'u1']),
      ],
    );
    await cenario.observar();

    expect(cenario.nomes('v1'), ['Zeca', null]);
    expect(cenario.pessoas.de('v1').last.id, 'u9');
  });

  test('quem entra e quem sai pelo socket muda a sala e avisa a tela a cada mudança', () async {
    cenario = Cenario();
    await cenario.observar();
    final antes = cenario.notificacoes;

    await cenario.avisar(aviso('v3', 'u3', entrou: true));
    expect(cenario.nomes('v3'), ['Caio']);
    expect(cenario.notificacoes, antes + 1);

    await cenario.avisar(aviso('v1', 'u2', entrou: false));
    expect(cenario.nomes('v1'), ['Zeca']);
    expect(cenario.notificacoes, antes + 2);

    await cenario.avisar(aviso('v3', 'u3', entrou: false));
    expect(cenario.nomes('v3'), isEmpty);
  });

  test('aviso repetido ou de quem já saiu não avisa a tela de novo', () async {
    cenario = Cenario();
    await cenario.observar();
    final antes = cenario.notificacoes;

    await cenario.avisar(aviso('v1', 'u2', entrou: true));
    await cenario.avisar(aviso('v3', 'u1', entrou: false));

    expect(cenario.notificacoes, antes);
  });

  test('aviso de um canal que não é da constelação observada é ignorado', () async {
    cenario = Cenario();
    await cenario.observar();
    final antes = cenario.notificacoes;

    await cenario.avisar(aviso('outro', 'u1', entrou: true));

    expect(cenario.pessoas.de('outro'), isEmpty);
    expect(cenario.notificacoes, antes);
  });

  test('aviso que chega durante a leitura vale depois dela', () async {
    final leitura = Completer<List<PessoasNaSalaDeVoz>>();
    cenario = Cenario(leitura: (canais) => leitura.future);
    await cenario.observar();

    await cenario.avisar(aviso('v2', 'u1', entrou: true));
    leitura.complete([
      sala('v2', ['u3']),
    ]);
    await pumpEventQueue();

    expect(cenario.nomes('v2'), ['Caio', 'Zeca']);
  });

  test('depois de reconectar o socket relê as salas e troca o que a tela tinha', () async {
    cenario = Cenario();
    await cenario.observar();
    cenario.leitura = (canais) async => [
      sala('v2', ['u1']),
    ];

    cenario.reconexoes.add(reconexao);
    await pumpEventQueue();

    expect(cenario.pedidos, hasLength(2));
    expect(cenario.nomes('v1'), isEmpty);
    expect(cenario.nomes('v2'), ['Zeca']);
  });

  test('presença de gente que ficou online ou offline não faz reler as salas', () async {
    cenario = Cenario();
    await cenario.observar();

    cenario.reconexoes.add(const PresencaAoVivo(tipo: TipoDePresenca.mudou, pessoa: 'u1', online: false));
    await pumpEventQueue();

    expect(cenario.pedidos, hasLength(1));
  });

  test('se a releitura falha, a tela fica com o que tinha e nada estoura', () async {
    cenario = Cenario();
    await cenario.observar();
    cenario.leitura = (canais) => Future.error(StateError('sem rede'));

    cenario.reconexoes.add(reconexao);
    await pumpEventQueue();

    expect(cenario.nomes('v1'), ['ana', 'Zeca']);
  });

  test('trocar de constelação descarta a leitura da anterior que chega atrasada', () async {
    final lenta = Completer<List<PessoasNaSalaDeVoz>>();
    cenario = Cenario(
      leitura: (canais) => canais.contains('v1')
          ? lenta.future
          : Future.value([
              sala('w1', ['u3']),
            ]),
    );
    await cenario.observar(['v1']);

    await cenario.observar(['w1']);
    lenta.complete([
      sala('v1', ['u1']),
    ]);
    await pumpEventQueue();

    expect(cenario.pessoas.de('v1'), isEmpty);
    expect(cenario.nomes('w1'), ['Caio']);
  });

  test('ao trocar de constelação as pessoas da anterior somem na hora', () async {
    cenario = Cenario();
    await cenario.observar();
    cenario.leitura = (canais) => Completer<List<PessoasNaSalaDeVoz>>().future;

    await cenario.observar(['w1']);

    expect(cenario.pessoas.de('v1'), isEmpty);
  });

  test('constelação sem canal de voz não pergunta nada à API', () async {
    cenario = Cenario();
    await cenario.observar(const []);

    expect(cenario.pedidos, isEmpty);
    expect(cenario.pessoas.de('v1'), isEmpty);
  });

  test('com a sala vazia a lista de membros nem é pedida', () async {
    cenario = Cenario(leitura: (canais) async => const []);
    await cenario.observar();

    expect(cenario.pedidosDeMembros, 0);
    expect(cenario.nomes('v1'), isEmpty);
  });

  test('com gente na sala a lista de membros é pedida uma vez só, depois da leitura das salas', () async {
    cenario = Cenario();
    await cenario.observar();

    expect(cenario.pedidosDeMembros, 1);
    expect(cenario.pedidos, hasLength(1));
  });

  test('quem entra pelo socket sem nome conhecido pede a lista e ganha o nome', () async {
    cenario = Cenario(leitura: (canais) async => const []);
    await cenario.observar();

    final lista = Completer<List<GrupoDeMembros>>();
    cenario.membros = () => lista.future;
    await cenario.avisar(aviso('v1', 'u3', entrou: true));
    final antes = cenario.notificacoes;
    lista.complete(await membrosDeTeste());
    await pumpEventQueue();

    expect(cenario.pedidosDeMembros, 1);
    expect(cenario.nomes('v1'), ['Caio']);
    expect(cenario.notificacoes, greaterThan(antes));
  });

  test('aviso que chega durante a leitura das salas não pede a lista à parte', () async {
    final leitura = Completer<List<PessoasNaSalaDeVoz>>();
    cenario = Cenario(leitura: (canais) => leitura.future);
    await cenario.observar();

    await cenario.avisar(aviso('v2', 'u1', entrou: true));
    expect(cenario.pedidosDeMembros, 0);

    leitura.complete(const []);
    await pumpEventQueue();
    expect(cenario.pedidosDeMembros, 1);
    expect(cenario.nomes('v2'), ['Zeca']);
  });

  test('depois de a lista de membros falhar, quem entra pede a lista de novo', () async {
    cenario = Cenario(leitura: (canais) async => const [], membros: () => Future.error(StateError('sem rede')));
    await cenario.observar();
    await cenario.avisar(aviso('v1', 'u1', entrou: true));
    expect(cenario.pedidosDeMembros, 1);
    expect(cenario.nomes('v1'), [null]);

    cenario.membros = membrosDeTeste;
    await cenario.avisar(aviso('v1', 'u2', entrou: true));

    expect(cenario.pedidosDeMembros, 2);
    expect(cenario.nomes('v1'), ['ana', 'Zeca']);
  });

  test('quem entra com nome já conhecido não pede a lista de novo', () async {
    cenario = Cenario();
    await cenario.observar();
    expect(cenario.pedidosDeMembros, 1);

    await cenario.avisar(aviso('v3', 'u3', entrou: true));

    expect(cenario.pedidosDeMembros, 1);
    expect(cenario.nomes('v3'), ['Caio']);
  });

  test('duas pessoas que entram enquanto a lista vem pedem uma lista só', () async {
    final lista = Completer<List<GrupoDeMembros>>();
    cenario = Cenario(leitura: (canais) async => const [], membros: () => lista.future);
    await cenario.observar();

    await cenario.avisar(aviso('v1', 'u1', entrou: true));
    await cenario.avisar(aviso('v1', 'u2', entrou: true));
    lista.complete(await membrosDeTeste());
    await pumpEventQueue();

    expect(cenario.pedidosDeMembros, 1);
    expect(cenario.nomes('v1'), ['ana', 'Zeca']);
  });

  test('se a lista de membros falha, as pessoas aparecem sem nome e nada estoura', () async {
    cenario = Cenario(membros: () => Future.error(StateError('sem rede')));
    await cenario.observar();

    expect(cenario.nomes('v1'), [null, null]);
    expect(cenario.nomes('v2'), [null]);
  });

  test('a lista de membros da constelação anterior que chega atrasada não dá nomes à nova', () async {
    final antiga = Completer<List<GrupoDeMembros>>();
    cenario = Cenario(membros: () => antiga.future);
    await cenario.observar(['v1']);

    cenario.membros = membrosDeTeste;
    await cenario.observar(['v1']);
    antiga.complete([
      GrupoDeMembros(titulo: 'Membros', membros: [membro('u2', 'Fantasma')]),
    ]);
    await pumpEventQueue();

    expect(cenario.nomes('v1'), ['ana', 'Zeca']);
  });
}
