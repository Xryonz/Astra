import 'dart:io';

import 'package:astra_app/aplicativo.dart';
import 'package:astra_app/src/rust/api/sessao.dart';
import 'package:astra_app/src/rust/frb_generated.dart';
import 'package:astra_app/tela_de_entrada.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _limite = Duration(seconds: 30);

Future<void> aguardar(WidgetTester tester, Finder procurado) async {
  final fim = DateTime.now().add(_limite);
  while (DateTime.now().isBefore(fim)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (procurado.evaluate().isNotEmpty) return;
  }
  final naTela = tester.widgetList<Text>(find.byType(Text)).map((texto) => texto.data).toList();
  fail('Não apareceu em ${_limite.inSeconds} s: $procurado. Na tela: $naTela');
}

Future<void> preencherEEntrar(WidgetTester tester, {required String email, required String senha}) async {
  await tester.enterText(find.byType(EditableText).first, email);
  await tester.enterText(find.byType(EditableText).last, senha);
  await tester.pump();
  await tester.tap(find.text('Entrar'));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final servidor = Platform.environment['ASTRA_API'] ?? '';
    final vaga = Platform.environment['ASTRA_MULTI'] ?? '';
    if (!servidor.startsWith('http://127.0.0.1') || vaga.isEmpty) {
      fail(
        'Este teste só roda contra uma API local e numa vaga de teste: ASTRA_API=http://127.0.0.1:<porta> ASTRA_MULTI=<vaga>',
      );
    }
    await RustLib.init();
  });

  testWidgets('entrar, restaurar a sessão guardada no cofre e sair, com a API real', (tester) async {
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    expect(usuarioAtual(), isNull);

    await preencherEEntrar(tester, email: 'pessoa@exemplo.com', senha: 'senha-errada');
    await aguardar(tester, find.text(mensagemDoErro(ErroDeAcesso.credenciais)));
    expect(usuarioAtual(), isNull);

    await tester.tap(find.byType(EditableText).last);
    await tester.pump();
    await tester.enterText(find.byType(EditableText).last, 'Senha1234');
    await tester.pump();
    await tester.tap(find.text('Entrar'));
    await aguardar(tester, find.text('Conectado como Pessoa de Teste'));
    expect(usuarioAtual()?.username, 'pessoa');

    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('Conectado como Pessoa de Teste'));

    await tester.tap(find.text('Sair'));
    await aguardar(tester, find.text('E-mail'));
    expect(usuarioAtual(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const Aplicativo());
    await aguardar(tester, find.text('E-mail'));
    expect(find.text('Conectado como Pessoa de Teste'), findsNothing);
  });
}
