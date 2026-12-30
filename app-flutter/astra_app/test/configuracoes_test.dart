import 'dart:async';

import 'package:astra_app/api_do_seletor.dart' show EmojisDoSeletor;
import 'package:astra_app/configuracoes/painel_de_configuracoes.dart';
import 'package:astra_app/edicao_do_perfil.dart';
import 'package:astra_app/preferencias.dart';
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_app/src/rust/api/preferencias.dart' show Densidade, Preferencias, TamanhoDaFonte;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/src/rust/api/voz.dart' show AparelhosDeVoz, FalhaDosAparelhos;
import 'package:astra_ui/astra_ui.dart'
    show Botao, ItemDaBarra, ItemDeLista, LinhaDeChave, LinhaDeConfiguracao, LinhaDeOpcoes, PainelDeAbas;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';
import 'tela_inicial_test.dart'
    show orbita, semAviso, semConta, semEdicaoDoPerfil, semGravar, semPreferencias, tela, tiles;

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

const aparelhos = AparelhosDeVoz(saidas: ['Caixa', 'Fone'], entradas: ['Microfone do fone']);

Widget painel({
  Future<DadosDaConta> Function()? obterConta,
  EdicaoDoPerfil edicaoDoPerfil = semEdicaoDoPerfil,
  EmojisDoSeletor? emojis,
  VoidCallback aoSalvarPerfil = semAviso,
  String versao = '0.1.0',
  ValueNotifier<Preferencias>? preferencias,
  ValueChanged<Preferencias> aoMudarPreferencias = semGravar,
  Future<AparelhosDeVoz> Function()? listarAparelhos,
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
          child: Overlay.wrap(
            child: PainelDeConfiguracoes(
              obterConta: obterConta ?? () async => conferida,
              edicaoDoPerfil: edicaoDoPerfil,
              emojis: emojis,
              aoSalvarPerfil: aoSalvarPerfil,
              versao: () => versao,
              preferencias: preferencias ?? semPreferencias,
              aoMudarPreferencias: aoMudarPreferencias,
              listarAparelhos: listarAparelhos ?? () async => aparelhos,
              aoFechar: aoFechar ?? () {},
            ),
          ),
        ),
      ),
    ),
  ),
);

Future<void> abrirConta(WidgetTester tester) async {
  await tester.tap(aba.at(1));
  await tester.pump();
  await tester.pump();
}

Finder get aba => find.descendant(of: find.byType(PainelDeAbas), matching: find.byType(ItemDeLista));

Finder get itemDeConfiguracoes =>
    find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == textosPt.configuracoesTitulo);

Finder get chaveDoMovimento => find.widgetWithText(LinhaDeChave, textosPt.configuracoesAcessibilidadeReduzirMovimento);

Finder get chaveDoContraste => find.widgetWithText(LinhaDeChave, textosPt.configuracoesAcessibilidadeAltoContraste);

void main() {
  setUpAll(prepararDatas);

  group('painel', () {
    testWidgets('a aba Conta mostra usuário, e-mail, verificação e mês de entrada', (tester) async {
      await tester.pumpWidget(painel());
      await abrirConta(tester);

      expect(find.text('@ana'), findsOneWidget);
      expect(find.text('ana@exemplo.test'), findsOneWidget);
      expect(find.text(textosPt.configuracoesContaConferido), findsOneWidget);
      expect(find.text('março de 2026'), findsOneWidget);
      expect(find.byType(LinhaDeConfiguracao), findsNWidgets(4));
    });

    testWidgets('e-mail sem conferência diz isso', (tester) async {
      await tester.pumpWidget(painel(obterConta: () async => naoConferida));
      await abrirConta(tester);

      expect(find.text(textosPt.configuracoesContaNaoConferido), findsOneWidget);
      expect(find.text(textosPt.configuracoesContaConferido), findsNothing);
    });

    testWidgets('data de criação ilegível some da conta em vez de mostrar lixo', (tester) async {
      const estranha = DadosDaConta(usuario: 'ana', email: 'a@e.test', emailVerificado: true, criadoEm: 'ontem');
      await tester.pumpWidget(painel(obterConta: () async => estranha));
      await abrirConta(tester);

      expect(find.byType(LinhaDeConfiguracao), findsNWidgets(3));
      expect(find.text(textosPt.configuracoesContaDesde), findsNothing);
    });

    testWidgets('enquanto a conta carrega mostra o aviso de carregamento', (tester) async {
      final resposta = Completer<DadosDaConta>();
      await tester.pumpWidget(painel(obterConta: () => resposta.future));
      await abrirConta(tester);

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
      await abrirConta(tester);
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

      await tester.tap(aba.at(5));
      await tester.pump();
      await tester.tap(aba.at(1));
      await tester.pump();
      await tester.pump();

      expect(pedidos, 1);
      expect(find.text('@ana'), findsOneWidget);
    });

    testWidgets('a aba Sobre mostra a versão do aplicativo', (tester) async {
      await tester.pumpWidget(painel(versao: '1.2.3'));
      await tester.pump();

      await tester.tap(aba.at(5));
      await tester.pump();

      expect(find.text(textosPt.configuracoesSobreVersao), findsOneWidget);
      expect(find.text('1.2.3'), findsOneWidget);
      expect(find.text('@ana'), findsNothing);
    });

    testWidgets('a aba Voz lista os aparelhos e o toque pede a gravação pelo nome', (tester) async {
      final pedidas = <Preferencias>[];
      await tester.pumpWidget(painel(aoMudarPreferencias: pedidas.add));
      await tester.tap(find.text(textosPt.configuracoesAbaVoz));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Fone'));
      await tester.pump();

      expect(pedidas.single.saidaDeVoz, 'Fone');
      expect(pedidas.single.entradaDeVoz, '');
    });

    testWidgets('aparelho escolhido que sumiu aparece como indisponível, sem ser apagado', (tester) async {
      final guardadas = ValueNotifier(preferenciasPadrao.com(entradaDeVoz: 'Webcam'));
      await tester.pumpWidget(painel(preferencias: guardadas));
      await tester.tap(find.text(textosPt.configuracoesAbaVoz));
      await tester.pumpAndSettle();

      expect(find.text(textosPt.configuracoesVozIndisponivel('Webcam')), findsOneWidget);
      expect(guardadas.value.entradaDeVoz, 'Webcam');
    });

    testWidgets('sem motor de voz a aba diz que a voz não está disponível', (tester) async {
      await tester.pumpWidget(painel(listarAparelhos: () async => throw FalhaDosAparelhos.semMotor));
      await tester.tap(find.text(textosPt.configuracoesAbaVoz));
      await tester.pumpAndSettle();

      expect(find.text(textosPt.configuracoesVozSemMotor), findsOneWidget);
    });

    testWidgets('as abas são Perfil, Conta, Aparência, Acessibilidade, Voz e Sobre, nessa ordem', (tester) async {
      await tester.pumpWidget(painel());
      await tester.pump();

      final nomes = [
        for (final item in tester.widgetList<ItemDeLista>(aba))
          tester.widget<Text>(find.descendant(of: find.byWidget(item), matching: find.byType(Text))).data,
      ];

      expect(nomes, [
        textosPt.configuracoesAbaPerfil,
        textosPt.configuracoesAbaConta,
        textosPt.configuracoesAbaAparencia,
        textosPt.configuracoesAbaAcessibilidade,
        textosPt.configuracoesAbaVoz,
        textosPt.configuracoesAbaSobre,
      ]);
    });

    testWidgets('a aba Acessibilidade mostra Reduzir movimento desligado por padrão', (tester) async {
      await tester.pumpWidget(painel());
      await tester.pump();

      await tester.tap(aba.at(3));
      await tester.pump();

      expect(find.text(textosPt.configuracoesAcessibilidadeReduzirMovimento), findsOneWidget);
      expect(find.text(textosPt.configuracoesAcessibilidadeReduzirMovimentoDescricao), findsOneWidget);
      expect(tester.widget<LinhaDeChave>(chaveDoMovimento).ligada, isFalse);
      expect(find.text('@ana'), findsNothing);
    });

    testWidgets('com a preferência ligada a chave aparece ligada', (tester) async {
      await tester.pumpWidget(painel(preferencias: ValueNotifier(preferenciasPadrao.com(reduzirMovimento: true))));
      await tester.pump();

      await tester.tap(aba.at(3));
      await tester.pump();

      expect(tester.widget<LinhaDeChave>(chaveDoMovimento).ligada, isTrue);
    });

    testWidgets('tocar na chave pede a mudança para o valor oposto, sem mexer na preferência sozinha', (tester) async {
      final pedidos = <Preferencias>[];
      final preferencias = ValueNotifier(preferenciasPadrao);
      await tester.pumpWidget(painel(preferencias: preferencias, aoMudarPreferencias: pedidos.add));
      await tester.pump();
      await tester.tap(aba.at(3));
      await tester.pump();

      await tester.tap(find.text(textosPt.configuracoesAcessibilidadeReduzirMovimento));
      await tester.pump();

      expect(pedidos, [preferenciasPadrao.com(reduzirMovimento: true)]);
      expect(preferencias.value.reduzirMovimento, isFalse);
      expect(tester.widget<LinhaDeChave>(chaveDoMovimento).ligada, isFalse);
    });

    testWidgets('a chave aberta acompanha a preferência quando ela muda por fora', (tester) async {
      final preferencias = ValueNotifier(preferenciasPadrao);
      await tester.pumpWidget(painel(preferencias: preferencias));
      await tester.pump();
      await tester.tap(aba.at(3));
      await tester.pump();

      preferencias.value = preferenciasPadrao.com(reduzirMovimento: true);
      await tester.pump();
      expect(tester.widget<LinhaDeChave>(chaveDoMovimento).ligada, isTrue);

      preferencias.value = preferenciasPadrao;
      await tester.pump();
      expect(tester.widget<LinhaDeChave>(chaveDoMovimento).ligada, isFalse);
    });

    Future<void> abrirAcessibilidade(
      WidgetTester tester, {
      ValueNotifier<Preferencias>? preferencias,
      ValueChanged<Preferencias>? aoMudar,
    }) async {
      await tester.pumpWidget(painel(preferencias: preferencias, aoMudarPreferencias: aoMudar ?? semGravar));
      await tester.pump();
      await tester.tap(aba.at(3));
      await tester.pump();
    }

    LinhaDeOpcoes<TamanhoDaFonte> linhaDaFonte(WidgetTester tester) =>
        tester.widget<LinhaDeOpcoes<TamanhoDaFonte>>(find.byType(LinhaDeOpcoes<TamanhoDaFonte>));

    LinhaDeOpcoes<Densidade> linhaDaDensidade(WidgetTester tester) =>
        tester.widget<LinhaDeOpcoes<Densidade>>(find.byType(LinhaDeOpcoes<Densidade>));

    testWidgets('a aba Acessibilidade lista fonte, densidade, contraste e movimento, nessa ordem', (tester) async {
      await abrirAcessibilidade(tester);

      final fonte = tester.getTopLeft(find.byType(LinhaDeOpcoes<TamanhoDaFonte>)).dy;
      final densidade = tester.getTopLeft(find.byType(LinhaDeOpcoes<Densidade>)).dy;
      final contraste = tester.getTopLeft(chaveDoContraste).dy;
      final movimento = tester.getTopLeft(chaveDoMovimento).dy;
      expect(fonte, lessThan(densidade));
      expect(densidade, lessThan(contraste));
      expect(contraste, lessThan(movimento));
    });

    testWidgets('o alto contraste vem desligado, com rótulo e descrição da casa', (tester) async {
      await abrirAcessibilidade(tester);

      expect(find.text(textosPt.configuracoesAcessibilidadeAltoContraste), findsOneWidget);
      expect(find.text(textosPt.configuracoesAcessibilidadeAltoContrasteDescricao), findsOneWidget);
      expect(tester.widget<LinhaDeChave>(chaveDoContraste).ligada, isFalse);
    });

    testWidgets('a chave do contraste aparece ligada quando a preferência está ligada', (tester) async {
      await abrirAcessibilidade(tester, preferencias: ValueNotifier(preferenciasPadrao.com(altoContraste: true)));

      expect(tester.widget<LinhaDeChave>(chaveDoContraste).ligada, isTrue);
      expect(tester.widget<LinhaDeChave>(chaveDoMovimento).ligada, isFalse);
    });

    testWidgets('tocar no alto contraste pede o conjunto com ele e conserva o resto', (tester) async {
      final pedidos = <Preferencias>[];
      final preferencias = ValueNotifier(
        preferenciasPadrao.com(
          reduzirMovimento: true,
          tamanhoDaFonte: TamanhoDaFonte.maior,
          densidade: Densidade.compacta,
        ),
      );
      await abrirAcessibilidade(tester, preferencias: preferencias, aoMudar: pedidos.add);

      await tester.tap(find.text(textosPt.configuracoesAcessibilidadeAltoContraste));
      await tester.pump();

      expect(pedidos, [
        preferenciasPadrao.com(
          reduzirMovimento: true,
          altoContraste: true,
          tamanhoDaFonte: TamanhoDaFonte.maior,
          densidade: Densidade.compacta,
        ),
      ]);
      expect(tester.widget<LinhaDeChave>(chaveDoContraste).ligada, isFalse);
    });

    testWidgets('a chave de movimento conserva o contraste ligado', (tester) async {
      final pedidos = <Preferencias>[];
      final preferencias = ValueNotifier(preferenciasPadrao.com(altoContraste: true));
      await abrirAcessibilidade(tester, preferencias: preferencias, aoMudar: pedidos.add);

      await tester.tap(find.text(textosPt.configuracoesAcessibilidadeReduzirMovimento));
      await tester.pump();

      expect(pedidos, [preferenciasPadrao.com(altoContraste: true, reduzirMovimento: true)]);
    });

    testWidgets('a chave do contraste acompanha a preferência quando ela muda por fora', (tester) async {
      final preferencias = ValueNotifier(preferenciasPadrao);
      await abrirAcessibilidade(tester, preferencias: preferencias);

      preferencias.value = preferenciasPadrao.com(altoContraste: true);
      await tester.pump();
      expect(tester.widget<LinhaDeChave>(chaveDoContraste).ligada, isTrue);

      preferencias.value = preferenciasPadrao;
      await tester.pump();
      expect(tester.widget<LinhaDeChave>(chaveDoContraste).ligada, isFalse);
    });

    testWidgets('a fonte tem quatro opções e a densidade três, com os textos da casa', (tester) async {
      await abrirAcessibilidade(tester);

      expect(find.text(textosPt.configuracoesAcessibilidadeFonte), findsOneWidget);
      expect(find.text(textosPt.configuracoesAcessibilidadeFonteDescricao), findsOneWidget);
      expect([for (final opcao in linhaDaFonte(tester).opcoes) opcao.rotulo], ['Pequena', 'Padrão', 'Grande', 'Maior']);
      expect(find.text(textosPt.configuracoesAcessibilidadeDensidade), findsOneWidget);
      expect(find.text(textosPt.configuracoesAcessibilidadeDensidadeDescricao), findsOneWidget);
      expect(
        [for (final opcao in linhaDaDensidade(tester).opcoes) opcao.rotulo],
        ['Compacta', 'Confortável', 'Espaçosa'],
      );
    });

    testWidgets('por padrão estão escolhidos Padrão e Confortável', (tester) async {
      await abrirAcessibilidade(tester);

      expect(linhaDaFonte(tester).escolhida, TamanhoDaFonte.padrao);
      expect(linhaDaDensidade(tester).escolhida, Densidade.confortavel);
    });

    testWidgets('as escolhas aparecem como estão nas preferências', (tester) async {
      final preferencias = ValueNotifier(
        preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.maior, densidade: Densidade.espacosa),
      );
      await abrirAcessibilidade(tester, preferencias: preferencias);

      expect(linhaDaFonte(tester).escolhida, TamanhoDaFonte.maior);
      expect(linhaDaDensidade(tester).escolhida, Densidade.espacosa);
    });

    testWidgets('tocar numa fonte pede o conjunto com ela e conserva o resto', (tester) async {
      final pedidos = <Preferencias>[];
      final preferencias = ValueNotifier(
        preferenciasPadrao.com(reduzirMovimento: true, altoContraste: true, densidade: Densidade.compacta),
      );
      await abrirAcessibilidade(tester, preferencias: preferencias, aoMudar: pedidos.add);

      await tester.tap(find.text('Maior'));
      await tester.pump();

      expect(pedidos, [
        preferenciasPadrao.com(
          reduzirMovimento: true,
          altoContraste: true,
          tamanhoDaFonte: TamanhoDaFonte.maior,
          densidade: Densidade.compacta,
        ),
      ]);
      expect(linhaDaFonte(tester).escolhida, TamanhoDaFonte.padrao);
    });

    testWidgets('tocar numa densidade pede o conjunto com ela e conserva o resto', (tester) async {
      final pedidos = <Preferencias>[];
      final preferencias = ValueNotifier(
        preferenciasPadrao.com(reduzirMovimento: true, tamanhoDaFonte: TamanhoDaFonte.pequena),
      );
      await abrirAcessibilidade(tester, preferencias: preferencias, aoMudar: pedidos.add);

      await tester.tap(find.text('Espaçosa'));
      await tester.pump();

      expect(pedidos, [
        preferenciasPadrao.com(
          reduzirMovimento: true,
          altoContraste: false,
          tamanhoDaFonte: TamanhoDaFonte.pequena,
          densidade: Densidade.espacosa,
        ),
      ]);
    });

    testWidgets('a chave de movimento conserva a fonte e a densidade escolhidas', (tester) async {
      final pedidos = <Preferencias>[];
      final preferencias = ValueNotifier(
        preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.grande, densidade: Densidade.espacosa),
      );
      await abrirAcessibilidade(tester, preferencias: preferencias, aoMudar: pedidos.add);

      await tester.tap(find.text(textosPt.configuracoesAcessibilidadeReduzirMovimento));
      await tester.pump();

      expect(pedidos, [
        preferenciasPadrao.com(
          reduzirMovimento: true,
          altoContraste: false,
          tamanhoDaFonte: TamanhoDaFonte.grande,
          densidade: Densidade.espacosa,
        ),
      ]);
    });

    testWidgets('as opções acompanham a preferência quando ela muda por fora', (tester) async {
      final preferencias = ValueNotifier(preferenciasPadrao);
      await abrirAcessibilidade(tester, preferencias: preferencias);

      preferencias.value = preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.grande, densidade: Densidade.compacta);
      await tester.pump();

      expect(linhaDaFonte(tester).escolhida, TamanhoDaFonte.grande);
      expect(linhaDaDensidade(tester).escolhida, Densidade.compacta);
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

    testWidgets('a conta só é pedida quando a aba Conta abre', (tester) async {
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
      expect(pedidos, 0);
      expect(find.byType(PainelDeAbas), findsOneWidget);

      await tester.tap(aba.at(1));
      await tester.pumpAndSettle();

      expect(pedidos, 1);
      expect(find.text('@ana'), findsOneWidget);
    });

    testWidgets('pela tela inicial a chave da Acessibilidade pede a gravação', (tester) async {
      final pedidos = <Preferencias>[];
      await tester.pumpWidget(
        tela(
          listar: () async => [orbita],
          obterConta: () async => conferida,
          aoMudarPreferencias: pedidos.add,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(itemDeConfiguracoes);
      await tester.pumpAndSettle();

      await tester.tap(aba.at(3));
      await tester.pumpAndSettle();
      await tester.tap(find.text(textosPt.configuracoesAcessibilidadeReduzirMovimento));
      await tester.pumpAndSettle();

      expect(pedidos, [preferenciasPadrao.com(reduzirMovimento: true)]);
    });

    testWidgets('pela tela inicial a escolha de uma fonte pede a gravação do conjunto', (tester) async {
      final pedidos = <Preferencias>[];
      await tester.pumpWidget(
        tela(listar: () async => [orbita], obterConta: () async => conferida, aoMudarPreferencias: pedidos.add),
      );
      await tester.pumpAndSettle();
      await tester.tap(itemDeConfiguracoes);
      await tester.pumpAndSettle();

      await tester.tap(aba.at(3));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grande'));
      await tester.pumpAndSettle();

      expect(pedidos, [preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.grande)]);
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
        await tester.tap(aba.at(1));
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
