import 'package:astra_app/src/rust/api/voz.dart' show EstadoDaVoz, FaseDaVoz, ParticipanteDaVoz;
import 'package:astra_app/tela_inicial/na_chamada.dart';
import 'package:flutter_test/flutter_test.dart';

ParticipanteDaVoz participante(String id, {bool falando = false, bool mudo = false, bool surdo = false}) =>
    ParticipanteDaVoz(id: id, falando: falando, mudo: mudo, surdo: surdo);

EstadoDaVoz estado({
  FaseDaVoz fase = FaseDaVoz.naSala,
  String? canal = 'v1',
  List<ParticipanteDaVoz> participantes = const [],
  bool euFalando = false,
  bool mudo = false,
  bool surdo = false,
}) => EstadoDaVoz(
  fase: fase,
  canal: canal,
  participantes: participantes,
  euFalando: euFalando,
  mudo: mudo,
  surdo: surdo,
);

void main() {
  test('na sala, cada conjunto reúne só quem está naquele estado', () {
    final chamada = naChamada(
      estado(
        participantes: [
          participante('u2', falando: true),
          participante('u3', mudo: true),
          participante('u4', surdo: true),
          participante('u5', mudo: true, surdo: true),
          participante('u6'),
        ],
      ),
      meuId: 'u1',
    );

    expect(chamada.canal, 'v1');
    expect(chamada.falando, {'u2'});
    expect(chamada.mudos, {'u3', 'u5'});
    expect(chamada.surdos, {'u4', 'u5'});
  });

  test('o meu id entra em cada conjunto conforme o meu próprio estado', () {
    expect(naChamada(estado(euFalando: true), meuId: 'u1').falando, {'u1'});
    expect(naChamada(estado(mudo: true), meuId: 'u1').mudos, {'u1'});
    expect(naChamada(estado(surdo: true), meuId: 'u1').surdos, {'u1'});

    final aberto = naChamada(estado(), meuId: 'u1');
    expect([aberto.falando, aberto.mudos, aberto.surdos], everyElement(isEmpty));
  });

  test('só a fase na sala mostra a chamada, nas outras ninguém', () {
    for (final fase in FaseDaVoz.values.where((fase) => fase != FaseDaVoz.naSala)) {
      final chamada = naChamada(
        estado(
          fase: fase,
          participantes: [participante('u2', falando: true, mudo: true, surdo: true)],
          euFalando: true,
          mudo: true,
          surdo: true,
        ),
        meuId: 'u1',
      );

      expect(chamada, NaChamada.ninguem, reason: '$fase');
    }
  });

  test('sem canal ninguém está na chamada, mesmo na sala', () {
    final chamada = naChamada(estado(canal: null, euFalando: true, mudo: true), meuId: 'u1');

    expect(chamada, NaChamada.ninguem);
  });

  test('estados iguais são iguais e qualquer diferença torna diferentes, o que poupa a reconstrução da coluna', () {
    NaChamada de(EstadoDaVoz estado) => naChamada(estado, meuId: 'u1');
    final base = de(estado(participantes: [participante('u2', falando: true), participante('u3', falando: true)]));
    final embaralhado = de(
      estado(participantes: [participante('u3', falando: true), participante('u2', falando: true)]),
    );

    expect(base, embaralhado);
    expect(base.hashCode, embaralhado.hashCode);
    expect(
      base,
      isNot(
        de(estado(canal: 'v2', participantes: [participante('u2', falando: true), participante('u3', falando: true)])),
      ),
    );
    expect(base, isNot(de(estado(participantes: [participante('u2', falando: true)]))));
    expect(
      base,
      isNot(
        de(estado(participantes: [participante('u2', falando: true), participante('u3', falando: true, mudo: true)])),
      ),
    );
    expect(
      base,
      isNot(
        de(estado(participantes: [participante('u2', falando: true), participante('u3', falando: true, surdo: true)])),
      ),
    );
  });
}
