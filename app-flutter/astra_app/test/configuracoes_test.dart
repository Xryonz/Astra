import 'dart:async';

import 'package:astra_app/configuracoes/painel_de_configuracoes.dart';
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart' show Botao, ItemDaBarra, ItemDeLista, LinhaDeConfiguracao, PainelDeAbas;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';
import 'tela_inicial_test.dart' show orbita, semConta, tela, tiles;

const conferida = DadosDaConta(
  usuario: 'ana',
  email: 'ana@exemplo.test',
  emailVerificado: true,
  criadoEm: '2026-03-15T12:00:00.000Z',
);

const naoConferida = DadosDaConta(
  usuario: 'ana',
  email: 'ana@exemplo.test',
  emailVerificado: false,
  criadoEm: '2026-03-15T12:00:00.000Z',
);

Widget painel({
  Future<DadosDaConta> Function()? obterConta,
  String versao = '0.1.0',
  VoidCallback? aoFechar,
}) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: const MediaQueryData(size: Size(1000, 700), disableAnimations: true),
      child: Shortcuts(
        shortcuts: WidgetsApp.defaultShortcuts,
        child: Actions(
          actions: WidgetsApp.defaultActions,
          child: PainelDeConfiguracoes(
            obterConta: obterConta ?? () async => conferida,
            versao: () => versao,
            aoFechar: aoFechar ?? () {},
          ),
        ),
      ),
    ),
  ),
);

Finder get aba => find.byType(ItemDeLista);

Finder get itemDeConfiguracoes =>
    find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == textosPt.configuracoesTitulo);

void main() {
  setUpAll(prepararDatas);

  group('painel', () {
    testWidgets('abre na aba Conta com usuário, e-mail, verificação e mês de entrada', (tester) async {
      await tester.pumpWidget(painel());
      await tester.pump();

      expect(find.text('@ana'), findsOneWidget);
      expect(find.text('ana@exemplo.test'), findsOneWidget);
      expect(find.text(textosPt.configuracoesContaConferido), findsOneWidget);
      expect(find.text('março de 2026'), findsOneWidget);
      expect(find.byType(LinhaDeConfiguracao), findsNWidgets(4));
    });

    testWidgets('e-mail sem conferência diz isso', (tester) async {
      await tester.pumpWidget(painel(obterConta: () async => naoConferida));
      await tester.pump();

      expect(find.text(textosPt.configuracoesContaNaoConferido), findsOneWidget);
      expect(find.text(textosPt.configuracoesContaConferido), findsNothing);
    });

    testWidgets('data de criação ilegível some da conta em vez de mostrar lixo', (tester) async {
      const estranha = DadosDaConta(usuario: 'ana', email: 'a@e.test', emailVerificado: true, criadoEm: 'ontem');
      await tester.pumpWidget(painel(obterConta: () async => estranha));
      await tester.pump();

      expect(find.byType(LinhaDeConfiguracao), findsNWidgets(3));
      expect(find.text(textosPt.configuracoesContaDesde), findsNothing);
    });

    testWidgets('enquanto a conta carrega mostra o aviso de carregamento', (tester) async {
      final resposta = Completer<DadosDaConta>();
      await tester.pumpWidget(painel(obterConta: () => resposta.future));
      await tester.pump();

      expect(find.text(textosPt.configuracoesContaCarregando), findsOneWidget);
      expect(find.byType(LinhaDeConfiguracao), findsNothing);
      resposta.complete(conferida);
      await tester.pump();
      await tester.pump();
      expect(find.text(textosPt.configuracoesContaCarregando), findsNothing);
    });

    testWidgets('falha ao carregar oferece tentar de novo e a segunda tentativa mostra a conta', (tester) async {
      var pedidos = 0;
      await tester.pumpWidget(
        painel(
          obterConta: () async {
            pedidos++;
            if (pedidos == 1) throw ErroDeAcesso.semConexao;
            return conferida;
          },
        ),
      );
      await tester.pump();
      expect(find.text(textosPt.falhaTentarDeNovo), findsOneWidget);
      expect(find.byType(LinhaDeConfiguracao), findsNothing);

      await tester.tap(find.widgetWithText(Botao, textosPt.falhaTentarDeNovo));
      await tester.pump();
      await tester.pump();

      expect(pedidos, 2);
      expect(find.text('@ana'), findsOneWidget);
    });

    testWidgets('a conta é pedida uma vez só, mesmo indo à aba Sobre e voltando', (tester) async {
      var pedidos = 0;
      await tester.pumpWidget(
        painel(
          obterConta: () async {
            pedidos++;
            return conferida;
          },
        ),
      );
      await tester.pump();

      await tester.tap(aba.at(1));
      await tester.pump();
      await tester.tap(aba.at(0));
      await tester.pump();
      await tester.pump();

      expect(pedidos, 1);
      expect(find.text('@ana'), findsOneWidget);
    });

    testWidgets('a aba Sobre mostra a versão do aplicativo', (tester) async {
      await tester.pumpWidget(painel(versao: '1.2.3'));
      await tester.pump();

      await tester.tap(aba.at(1));
      await tester.pump();

      expect(find.text(textosPt.configuracoesSobreVersao), findsOneWidget);
      expect(find.text('1.2.3'), findsOneWidget);
      expect(find.text('@ana'), findsNothing);
    });

    testWidgets('Esc fecha o painel', (tester) async {
      var fechou = 0;
      await tester.pumpWidget(painel(aoFechar: () => fechou++));
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);

      expect(fechou, 1);
    });
  });

  group('pela tela inicial', () {
    Future<void> abrirTela(
      WidgetTester tester, {
      Future<DadosDaConta> Function() conta = semConta,
      VoidCallback? sair,
    }) async {
      await tester.pumpWidget(tela(listar: () async => [orbita], obterConta: conta, sair: sair));
      await tester.pumpAndSettle();
    }

    testWidgets('o item Configurações fica no rodapé da barra, acima do usuário e do Sair', (tester) async {
      await abrirTela(tester);

      final configuracoes = tester.getRect(itemDeConfiguracoes);
      final usuario = tester.getRect(
        find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo.startsWith('Conectado como')),
      );
      final sair = tester.getRect(find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == 'Sair'));

      expect(configuracoes.bottom, lessThanOrEqualTo(usuario.top));
      expect(usuario.bottom, lessThanOrEqualTo(sair.top));
      expect(configuracoes.left, usuario.left);
    });

    testWidgets('a conta só é pedida quando o painel abre', (tester) async {
      var pedidos = 0;
      await abrirTela(
        tester,
        conta: () async {
          pedidos++;
          return conferida;
        },
      );
      expect(pedidos, 0);
      expect(find.byType(PainelDeAbas), findsNothing);

      await tester.tap(itemDeConfiguracoes);
      await tester.pumpAndSettle();

      expect(pedidos, 1);
      expect(find.byType(PainelDeAbas), findsOneWidget);
      expect(find.text('@ana'), findsOneWidget);
    });

    testWidgets('Esc fecha o painel e a barra de constelações continua lá', (tester) async {
      await abrirTela(tester, conta: () async => conferida);
      await tester.tap(itemDeConfiguracoes);
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(PainelDeAbas), findsNothing);
      expect(tiles, findsWidgets);
      expect(find.text('# geral'), findsOneWidget);
    });

    testWidgets('abrir de novo depois de fechar pede a conta de novo', (tester) async {
      var pedidos = 0;
      await abrirTela(
        tester,
        conta: () async {
          pedidos++;
          return conferida;
        },
      );

      for (var vez = 0; vez < 2; vez++) {
        await tester.tap(itemDeConfiguracoes);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }

      expect(pedidos, 2);
    });

    testWidgets('com o painel aberto, tocar sobre o Sair da barra não sai da conta', (tester) async {
      var saiu = 0;
      await abrirTela(tester, conta: () async => conferida, sair: () => saiu++);
      await tester.tap(itemDeConfiguracoes);
      await tester.pumpAndSettle();
      final sair = tester.getCenter(find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == 'Sair'));

      await tester.tapAt(sair);
      await tester.pumpAndSettle();

      expect(saiu, 0);
    });
  });
}
