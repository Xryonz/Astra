import 'package:astra_app/src/rust/api/voz.dart' show EstadoDaVoz, FaseDaVoz, ParticipanteDaVoz;
import 'package:flutter/foundation.dart' show setEquals;

class NaChamada {
  const NaChamada({required this.canal, required this.falando, required this.mudos, required this.surdos});

  static const ninguem = NaChamada(canal: null, falando: {}, mudos: {}, surdos: {});

  final String? canal;
  final Set<String> falando;
  final Set<String> mudos;
  final Set<String> surdos;

  @override
  bool operator ==(Object other) =>
      other is NaChamada &&
      other.canal == canal &&
      setEquals(other.falando, falando) &&
      setEquals(other.mudos, mudos) &&
      setEquals(other.surdos, surdos);

  @override
  int get hashCode => Object.hash(
    canal,
    Object.hashAllUnordered(falando),
    Object.hashAllUnordered(mudos),
    Object.hashAllUnordered(surdos),
  );
}

NaChamada naChamada(EstadoDaVoz estado, {required String meuId}) {
  final canal = estado.canal;
  if (estado.fase != FaseDaVoz.naSala || canal == null) return NaChamada.ninguem;
  Set<String> dos(bool Function(ParticipanteDaVoz) tem, {required bool eu}) => {
    for (final participante in estado.participantes)
      if (tem(participante)) participante.id,
    if (eu) meuId,
  };
  return NaChamada(
    canal: canal,
    falando: dos((participante) => participante.falando, eu: estado.euFalando),
    mudos: dos((participante) => participante.mudo, eu: estado.mudo),
    surdos: dos((participante) => participante.surdo, eu: estado.surdo),
  );
}
