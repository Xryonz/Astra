import 'dart:async';

import 'package:astra_app/conversa.dart';
import 'package:astra_app/src/rust/api/anexos.dart' show Anexo;
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, TipoDeAviso;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_ui/astra_ui.dart' show CartaoDeMensagem, ProvedorDeImagens;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/imagens_de_teste.dart';
import 'apoio/textos_de_teste.dart';

const foto = Anexo(
  url: 'https://cdn.exemplo/foto.png',
  miniatura: 'https://cdn.exemplo/foto_t.webp',
  tipo: 'image/png',
  nome: 'foto.png',
  tamanho: 48213,
  largura: 640,
  altura: 480,
  figurinha: false,
);

const animado = Anexo(url: 'https://cdn.exemplo/g.gif', tipo: 'image/gif', nome: 'g.gif', figurinha: false);

const relatorio = Anexo(
  url: 'https://cdn.exemplo/r.pdf',
  tipo: 'application/pdf',
  nome: 'relatório.pdf',
  tamanho: 2621440,
  figurinha: false,
);

Mensagem recebida(String id, String texto, {List<Anexo> anexos = const []}) => Mensagem(
  id: id,
  autor: 'Ana',
  autorId: 'ana',
  conteudo: texto,
  criadaEm: DateTime.now().toUtc().toIso8601String(),
  editada: false,
  fixada: false,
  anexos: anexos,
);

MensagemAoVivo aviso(TipoDeAviso tipo, Mensagem mensagem) =>
    MensagemAoVivo(canal: 'c1', tipo: tipo, mensagem: mensagem);

Widget conversa(
  List<Mensagem> mensagens,
  ImagensDeTeste imagens, {
  Stream<MensagemAoVivo> aoVivo = const Stream.empty(),
}) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: const MediaQueryData(size: Size(400, 600)),
      child: ProvedorDeImagens(
        fabrica: imagens.fabrica,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            height: 600,
            child: ColunaDaConversa(
              canal: 'c1',
              nome: 'geral',
              mensagens: Future.value(PaginaDeMensagens(mensagens: mensagens)),
              anteriores: (_) => throw StateError('pediu mensagens anteriores'),
              aoVivo: aoVivo,
              tentarDeNovo: () {},
              enviar: (_, _) => throw StateError('enviou'),
              meuId: 'eu',
              apagar: (_) => throw StateError('apagou'),
              rascunho: '',
              guardarRascunho: (_) {},
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  group('anexos na conversa', () {
    testWidgets('a mensagem do histórico mostra o texto e a imagem sob ele, na proporção de 4 por 3', (tester) async {
      final imagens = await prepararImagens(tester);
      await tester.pumpWidget(
        conversa([
          recebida('m1', 'olha isso', anexos: [foto]),
        ], imagens),
      );
      await tester.pump();

      expect(find.text('olha isso'), findsOneWidget);
      final caixa = tester.getSize(find.byType(ClipRRect));
      expect(caixa.width / caixa.height, closeTo(4 / 3, 0.001));
      expect(caixa.width, lessThanOrEqualTo(320));
      expect(tester.getRect(find.byType(ClipRRect)).top, greaterThan(tester.getRect(find.text('olha isso')).bottom));
    });

    testWidgets('a conversa pede a miniatura, não o original', (tester) async {
      final imagens = await prepararImagens(tester);
      await tester.pumpWidget(
        conversa([
          recebida('m1', 'olha isso', anexos: [foto]),
        ], imagens),
      );
      await tester.pump();

      expect(imagens.pedidos, ['https://cdn.exemplo/foto_t.webp']);
    });

    testWidgets('mensagem só com imagem mostra a imagem, sem linha de texto vazia', (tester) async {
      final imagens = await prepararImagens(tester);
      await tester.pumpWidget(
        conversa([
          recebida('m1', '', anexos: [foto]),
        ], imagens),
      );
      await tester.pump();

      expect(find.byType(ClipRRect), findsOneWidget);
      expect(find.descendant(of: find.byType(CartaoDeMensagem), matching: find.text('')), findsNothing);
    });

    testWidgets('imagem que chega ao vivo aparece na conversa', (tester) async {
      final imagens = await prepararImagens(tester);
      final chegadas = StreamController<MensagemAoVivo>();
      addTearDown(chegadas.close);
      await tester.pumpWidget(conversa([recebida('m1', 'oi')], imagens, aoVivo: chegadas.stream));
      await tester.pump();
      expect(find.byType(ClipRRect), findsNothing);

      chegadas.add(aviso(TipoDeAviso.nova, recebida('m2', 'veja', anexos: [foto])));
      await tester.pumpAndSettle();

      expect(find.text('veja'), findsOneWidget);
      expect(find.byType(ClipRRect), findsOneWidget);
    });

    testWidgets('editar o texto de uma mensagem com imagem não tira a imagem', (tester) async {
      final imagens = await prepararImagens(tester);
      final chegadas = StreamController<MensagemAoVivo>();
      addTearDown(chegadas.close);
      await tester.pumpWidget(
        conversa(
          [
            recebida('m1', 'antes', anexos: [foto]),
          ],
          imagens,
          aoVivo: chegadas.stream,
        ),
      );
      await tester.pump();

      chegadas.add(aviso(TipoDeAviso.editada, recebida('m1', 'depois')));
      await tester.pumpAndSettle();

      expect(find.text('depois'), findsOneWidget);
      expect(find.byType(ClipRRect), findsOneWidget);
    });

    testWidgets('o GIF começa parado, anima ao clicar e para ao clicar de novo', (tester) async {
      final imagens = await prepararImagens(tester);
      await tester.pumpWidget(
        conversa([
          recebida('m1', 'olha', anexos: [animado]),
        ], imagens),
      );
      await tester.pump();
      expect(find.text('GIF'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(imagens.pedidos, ['https://cdn.exemplo/g.gif']);

      await tester.tap(find.byType(RawImage));
      await tester.pump();
      expect(find.text('GIF'), findsNothing);
      expect(find.byType(Image), findsOneWidget);

      await tester.tap(find.byType(Image));
      await tester.pump();
      expect(find.text('GIF'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('arquivo aparece com o nome e o tamanho', (tester) async {
      final imagens = await prepararImagens(tester);
      await tester.pumpWidget(
        conversa([
          recebida('m1', 'segue', anexos: [relatorio]),
        ], imagens),
      );
      await tester.pump();

      expect(find.text('relatório.pdf'), findsOneWidget);
      expect(find.text('2,5 MB'), findsOneWidget);
      expect(find.byType(ClipRRect), findsNothing);
    });

    testWidgets('o leitor de tela lê o texto e os anexos numa fala só', (tester) async {
      final semantica = tester.ensureSemantics();
      final imagens = await prepararImagens(tester);
      await tester.pumpWidget(
        conversa([
          recebida('m1', 'segue', anexos: [foto, relatorio]),
        ], imagens),
      );
      await tester.pump();

      expect(
        tester.getSemantics(find.byType(CartaoDeMensagem)).label,
        contains('Ana'),
      );
      expect(
        find.bySemanticsLabel(RegExp(r': segue\. Imagem foto\.png\. Arquivo relatório\.pdf, 2,5 MB$')),
        findsOneWidget,
      );
      semantica.dispose();
    });
  });
}
