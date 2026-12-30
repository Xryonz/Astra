import 'package:astra_app/configuracoes/campo_da_cor.dart';
import 'package:astra_app/cor_do_perfil.dart';
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show PerfilEditavel;
import 'package:astra_ui/astra_ui.dart' show Medidas, PlacaDeCor;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';
import 'apoio/toque.dart';
import 'edicao_do_perfil_test.dart' show EdicaoDeTeste, abrir, campos, descartar, digitar, ligado, salvar, textoDoCampo;

const perfilComCor = PerfilEditavel(
  nome: 'Ana Souza',
  pronomes: 'ela/dela',
  sobreMim: 'Gosto de café.',
  cor: '#3a7bd5',
);

const campoDaCor = 4;
const azul = Color(0xFF3A7BD5);

Finder get amostra => find.descendant(of: find.byType(CampoDaCor), matching: find.byType(PlacaDeCor));

Finder get mensagem => find.text(textosPt.configuracoesPerfilCorInvalida);

Color? corDaAmostra(WidgetTester tester) => tester.widget<PlacaDeCor>(amostra).cor;

bool salvarLigado(WidgetTester tester) => ligado(tester, textosPt.configuracoesPerfilSalvar);

void main() {
  setUpAll(prepararDatas);

  group('hexDoPerfil e corDoPerfil', () {
    for (final (texto, esperado) in [
      ('#3a7bd5', '#3a7bd5'),
      ('#3A7BD5', '#3a7bd5'),
      ('3a7bd5', '#3a7bd5'),
      ('  #3a7bd5\n', '#3a7bd5'),
      ('#000000', '#000000'),
      ('#FFFFFF', '#ffffff'),
      ('##3a7bd5', null),
      ('#3a7bd', null),
      ('#3a7bd55', null),
      ('#gggggg', null),
      ('-3a7bd5', null),
      ('+3a7bd5', null),
      ('#3a7 bd5', null),
      ('linear-gradient(90deg, #111111, #222222)', null),
      ('', null),
      ('   ', null),
      (null, null),
    ]) {
      test('${texto == null ? 'nulo' : "'${texto.replaceAll('\n', r'\n')}'"} vira $esperado', () {
        expect(hexDoPerfil(texto), esperado);
      });
    }

    test('a cor sai opaca, com os três canais do código', () {
      expect(corDoPerfil('#3a7bd5'), azul);
      expect(corDoPerfil('#000000'), const Color(0xFF000000));
      expect(corDoPerfil('#ffffff'), const Color(0xFFFFFFFF));
      expect(corDoPerfil('#3a7bd5')!.a, 1);
    });

    test('código inválido não vira cor', () {
      expect(corDoPerfil('azul'), isNull);
      expect(corDoPerfil(null), isNull);
    });
  });

  group('cor do perfil', () {
    testWidgets('a cor que veio do servidor aparece no campo e na amostra', (tester) async {
      await abrir(tester, EdicaoDeTeste(carregado: perfilComCor));

      expect(find.text(textosPt.configuracoesPerfilCor), findsOneWidget);
      expect(textoDoCampo(tester, campoDaCor), '#3a7bd5');
      expect(corDaAmostra(tester), azul);
      expect(tester.getSize(amostra), const Size.square(Medidas.alvoDoIcone));
      expect(mensagem, findsNothing);
    });

    testWidgets('espaços nas pontas da cor que veio do servidor somem', (tester) async {
      const suja = PerfilEditavel(nome: 'Ana Souza', pronomes: '', sobreMim: '', cor: ' #3A7BD5 ');
      await abrir(tester, EdicaoDeTeste(carregado: suja));

      expect(textoDoCampo(tester, campoDaCor), '#3a7bd5');
      expect(corDaAmostra(tester), azul);
    });

    testWidgets('sem cor o campo vem vazio e a amostra é o degrau neutro', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      expect(campos, findsNWidgets(5));
      expect(textoDoCampo(tester, campoDaCor), '');
      expect(corDaAmostra(tester), isNull);
      expect(mensagem, findsNothing);
      expect(salvarLigado(tester), isFalse);
    });

    testWidgets('digitar um código válido pinta a amostra, liga o Salvar e o envio leva o código', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrir(tester, edicao);

      await digitar(tester, campoDaCor, '#3A7BD5');

      expect(corDaAmostra(tester), azul);
      expect(mensagem, findsNothing);
      expect(salvarLigado(tester), isTrue);
      await tocarVisivel(tester, salvar);
      await tester.pump();
      await tester.pump();

      expect(edicao.envios.single.novo.cor, '#3A7BD5');
      expect(edicao.envios.single.original.cor, isNull);
      expect(find.text(textosPt.configuracoesPerfilSalvo), findsOneWidget);
      expect(salvarLigado(tester), isFalse);
    });

    testWidgets('o código sem o jogo da velha também vale', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrir(tester, edicao);

      await digitar(tester, campoDaCor, '3a7bd5');

      expect(corDaAmostra(tester), azul);
      expect(salvarLigado(tester), isTrue);
    });

    testWidgets('código incompleto desliga o Salvar, mostra a mensagem e deixa a amostra neutra', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrir(tester, edicao);

      await digitar(tester, campoDaCor, '#3a7bd');

      expect(mensagem, findsOneWidget);
      expect(corDaAmostra(tester), isNull);
      expect(salvarLigado(tester), isFalse);
    });

    testWidgets('código inválido segura o Salvar mesmo com o nome já alterado', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      await digitar(tester, 0, 'Ana Costa');
      expect(salvarLigado(tester), isTrue);
      await digitar(tester, campoDaCor, 'azul');

      expect(mensagem, findsOneWidget);
      expect(salvarLigado(tester), isFalse);
    });

    testWidgets('com o código inválido o Descartar fica ligado e limpa o campo', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      await digitar(tester, campoDaCor, 'azul');

      expect(ligado(tester, textosPt.configuracoesPerfilDescartar), isTrue);
      await tocarVisivel(tester, descartar);
      await tester.pump();
      expect(textoDoCampo(tester, campoDaCor), '');
      expect(mensagem, findsNothing);
    });

    testWidgets('espaços na cor não seguram o Salvar de outra mudança', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      await digitar(tester, 0, 'Ana Costa');
      await digitar(tester, campoDaCor, '   ');

      expect(mensagem, findsNothing);
      expect(salvarLigado(tester), isTrue);
    });

    testWidgets('corrigir o código faz a mensagem sumir e liga o Salvar', (tester) async {
      await abrir(tester, EdicaoDeTeste());
      await digitar(tester, campoDaCor, '#3a7bd');
      expect(mensagem, findsOneWidget);

      await digitar(tester, campoDaCor, '#3a7bd5');

      expect(mensagem, findsNothing);
      expect(salvarLigado(tester), isTrue);
    });

    testWidgets('só espaços valem como vazio: sem mensagem e sem mudança', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      await digitar(tester, campoDaCor, '   ');

      expect(mensagem, findsNothing);
      expect(salvarLigado(tester), isFalse);
    });

    testWidgets('apagar a cor liga o Salvar, deixa a amostra neutra e o envio leva a cor vazia', (tester) async {
      final edicao = EdicaoDeTeste(carregado: perfilComCor);
      await abrir(tester, edicao);

      await digitar(tester, campoDaCor, '');

      expect(corDaAmostra(tester), isNull);
      expect(mensagem, findsNothing);
      expect(salvarLigado(tester), isTrue);
      await tocarVisivel(tester, salvar);
      await tester.pump();

      expect(edicao.envios.single.original.cor, '#3a7bd5');
      expect(edicao.envios.single.novo.cor, '');
    });

    testWidgets('a mesma cor escrita de outro jeito não conta como mudança', (tester) async {
      await abrir(tester, EdicaoDeTeste(carregado: perfilComCor));

      await digitar(tester, campoDaCor, '3A7BD5');

      expect(salvarLigado(tester), isFalse);
      expect(ligado(tester, textosPt.configuracoesPerfilDescartar), isFalse);
    });

    testWidgets('Descartar volta a cor lida, na caixa e na amostra', (tester) async {
      await abrir(tester, EdicaoDeTeste(carregado: perfilComCor));
      await digitar(tester, campoDaCor, '#d53a3a');
      expect(corDaAmostra(tester), const Color(0xFFD53A3A));

      await tocarVisivel(tester, descartar);
      await tester.pump();

      expect(textoDoCampo(tester, campoDaCor), '#3a7bd5');
      expect(corDaAmostra(tester), azul);
      expect(salvarLigado(tester), isFalse);
    });

    testWidgets('Descartar também tira o código inválido e a mensagem', (tester) async {
      await abrir(tester, EdicaoDeTeste(carregado: perfilComCor));
      await digitar(tester, campoDaCor, '#3a7');
      expect(mensagem, findsOneWidget);

      await tocarVisivel(tester, descartar);
      await tester.pump();

      expect(textoDoCampo(tester, campoDaCor), '#3a7bd5');
      expect(mensagem, findsNothing);
    });

    testWidgets('Enter no campo da cor salva', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrir(tester, edicao);

      await digitar(tester, campoDaCor, '#3a7bd5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(edicao.envios, hasLength(1));
    });

    testWidgets('a mensagem de cor inválida é região viva para o leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester, EdicaoDeTeste());
      await digitar(tester, campoDaCor, '#3a7');
      await tester.ensureVisible(find.text(textosPt.configuracoesPerfilCorInvalida));
      await tester.pump();

      expect(
        tester.getSemantics(find.text(textosPt.configuracoesPerfilCorInvalida)),
        matchesSemantics(label: textosPt.configuracoesPerfilCorInvalida, isLiveRegion: true),
      );
      semantica.dispose();
    });
  });
}
