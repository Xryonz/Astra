import 'package:astra_app/conversa/mensagens_visiveis.dart';
import 'package:astra_app/src/rust/api/anexos.dart' show Anexo;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, Referencia;
import 'package:flutter_test/flutter_test.dart';

Mensagem msg(
  String id,
  String hora, {
  String conteudo = 'texto',
  Referencia? respondeA,
  List<Anexo> anexos = const [],
}) => Mensagem(
  id: id,
  autor: 'Ana',
  autorId: 'ana',
  conteudo: conteudo,
  criadaEm: '2026-12-14T$hora:00.000Z',
  editada: false,
  fixada: false,
  respondeA: respondeA,
  anexos: anexos,
);

({List<Mensagem> principal, List<Mensagem> aoFim}) visiveis({
  List<Mensagem> anteriores = const [],
  List<Mensagem> carregadas = const [],
  List<Mensagem> novas = const [],
  List<Mensagem> pendentes = const [],
  Set<String> apagadas = const {},
  Map<String, String> editadas = const {},
}) => mensagensVisiveis(
  anteriores: anteriores,
  carregadas: carregadas,
  novas: novas,
  pendentes: pendentes,
  apagadas: apagadas,
  editadas: editadas,
);

List<String> ids(List<Mensagem> mensagens) => [for (final m in mensagens) m.id];

void main() {
  group('mensagensVisiveis', () {
    test('a principal junta anteriores, carregadas e novas, com as novas por hora', () {
      final resultado = visiveis(
        anteriores: [msg('a1', '08:00')],
        carregadas: [msg('c1', '09:00')],
        novas: [msg('n2', '11:00'), msg('n1', '10:00')],
      );

      expect(ids(resultado.principal), ['a1', 'c1', 'n1', 'n2']);
    });

    test('as pendentes ficam à parte, por hora', () {
      final resultado = visiveis(carregadas: [msg('c1', '09:00')], pendentes: [msg('p2', '11:00'), msg('p1', '10:00')]);

      expect(ids(resultado.principal), ['c1']);
      expect(ids(resultado.aoFim), ['p1', 'p2']);
    });

    test('apagada some da principal e do fim', () {
      final resultado = visiveis(
        carregadas: [msg('c1', '09:00'), msg('c2', '09:30')],
        pendentes: [msg('p1', '10:00')],
        apagadas: {'c2', 'p1'},
      );

      expect(ids(resultado.principal), ['c1']);
      expect(resultado.aoFim, isEmpty);
    });

    test('o mesmo id aparece uma vez, e a principal tem a vez sobre o fim', () {
      final resultado = visiveis(
        anteriores: [msg('x', '08:00')],
        carregadas: [msg('x', '08:00'), msg('c1', '09:00')],
        pendentes: [msg('c1', '09:00'), msg('p1', '10:00')],
      );

      expect(ids(resultado.principal), ['x', 'c1']);
      expect(ids(resultado.aoFim), ['p1']);
    });

    test('mensagem editada troca o texto e acende a marca, guardando autor, hora e a resposta', () {
      const original = Referencia(id: 'o', autor: 'Bia', resumo: 'bom dia');
      final resultado = visiveis(
        carregadas: [msg('c1', '09:00', conteudo: 'antes', respondeA: original)],
        editadas: {'c1': 'depois'},
      );

      final editada = resultado.principal.single;
      expect(editada.conteudo, 'depois');
      expect(editada.editada, isTrue);
      expect((editada.autor, editada.autorId, editada.criadaEm), ('Ana', 'ana', '2026-12-14T09:00:00.000Z'));
      expect(editada.respondeA, original);
    });

    test('mensagem editada guarda os anexos que tinha', () {
      const imagem = Anexo(url: 'https://cdn.exemplo/a.png', tipo: 'image/png', nome: 'a.png', figurinha: false);
      final resultado = visiveis(
        carregadas: [
          msg('c1', '09:00', anexos: [imagem]),
        ],
        editadas: {'c1': 'depois'},
      );

      expect(resultado.principal.single.anexos, [imagem]);
    });

    test('mensagem sem edição sai como veio', () {
      final inteira = msg('c1', '09:00');

      expect(identical(visiveis(carregadas: [inteira]).principal.single, inteira), isTrue);
    });
  });
}
