import 'package:astra_app/src/rust/api/voz.dart' show EstadoDaVoz, FaseDaVoz;
import 'package:flutter/foundation.dart' show setEquals;

class QuemFala {
  const QuemFala({required this.canal, required this.ids});

  static const ninguem = QuemFala(canal: null, ids: {});

  final String? canal;
  final Set<String> ids;

  @override
  bool operator ==(Object other) => other is QuemFala && other.canal == canal && setEquals(other.ids, ids);

  @override
  int get hashCode => Object.hash(canal, Object.hashAllUnordered(ids));
}

QuemFala quemFala(EstadoDaVoz estado, {required String meuId}) {
  final canal = estado.canal;
  if (estado.fase != FaseDaVoz.naSala || canal == null) return QuemFala.ninguem;
  return QuemFala(
    canal: canal,
    ids: {
      for (final participante in estado.participantes)
        if (participante.falando) participante.id,
      if (estado.euFalando) meuId,
    },
  );
}
