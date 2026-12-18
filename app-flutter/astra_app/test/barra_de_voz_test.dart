import 'package:astra_app/src/rust/api/voz.dart' show EstadoDaVoz, FaseDaVoz, MotivoDaFalhaDaVoz;
import 'package:astra_app/tela_inicial/barra_de_voz.dart';
import 'package:astra_ui/astra_ui.dart' show BotaoIcone;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'apoio/textos_de_teste.dart';

SituacaoDaChamada situacao({
  FaseDaVoz fase = FaseDaVoz.naSala,
  MotivoDaFalhaDaVoz? motivo,
  bool mudo = true,
  bool surdo = false,
}) => (fase: fase, canal: 'v1', motivo: motivo, mudo: mudo, surdo: surdo);

class Cena {
  var silenciou = 0;
  var ensurdeceu = 0;
  var saiu = 0;

  Widget barra(SituacaoDaChamada atual) => comTextos(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 320,
            child: BarraDeVoz(
              sala: 'Sala de estar',
              situacao: atual,
              aoSilenciar: () => silenciou++,
              aoEnsurdecer: () => ensurdeceu++,
              aoSair: () => saiu++,
            ),
          ),
        ),
      ),
    ),
  );
}

Finder botao(String rotulo) => find.byWidgetPredicate((item) => item is BotaoIcone && item.rotulo == rotulo);

IconData glifo(WidgetTester tester, String rotulo) =>
    tester.widget<Icon>(find.descendant(of: botao(rotulo), matching: find.byType(Icon))).icon!;

EstadoDaVoz estado({
  FaseDaVoz fase = FaseDaVoz.naSala,
  String? canal = 'v1',
  bool mudo = true,
  bool euFalando = false,
}) => EstadoDaVoz(fase: fase, canal: canal, participantes: const [], euFalando: euFalando, mudo: mudo, surdo: false);

void main() {
  group('situacaoDaChamada', () {
    test('fora da chamada ou sem canal não há situação', () {
      expect(situacaoDaChamada(estado(fase: FaseDaVoz.fora, canal: null)), isNull);
      expect(situacaoDaChamada(estado(fase: FaseDaVoz.fora)), isNull);
      expect(situacaoDaChamada(estado(canal: null)), isNull);
    });

    test('quem fala ou deixa de falar não muda a situação', () {
      expect(situacaoDaChamada(estado()), situacaoDaChamada(estado(euFalando: true)));
      expect(situacaoDaChamada(estado()), isNot(situacaoDaChamada(estado(mudo: false))));
    });
  });

  group('BarraDeVoz', () {
    testWidgets('mostra o nome da sala e, embaixo, em que ponto a entrada está', (tester) async {
      final cena = Cena();
      for (final (fase, texto) in [
        (FaseDaVoz.entrando, 'Entrando…'),
        (FaseDaVoz.naSala, 'Conectado'),
        (FaseDaVoz.voltando, 'Reconectando…'),
      ]) {
        await tester.pumpWidget(cena.barra(situacao(fase: fase)));
        expect(find.text('Sala de estar'), findsOneWidget);
        expect(find.text(texto), findsOneWidget, reason: '$fase');
      }
    });

    testWidgets('cada motivo de falha diz o que houve e, quando adianta, que tocar no canal tenta de novo', (
      tester,
    ) async {
      final cena = Cena();
      for (final (motivo, texto) in [
        (MotivoDaFalhaDaVoz.semMotor, 'O motor de voz não foi encontrado neste computador.'),
        (
          MotivoDaFalhaDaVoz.semCredencial,
          'Não foi possível obter a permissão para entrar. Toque no canal para tentar de novo.',
        ),
        (MotivoDaFalhaDaVoz.naoEntrou, 'Não foi possível entrar na sala. Toque no canal para tentar de novo.'),
        (MotivoDaFalhaDaVoz.semResposta, 'A sala não respondeu. Toque no canal para tentar de novo.'),
        (MotivoDaFalhaDaVoz.encerrada, 'A chamada foi encerrada. Toque no canal para entrar de novo.'),
        (MotivoDaFalhaDaVoz.naoVoltou, 'Não foi possível reconectar à sala. Toque no canal para tentar de novo.'),
        (null, 'Não foi possível entrar na sala. Toque no canal para tentar de novo.'),
      ]) {
        await tester.pumpWidget(cena.barra(situacao(fase: FaseDaVoz.falhou, motivo: motivo)));
        expect(find.text(texto), findsOneWidget, reason: '$motivo');
      }
    });

    testWidgets('microfone e fone trocam rótulo e ícone conforme o estado', (tester) async {
      final cena = Cena();
      await tester.pumpWidget(cena.barra(situacao(mudo: false, surdo: false)));
      expect(glifo(tester, 'Silenciar microfone'), LucideIcons.mic);
      expect(glifo(tester, 'Ensurdecer'), LucideIcons.headphones);

      await tester.pumpWidget(cena.barra(situacao(mudo: true, surdo: true)));
      expect(glifo(tester, 'Reativar microfone'), LucideIcons.micOff);
      expect(glifo(tester, 'Voltar a ouvir'), LucideIcons.headphoneOff);
      expect(tester.widget<BotaoIcone>(botao('Reativar microfone')).marcado, isTrue);
      expect(tester.widget<BotaoIcone>(botao('Voltar a ouvir')).marcado, isTrue);
    });

    testWidgets('os três botões chamam cada um a sua ação', (tester) async {
      final cena = Cena();
      await tester.pumpWidget(cena.barra(situacao()));

      await tester.tap(botao('Reativar microfone'));
      await tester.tap(botao('Ensurdecer'));
      await tester.tap(botao('Sair da chamada'));

      expect((cena.silenciou, cena.ensurdeceu, cena.saiu), (1, 1, 1));
    });

    testWidgets('na falha só o Sair funciona; mudo e surdo ficam desligados', (tester) async {
      final cena = Cena();
      await tester.pumpWidget(
        cena.barra(situacao(fase: FaseDaVoz.falhou, motivo: MotivoDaFalhaDaVoz.naoEntrou, mudo: true, surdo: true)),
      );

      expect(tester.widget<BotaoIcone>(botao('Reativar microfone')).aoToque, isNull);
      expect(tester.widget<BotaoIcone>(botao('Voltar a ouvir')).aoToque, isNull);
      expect(tester.widget<BotaoIcone>(botao('Sair da chamada')).aoToque, isNotNull);
      expect(tester.widget<BotaoIcone>(botao('Sair da chamada')).perigo, isTrue);
      expect(tester.widget<BotaoIcone>(botao('Reativar microfone')).marcado, isFalse);
      expect(tester.widget<BotaoIcone>(botao('Voltar a ouvir')).marcado, isFalse);
    });

    testWidgets('o leitor de tela ouve o estado como região viva e cada botão pelo nome', (tester) async {
      final semantica = tester.ensureSemantics();
      final cena = Cena();
      await tester.pumpWidget(cena.barra(situacao(fase: FaseDaVoz.voltando)));

      expect(
        tester.getSemantics(find.text('Reconectando…')),
        matchesSemantics(label: 'Reconectando…', isLiveRegion: true),
      );
      expect(find.bySemanticsLabel('Reativar microfone'), findsOneWidget);
      expect(find.bySemanticsLabel('Ensurdecer'), findsOneWidget);
      expect(find.bySemanticsLabel('Sair da chamada'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('cabe em 220 dp com a falha mais longa sem estourar', (tester) async {
      final cena = Cena();
      await tester.pumpWidget(
        comTextos(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 220,
                  child: BarraDeVoz(
                    sala: 'Uma sala de voz com um nome bem comprido mesmo',
                    situacao: situacao(fase: FaseDaVoz.falhou, motivo: MotivoDaFalhaDaVoz.semCredencial),
                    aoSilenciar: () {},
                    aoEnsurdecer: () {},
                    aoSair: () => cena.saiu++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
