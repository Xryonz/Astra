import 'package:astra_app/perfil.dart';
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros, Membro;
import 'package:astra_app/src/rust/api/perfil.dart' show EstadoDePresenca, PerfilDaPessoa;
import 'package:astra_app/tela_inicial/coluna_de_membros.dart';
import 'package:astra_ui/astra_ui.dart' show AvatarDeInicial, ProvedorDeImagens;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/imagens_de_teste.dart';
import 'apoio/textos_de_teste.dart';

const enderecoDaFoto = 'https://astra.exemplo/uploads/ana.webp';

PerfilDaPessoa perfilCom({String? avatar}) => PerfilDaPessoa(
  nome: 'Ana Souza',
  usuario: 'ana',
  avatar: avatar,
  estado: EstadoDePresenca.online,
  criadoEm: '2026-03-15T12:00:00.000Z',
  amigosEmComum: 0,
  constelacoesEmComum: 0,
);

Widget cenario(ImagensDeTeste imagens, Widget filho) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: ProvedorDeImagens(
      fabrica: imagens.fabrica,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(400, 600)),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 280, child: filho),
        ),
      ),
    ),
  ),
);

Widget colunaDeMembros(ImagensDeTeste imagens, List<Membro> membros) => cenario(
  imagens,
  ColunaDeMembros(
    carregar: () async => [GrupoDeMembros(titulo: 'Membros', membros: membros)],
    carregarPerfil: (pessoa) async => perfilCom(),
    presencas: const Stream.empty(),
    aplicarPresenca: ({required grupos, required pessoa, required online}) => grupos,
    meuId: 'u0',
    aoSussurrar: (pessoa) async {},
  ),
);

Finder get fotosNaTela => find.descendant(of: find.byType(AvatarDeInicial), matching: find.byType(RawImage));

Finder get fotosAnimadas => find.descendant(of: find.byType(AvatarDeInicial), matching: find.byType(Image));

void main() {
  setUpAll(prepararDatas);

  group('foto na lista de membros', () {
    testWidgets('quem tem foto mostra a foto no lugar da inicial', (tester) async {
      final imagens = await prepararImagens(tester);

      await tester.pumpWidget(
        colunaDeMembros(imagens, const [
          Membro(id: 'u2', nome: 'Ana', online: true, cargos: [], avatar: enderecoDaFoto),
        ]),
      );
      await tester.pump();
      await tester.pump();

      expect(imagens.pedidos, contains(enderecoDaFoto));
      expect(fotosNaTela, findsOneWidget);
      expect(find.text('A'), findsNothing);
    });

    testWidgets('quem não tem foto continua com a inicial e nada é pedido', (tester) async {
      final imagens = await prepararImagens(tester);

      await tester.pumpWidget(
        colunaDeMembros(imagens, const [Membro(id: 'u2', nome: 'Ana', online: true, cargos: [])]),
      );
      await tester.pump();
      await tester.pump();

      expect(imagens.pedidos, isEmpty);
      expect(fotosNaTela, findsNothing);
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('na lista a foto fica parada: só o primeiro quadro, sem a imagem animada', (tester) async {
      final imagens = await prepararImagens(tester);

      await tester.pumpWidget(
        colunaDeMembros(imagens, const [
          Membro(id: 'u2', nome: 'Ana', online: true, cargos: [], avatar: enderecoDaFoto),
        ]),
      );
      await tester.pump();
      await tester.pump();

      expect(fotosAnimadas, findsNothing);
    });
  });

  group('foto no cartão de perfil', () {
    Future<void> abrir(WidgetTester tester, ImagensDeTeste imagens, PerfilDaPessoa perfil) async {
      await tester.pumpWidget(
        cenario(
          imagens,
          PerfilDoMembro(
            membro: const Membro(id: 'u2', nome: 'Ana', online: true, cargos: []),
            carregar: () async => perfil,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('quem tem foto mostra a foto no avatar grande', (tester) async {
      final imagens = await prepararImagens(tester);

      await abrir(tester, imagens, perfilCom(avatar: enderecoDaFoto));

      expect(imagens.pedidos, contains(enderecoDaFoto));
      expect(fotosNaTela, findsOneWidget);
      expect(find.text('A'), findsNothing);
    });

    testWidgets('no cartão a foto é a animada', (tester) async {
      final imagens = await prepararImagens(tester);

      await abrir(tester, imagens, perfilCom(avatar: enderecoDaFoto));

      expect(fotosAnimadas, findsOneWidget);
    });

    testWidgets('sem foto o avatar grande mantém a inicial', (tester) async {
      final imagens = await prepararImagens(tester);

      await abrir(tester, imagens, perfilCom());

      expect(imagens.pedidos, isEmpty);
      expect(fotosNaTela, findsNothing);
      expect(find.text('A'), findsOneWidget);
    });
  });
}
