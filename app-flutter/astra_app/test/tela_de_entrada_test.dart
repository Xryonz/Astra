import 'dart:async';

import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/tela_de_entrada.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';

typedef Chamada = ({String email, String senha});

Widget tela(Future<void> Function({required String email, required String senha}) entrar) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: const MediaQueryData(),
      child: FocusScope(child: TelaDeEntrada(entrar: entrar)),
    ),
  ),
);

Future<void> digitar(WidgetTester tester, {required String email, required String senha}) async {
  await tester.enterText(find.byType(EditableText).first, email);
  await tester.enterText(find.byType(EditableText).last, senha);
  await tester.pump();
}

void main() {
  testWidgets('com os campos vazios tocar em Entrar não chama o núcleo', (tester) async {
    final chamadas = <Chamada>[];
    await tester.pumpWidget(
      tela(({required email, required senha}) async => chamadas.add((email: email, senha: senha))),
    );

    await tester.tap(find.text('Entrar'));
    await tester.pump();

    expect(chamadas, isEmpty);
  });

  testWidgets('só o e-mail preenchido ainda não libera o envio', (tester) async {
    final chamadas = <Chamada>[];
    await tester.pumpWidget(
      tela(({required email, required senha}) async => chamadas.add((email: email, senha: senha))),
    );

    await digitar(tester, email: 'pessoa@exemplo.com', senha: '');
    await tester.tap(find.text('Entrar'));

    expect(chamadas, isEmpty);
  });

  testWidgets('o e-mail vai sem espaços nas pontas e a senha vai exatamente como foi digitada', (tester) async {
    final chamadas = <Chamada>[];
    await tester.pumpWidget(
      tela(({required email, required senha}) async => chamadas.add((email: email, senha: senha))),
    );

    await digitar(tester, email: '  pessoa@exemplo.com ', senha: ' Sen ha1 ');
    await tester.tap(find.text('Entrar'));
    await tester.pump();

    expect(chamadas, [(email: 'pessoa@exemplo.com', senha: ' Sen ha1 ')]);
  });

  for (final erro in ErroDeAcesso.values) {
    testWidgets('o erro ${erro.name} aparece como mensagem e o botão volta a funcionar', (tester) async {
      await tester.pumpWidget(tela(({required email, required senha}) async => throw erro));

      await digitar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
      await tester.tap(find.text('Entrar'));
      await tester.pump();

      expect(find.text(mensagemDoErro(textosPt, erro)), findsOneWidget);
      expect(find.text('Entrando…'), findsNothing);
      expect(find.text('Entrar'), findsOneWidget);
    });
  }

  testWidgets('uma falha inesperada do núcleo vira a mensagem do servidor', (tester) async {
    await tester.pumpWidget(tela(({required email, required senha}) async => throw Exception('pane')));

    await digitar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await tester.tap(find.text('Entrar'));
    await tester.pump();

    expect(find.text(mensagemDoErro(textosPt, ErroDeAcesso.servidor)), findsOneWidget);
  });

  testWidgets('a mensagem de erro é anunciada ao leitor de tela', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(tela(({required email, required senha}) async => throw ErroDeAcesso.credenciais));

    await digitar(tester, email: 'pessoa@exemplo.com', senha: 'errada');
    await tester.tap(find.text('Entrar'));
    await tester.pump();

    final no = tester.getSemantics(find.text(mensagemDoErro(textosPt, ErroDeAcesso.credenciais)));
    expect(no.label, mensagemDoErro(textosPt, ErroDeAcesso.credenciais));
    expect(no.flagsCollection.isLiveRegion, isTrue);
    semantica.dispose();
  });

  testWidgets('durante o envio o botão mostra Entrando…, ignora novo envio e a mensagem antiga some', (tester) async {
    final espera = Completer<void>();
    var chamadas = 0;
    var falhar = true;
    await tester.pumpWidget(
      tela(({required email, required senha}) {
        chamadas++;
        if (falhar) throw ErroDeAcesso.credenciais;
        return espera.future;
      }),
    );
    await digitar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');
    await tester.tap(find.text('Entrar'));
    await tester.pump();
    expect(find.text(mensagemDoErro(textosPt, ErroDeAcesso.credenciais)), findsOneWidget);

    falhar = false;
    await tester.tap(find.text('Entrar'));
    await tester.pump();
    expect(find.text('Entrando…'), findsOneWidget);
    expect(find.text(mensagemDoErro(textosPt, ErroDeAcesso.credenciais)), findsNothing);

    await tester.tap(find.text('Entrando…'));
    await tester.showKeyboard(find.byType(EditableText).last);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(chamadas, 2);

    espera.complete();
    await tester.pumpAndSettle();
    expect(find.text('Entrar'), findsOneWidget);
  });

  testWidgets('Enter no campo de senha envia o formulário', (tester) async {
    final chamadas = <Chamada>[];
    await tester.pumpWidget(
      tela(({required email, required senha}) async => chamadas.add((email: email, senha: senha))),
    );
    await digitar(tester, email: 'pessoa@exemplo.com', senha: 'Senha1234');

    await tester.showKeyboard(find.byType(EditableText).last);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(chamadas, [(email: 'pessoa@exemplo.com', senha: 'Senha1234')]);
  });

  testWidgets('o campo de e-mail nasce com o foco e o de senha oculta o que se digita', (tester) async {
    await tester.pumpWidget(tela(({required email, required senha}) async {}));
    await tester.pump();

    final campos = tester.widgetList<EditableText>(find.byType(EditableText)).toList();
    expect(campos.first.focusNode.hasFocus, isTrue);
    expect(campos.first.obscureText, isFalse);
    expect(campos.last.obscureText, isTrue);
  });

  test('toda mensagem de erro é uma frase completa, em português adulto', () {
    for (final erro in ErroDeAcesso.values) {
      final mensagem = mensagemDoErro(textosPt, erro);
      expect(mensagem, endsWith('.'), reason: erro.name);
      expect(mensagem, isNot(contains('!')), reason: erro.name);
      expect(mensagem, isNot(contains(' pra ')), reason: erro.name);
      expect(mensagem.toLowerCase(), isNot(contains('desculp')), reason: erro.name);
    }
  });
}
