import 'package:astra_app/conversa/linhas_do_dia.dart' show porHora;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;

({List<Mensagem> principal, List<Mensagem> aoFim}) mensagensVisiveis({
  required List<Mensagem> anteriores,
  required List<Mensagem> carregadas,
  required List<Mensagem> novas,
  required List<Mensagem> pendentes,
  required Set<String> apagadas,
  required Map<String, String> editadas,
}) {
  final vistas = <String>{};
  bool visivel(Mensagem m) => !apagadas.contains(m.id) && vistas.add(m.id);
  Mensagem ajustada(Mensagem m) => switch (editadas[m.id]) {
    final texto? => Mensagem(
      id: m.id,
      autor: m.autor,
      autorId: m.autorId,
      conteudo: texto,
      criadaEm: m.criadaEm,
      editada: true,
      fixada: m.fixada,
      respondeA: m.respondeA,
      anexos: m.anexos,
    ),
    null => m,
  };
  return (
    principal: [...anteriores, ...carregadas, ...porHora(novas)].where(visivel).map(ajustada).toList(),
    aoFim: porHora(pendentes).where(visivel).map(ajustada).toList(),
  );
}
