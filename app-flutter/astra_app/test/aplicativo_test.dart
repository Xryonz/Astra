import 'dart:async';

import 'package:astra_app/aplicativo.dart';
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso, Usuario;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const pessoa = Usuario(id: 'u1', username: 'pessoa', nomeDeExibicao: 'Pessoa de Teste');

class NucleoFalso {
  Usuario? aberta;
  Usuario? restauravel;
  ErroDeAcesso? erroAoEntrar;
  Completer<void>? esperaDaRestauracao;
  final encerramentos = StreamController<void>.broadcast(sync: true);
  var saidas = 0;

  Future<Usuario?> restaurar() async {
    await esperaDaRestauracao?.future;
    aberta = restauravel;
    return aberta;
  }

  Future<void> entrar({required String email, required String senha}) async {
    if (erroAoEntrar case final erro?) throw erro;
    aberta = pessoa;
  }

  Future<void> sair() async {
    saidas++;
    aberta = null;
  }

  Usuario? usuarioAtual() => aberta;

  Widget aplicativo() => Aplicativo(
    restaurar: restaurar,
    entrar: entrar,
    sair: sair,
    usuarioAtual: usuarioAtual,
    sessaoEncerrada: () => encerramentos.stream,
  );
}

void main() {
  testWidgets('enquanto o núcleo restaura mostra Conectando…, e sem sessão cai na entrada', (tester) async {
    final nucleo = NucleoFalso()..esperaDaRestauracao = Completer<void>();
    await tester.pumpWidget(nucleo.aplicativo());

    expect(find.text('Conectando…'), findsOneWidget);
    expect(find.text('E-mail'), findsNothing);

    nucleo.esperaDaRestauracao!.complete();
    await tester.pumpAndSettle();

    expect(find.text('Conectando…'), findsNothing);
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Senha'), findsOneWidget);
  });

  testWidgets('com sessão guardada pula a entrada e mostra quem está conectado', (tester) async {
    final nucleo = NucleoFalso()..restauravel = pessoa;
    await tester.pumpWidget(nucleo.aplicativo());
    await tester.pump();

    expect(find.text('Conectado como Pessoa de Teste'), findsOneWidget);
    expect(find.text('E-mail'), findsNothing);
  });

  testWidgets('entrar pela tela leva à tela inicial e sair devolve à entrada', (tester) async {
    final nucleo = NucleoFalso();
    await tester.pumpWidget(nucleo.aplicativo());
    await tester.pump();

    await tester.enterText(find.byType(EditableText).first, 'pessoa@exemplo.com');
    await tester.enterText(find.byType(EditableText).last, 'Senha1234');
    await tester.pump();
    await tester.tap(find.text('Entrar'));
    await tester.pump();
    expect(find.text('Conectado como Pessoa de Teste'), findsOneWidget);

    await tester.tap(find.text('Sair'));
    await tester.pump();
    expect(nucleo.saidas, 1);
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Conectado como Pessoa de Teste'), findsNothing);
  });

  testWidgets('credencial recusada mantém a entrada e mostra o motivo', (tester) async {
    final nucleo = NucleoFalso()..erroAoEntrar = ErroDeAcesso.credenciais;
    await tester.pumpWidget(nucleo.aplicativo());
    await tester.pump();

    await tester.enterText(find.byType(EditableText).first, 'pessoa@exemplo.com');
    await tester.enterText(find.byType(EditableText).last, 'errada');
    await tester.pump();
    await tester.tap(find.text('Entrar'));
    await tester.pump();

    expect(find.textContaining('incorretos'), findsOneWidget);
    expect(find.text('E-mail'), findsOneWidget);
  });

  testWidgets('fechar a janela durante a restauração não derruba o aplicativo', (tester) async {
    final nucleo = NucleoFalso()..esperaDaRestauracao = Completer<void>();
    await tester.pumpWidget(nucleo.aplicativo());
    await tester.pumpWidget(const SizedBox());

    nucleo.esperaDaRestauracao!.complete();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('quando o núcleo avisa que a sessão caiu, o aplicativo volta para a entrada', (tester) async {
    final nucleo = NucleoFalso()..restauravel = pessoa;
    await tester.pumpWidget(nucleo.aplicativo());
    await tester.pump();
    expect(find.text('Conectado como Pessoa de Teste'), findsOneWidget);

    nucleo.aberta = null;
    nucleo.encerramentos.add(null);
    await tester.pump();

    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Conectado como Pessoa de Teste'), findsNothing);
  });

  testWidgets('fechar a janela cancela a escuta do aviso e um aviso tardio não derruba nada', (tester) async {
    final nucleo = NucleoFalso()..restauravel = pessoa;
    await tester.pumpWidget(nucleo.aplicativo());
    await tester.pump();
    expect(nucleo.encerramentos.hasListener, isTrue);

    await tester.pumpWidget(const SizedBox());
    nucleo.encerramentos.add(null);
    await tester.pump();

    expect(nucleo.encerramentos.hasListener, isFalse);
    expect(tester.takeException(), isNull);
  });
}
