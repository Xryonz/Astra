import 'package:astra_app/src/rust/api/voz.dart' show EstadoDaVoz, FaseDaVoz, ParticipanteDaVoz;
import 'package:astra_app/tela_inicial/quem_fala.dart';
import 'package:flutter_test/flutter_test.dart';

ParticipanteDaVoz participante(String id, {bool falando = false}) =>
    ParticipanteDaVoz(id: id, falando: falando, mudo: false, surdo: false);

EstadoDaVoz estado({
  FaseDaVoz fase = FaseDaVoz.naSala,
  String? canal = 'v1',
  List<ParticipanteDaVoz> participantes = const [],
  bool euFalando = false,
}) => EstadoDaVoz(
  fase: fase,
  canal: canal,
  participantes: participantes,
  euFalando: euFalando,
  mudo: false,
  surdo: false,
);

void main() {
  test('na sala, quem fala entra no conjunto e quem está calado fica de fora', () {
    final fala = quemFala(
      estado(participantes: [participante('u2', falando: true), participante('u3')]),
      meuId: 'u1',
    );

    expect(fala.canal, 'v1');
    expect(fala.ids, {'u2'});
  });

  test('quando eu falo, o meu id entra no conjunto', () {
    final fala = quemFala(estado(euFalando: true), meuId: 'u1');

    expect(fala.ids, {'u1'});
  });

  test('só a fase na sala mostra quem fala, nas outras ninguém', () {
    for (final fase in FaseDaVoz.values.where((fase) => fase != FaseDaVoz.naSala)) {
      final fala = quemFala(
        estado(fase: fase, participantes: [participante('u2', falando: true)], euFalando: true),
        meuId: 'u1',
      );

      expect(fala, QuemFala.ninguem, reason: '$fase');
    }
  });

  test('sem canal ninguém fala, mesmo na sala', () {
    final fala = quemFala(estado(canal: null, euFalando: true), meuId: 'u1');

    expect(fala, QuemFala.ninguem);
  });

  test('dois estados com os mesmos falantes são iguais, o que poupa a reconstrução da coluna', () {
    final a = quemFala(
      estado(participantes: [participante('u2', falando: true), participante('u3', falando: true)]),
      meuId: 'u1',
    );
    final b = quemFala(
      estado(participantes: [participante('u3', falando: true), participante('u2', falando: true)]),
      meuId: 'u1',
    );
    final outroCanal = quemFala(
      estado(canal: 'v2', participantes: [participante('u2', falando: true), participante('u3', falando: true)]),
      meuId: 'u1',
    );
    final outroConjunto = quemFala(estado(participantes: [participante('u2', falando: true)]), meuId: 'u1');

    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(outroCanal));
    expect(a, isNot(outroConjunto));
  });
}
