import 'dart:async';

import 'package:astra_app/api_de_anexos.dart';
import 'package:astra_app/conversa.dart';
import 'package:astra_app/conversa/anexos_a_enviar.dart';
import 'package:astra_app/conversa/erros_da_conversa.dart';
import 'package:astra_app/src/rust/api/envio_de_anexos.dart' show EventoDoEnvio, MotivoDaFalha;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart' show Botao;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';

const foto = ArquivoEscolhido(caminho: '/tmp/foto.png', nome: 'foto.png', tamanho: 48213);
const relatorio = ArquivoEscolhido(caminho: '/tmp/relatório.pdf', nome: 'relatório.pdf', tamanho: 2621440);

Mensagem mensagem(String id, String texto, {String autorId = 'eu'}) => Mensagem(
  id: id,
  autor: autorId == 'eu' ? 'Eu' : 'Ana',
  autorId: autorId,
  conteudo: texto,
  criadaEm: DateTime.now().toUtc().toIso8601String(),
  editada: false,
  fixada: false,
  anexos: const [],
);

EventoDoEnvio progresso(int indice, int enviados, int total) =>
    EventoDoEnvio(indice: indice, enviados: BigInt.from(enviados), total: BigInt.from(total));

EventoDoEnvio concluido(Mensagem enviada) =>
    EventoDoEnvio(indice: 0, enviados: BigInt.zero, total: BigInt.zero, enviada: enviada);

EventoDoEnvio falhou(MotivoDaFalha motivo, {int indice = 0}) =>
    EventoDoEnvio(indice: indice, enviados: BigInt.zero, total: BigInt.zero, falha: motivo);

class Chamada {
  const Chamada(this.texto, this.respondeA, this.caminhos);

  final String texto;
  final String? respondeA;
  final List<String> caminhos;
}

class Bancada {
  Bancada({this.escolhidos = const [], this.falhaNoSeletor = false});

  final List<ArquivoEscolhido> escolhidos;
  final bool falhaNoSeletor;
  final eventos = StreamController<EventoDoEnvio>();
  final chamadas = <Chamada>[];
  final textosEnviados = <String>[];
  var selecoes = 0;

  EnvioDeAnexos get envio => EnvioDeAnexos(
    selecionar: () async {
      selecoes++;
      if (falhaNoSeletor) throw StateError('o diálogo não abriu');
      return escolhidos;
    },
    enviar: (texto, respondeA, caminhos) {
      chamadas.add(Chamada(texto, respondeA, caminhos));
      return eventos.stream;
    },
  );
}

Widget conversa(
  Bancada bancada, {
  bool comAnexos = true,
  List<Mensagem> mensagens = const [],
  Future<String> Function(String mensagem, String texto)? editar,
}) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: const MediaQueryData(size: Size(700, 500)),
      child: Shortcuts(
        shortcuts: WidgetsApp.defaultShortcuts,
        child: Actions(
          actions: WidgetsApp.defaultActions,
          child: Overlay.wrap(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 700,
                height: 500,
                child: ColunaDaConversa(
                  canal: 'c1',
                  nome: 'geral',
                  mensagens: Future.value(PaginaDeMensagens(mensagens: mensagens)),
                  anteriores: (_) => throw StateError('pediu mensagens anteriores'),
                  aoVivo: const Stream.empty(),
                  tentarDeNovo: () {},
                  enviar: (texto, _) async {
                    bancada.textosEnviados.add(texto);
                    return mensagem('texto-${bancada.textosEnviados.length}', texto);
                  },
                  meuId: 'eu',
                  editar: editar,
                  apagar: (_) => throw StateError('apagou'),
                  rascunho: '',
                  guardarRascunho: (_) {},
                  anexos: comAnexos ? bancada.envio : null,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

Finder botao(String rotulo) => find.widgetWithText(Botao, rotulo);

bool ligado(WidgetTester tester, Finder alvo) => tester.widget<Botao>(alvo).aoToque != null;

Future<void> anexar(WidgetTester tester) async {
  await tester.tap(botao('Anexar'));
  await tester.pump();
  await tester.pump();
}

Future<void> entregar(WidgetTester tester, Bancada bancada, EventoDoEnvio evento) async {
  bancada.eventos.add(evento);
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

Future<void> montar(WidgetTester tester, Bancada bancada, {List<Mensagem> mensagens = const []}) async {
  await tester.pumpWidget(conversa(bancada, mensagens: mensagens));
  await tester.pump();
  addTearDown(() => unawaited(bancada.eventos.close()));
}

void main() {
  setUpAll(prepararDatas);

  group('a caixa', () {
    testWidgets('sem a fonte de anexos não há botão Anexar', (tester) async {
      final bancada = Bancada();
      await tester.pumpWidget(conversa(bancada, comAnexos: false));
      await tester.pump();

      expect(find.text('Anexar'), findsNothing);
    });

    testWidgets('com a fonte de anexos o botão Anexar aparece sem nenhum cartão', (tester) async {
      final bancada = Bancada();
      await montar(tester, bancada);

      expect(botao('Anexar'), findsOneWidget);
      expect(find.text('Remover'), findsNothing);
    });

    testWidgets('anexar chama o seletor e mostra um cartão por arquivo com nome e tamanho', (tester) async {
      final bancada = Bancada(escolhidos: [foto, relatorio]);
      await montar(tester, bancada);

      await anexar(tester);

      expect(bancada.selecoes, 1);
      expect(find.text('foto.png'), findsOneWidget);
      expect(find.text('47,1 KB'), findsOneWidget);
      expect(find.text('relatório.pdf'), findsOneWidget);
      expect(find.text('2,5 MB'), findsOneWidget);
    });

    testWidgets('escolher o mesmo arquivo de novo não repete o cartão', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await montar(tester, bancada);

      await anexar(tester);
      await anexar(tester);

      expect(bancada.selecoes, 2);
      expect(find.text('foto.png'), findsOneWidget);
    });

    testWidgets('seletor cancelado, sem arquivos, não muda nada', (tester) async {
      final bancada = Bancada();
      await montar(tester, bancada);

      await anexar(tester);

      expect(find.text('Remover'), findsNothing);
      expect(ligado(tester, botao('Enviar')), isFalse);
    });

    testWidgets('remover tira só o cartão tocado', (tester) async {
      final bancada = Bancada(escolhidos: [foto, relatorio]);
      await montar(tester, bancada);
      await anexar(tester);

      await tester.tap(botao('Remover').first);
      await tester.pump();

      expect(find.text('foto.png'), findsNothing);
      expect(find.text('relatório.pdf'), findsOneWidget);
    });

    testWidgets('com um anexo e sem texto o botão Enviar liga; sem anexo volta a desligar', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await montar(tester, bancada);
      expect(ligado(tester, botao('Enviar')), isFalse);

      await anexar(tester);
      expect(ligado(tester, botao('Enviar')), isTrue);

      await tester.tap(botao('Remover'));
      await tester.pump();
      expect(ligado(tester, botao('Enviar')), isFalse);
    });

    testWidgets('falha ao abrir o seletor mostra o aviso e não derruba a conversa', (tester) async {
      final bancada = Bancada(falhaNoSeletor: true);
      await montar(tester, bancada);

      await anexar(tester);

      expect(find.text(textosPt.conversaErroSeletor), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('o envio', () {
    testWidgets('sem anexos pendentes o envio é o de sempre, mesmo com a fonte configurada', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await montar(tester, bancada);

      await tester.enterText(find.byType(EditableText), 'só texto');
      await tester.pump();
      await tester.tap(botao('Enviar'));
      await tester.pumpAndSettle();

      expect(bancada.textosEnviados, ['só texto']);
      expect(bancada.chamadas, isEmpty);
    });

    testWidgets('com anexos o texto e os caminhos vão juntos pelo fluxo', (tester) async {
      final bancada = Bancada(escolhidos: [foto, relatorio]);
      await montar(tester, bancada);
      await anexar(tester);
      await tester.enterText(find.byType(EditableText), 'olha isso');

      await tester.tap(botao('Enviar'));
      await tester.pump();

      expect(bancada.textosEnviados, isEmpty);
      expect(bancada.chamadas, hasLength(1));
      expect(bancada.chamadas.single.texto, 'olha isso');
      expect(bancada.chamadas.single.respondeA, isNull);
      expect(bancada.chamadas.single.caminhos, ['/tmp/foto.png', '/tmp/relatório.pdf']);
    });

    testWidgets('só anexo, sem texto, também envia', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await montar(tester, bancada);
      await anexar(tester);

      await tester.tap(botao('Enviar'));
      await tester.pump();

      expect(bancada.chamadas.single.texto, '');
    });

    testWidgets('enquanto envia, o cartão mostra o percentual e os botões ficam desligados', (tester) async {
      final bancada = Bancada(escolhidos: [foto, relatorio]);
      await montar(tester, bancada);
      await anexar(tester);
      await tester.tap(botao('Enviar'));
      await tester.pump();

      bancada.eventos.add(progresso(0, 50, 100));
      await tester.pump();

      expect(find.text('50 %'), findsOneWidget);
      expect(find.text('0 %'), findsOneWidget);
      expect(ligado(tester, botao('Anexar')), isFalse);
      expect(ligado(tester, botao('Enviar')), isFalse);
      for (final remover in botao('Remover').evaluate()) {
        expect(ligado(tester, find.byWidget(remover.widget)), isFalse);
      }
    });

    testWidgets('ao passar para o segundo arquivo o primeiro fica em 100 %', (tester) async {
      final bancada = Bancada(escolhidos: [foto, relatorio]);
      await montar(tester, bancada);
      await anexar(tester);
      await tester.tap(botao('Enviar'));
      await tester.pump();

      bancada.eventos.add(progresso(0, 40, 100));
      bancada.eventos.add(progresso(1, 10, 200));
      await tester.pump();

      expect(find.text('100 %'), findsOneWidget);
      expect(find.text('5 %'), findsOneWidget);
    });

    testWidgets('progresso com total zero não divide por zero', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await montar(tester, bancada);
      await anexar(tester);
      await tester.tap(botao('Enviar'));
      await tester.pump();

      bancada.eventos.add(progresso(0, 0, 0));
      await tester.pump();

      expect(find.text('0 %'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('na conclusão a mensagem aparece, o texto e os cartões somem e o envio liga de novo', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await montar(tester, bancada);
      await anexar(tester);
      await tester.enterText(find.byType(EditableText), 'olha isso');
      await tester.tap(botao('Enviar'));
      await tester.pump();

      await entregar(tester, bancada, concluido(mensagem('m9', 'olha isso')));

      expect(find.text('olha isso'), findsOneWidget);
      expect(find.text('foto.png'), findsNothing);
      expect(find.text('Remover'), findsNothing);
      expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, isEmpty);
      expect(ligado(tester, botao('Anexar')), isTrue);
    });

    testWidgets('na falha por arquivo grande o aviso cita o arquivo do índice e os cartões ficam', (tester) async {
      final bancada = Bancada(escolhidos: [foto, relatorio]);
      await montar(tester, bancada);
      await anexar(tester);
      await tester.enterText(find.byType(EditableText), 'olha isso');
      await tester.tap(botao('Enviar'));
      await tester.pump();

      await entregar(tester, bancada, falhou(MotivoDaFalha.arquivoGrande, indice: 1));

      expect(find.text(textosPt.conversaErroAnexoGrande('relatório.pdf')), findsOneWidget);
      expect(find.text('foto.png'), findsOneWidget);
      expect(find.text('relatório.pdf'), findsOneWidget);
      expect(find.text('47,1 KB'), findsOneWidget);
      expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, 'olha isso');
      expect(ligado(tester, botao('Enviar')), isTrue);
    });

    testWidgets('na falha de conexão o aviso é o de envio sem conexão', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await montar(tester, bancada);
      await anexar(tester);
      await tester.tap(botao('Enviar'));
      await tester.pump();

      await entregar(tester, bancada, falhou(MotivoDaFalha.semConexao));

      expect(find.text(mensagemDoErroDeEnvio(textosPt, ErroDeAcesso.semConexao)), findsOneWidget);
    });

    testWidgets('depois de uma falha dá para remover o arquivo e tentar de novo', (tester) async {
      final bancada = Bancada(escolhidos: [foto, relatorio]);
      await montar(tester, bancada);
      await anexar(tester);
      await tester.tap(botao('Enviar'));
      await tester.pump();
      await entregar(tester, bancada, falhou(MotivoDaFalha.tipoNaoPermitido, indice: 0));

      await tester.tap(botao('Remover').first);
      await tester.pump();
      await tester.tap(botao('Enviar'));
      await tester.pump();

      expect(bancada.chamadas, hasLength(2));
      expect(bancada.chamadas.last.caminhos, ['/tmp/relatório.pdf']);
    });

    testWidgets('o aviso de falha some quando o próximo envio começa', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await montar(tester, bancada);
      await anexar(tester);
      await tester.tap(botao('Enviar'));
      await tester.pump();
      await entregar(tester, bancada, falhou(MotivoDaFalha.arquivoIndisponivel));
      expect(find.text(textosPt.conversaErroAnexoIndisponivel('foto.png')), findsOneWidget);

      await tester.tap(botao('Enviar'));
      await tester.pump();

      expect(find.text(textosPt.conversaErroAnexoIndisponivel('foto.png')), findsNothing);
    });

    testWidgets('sair da conversa no meio do envio não derruba nada quando o resultado chega', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await montar(tester, bancada);
      await anexar(tester);
      await tester.tap(botao('Enviar'));
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      bancada.eventos.add(progresso(0, 10, 100));
      bancada.eventos.add(concluido(mensagem('m9', 'x')));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  group('a edição', () {
    final minha = mensagem('1', 'meu texto');

    Future<void> editarMinha(WidgetTester tester) async {
      await tester.tapAt(tester.getCenter(find.text('meu texto')), buttons: kSecondaryButton);
      await tester.pump();
      await tester.tap(find.text('Editar'));
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
    }

    testWidgets('esconde o botão Anexar e os cartões, e os devolve ao cancelar', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await tester.pumpWidget(conversa(bancada, mensagens: [minha], editar: (_, texto) async => texto));
      await tester.pump();
      addTearDown(() => unawaited(bancada.eventos.close()));
      await anexar(tester);

      await editarMinha(tester);
      expect(find.text('Anexar'), findsNothing);
      expect(find.text('foto.png'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(botao('Anexar'), findsOneWidget);
      expect(find.text('foto.png'), findsOneWidget);
    });

    testWidgets('com anexos pendentes, salvar uma edição vazia continua desligado', (tester) async {
      final bancada = Bancada(escolhidos: [foto]);
      await tester.pumpWidget(conversa(bancada, mensagens: [minha], editar: (_, texto) async => texto));
      await tester.pump();
      addTearDown(() => unawaited(bancada.eventos.close()));
      await anexar(tester);

      await editarMinha(tester);
      await tester.enterText(find.byType(EditableText), '');
      await tester.pump();

      expect(ligado(tester, botao('Salvar')), isFalse);
    });
  });

  group('mensagemDaFalhaNoEnvio', () {
    test('os seis motivos de acesso reaproveitam os textos do envio sem anexo', () {
      const pares = {
        MotivoDaFalha.dadosInvalidos: ErroDeAcesso.dadosInvalidos,
        MotivoDaFalha.credenciais: ErroDeAcesso.credenciais,
        MotivoDaFalha.muitasTentativas: ErroDeAcesso.muitasTentativas,
        MotivoDaFalha.semConexao: ErroDeAcesso.semConexao,
        MotivoDaFalha.servidor: ErroDeAcesso.servidor,
        MotivoDaFalha.recusado: ErroDeAcesso.recusado,
      };
      for (final MapEntry(key: motivo, value: acesso) in pares.entries) {
        expect(
          mensagemDaFalhaNoEnvio(textosPt, FalhaNoEnvioDeAnexo(motivo, 'a.png')),
          mensagemDoErroDeEnvio(textosPt, acesso),
          reason: '$motivo',
        );
      }
    });

    test('os motivos de arquivo citam o nome', () {
      for (final motivo in [
        MotivoDaFalha.arquivoIndisponivel,
        MotivoDaFalha.arquivoGrande,
        MotivoDaFalha.tipoNaoPermitido,
      ]) {
        expect(mensagemDaFalhaNoEnvio(textosPt, FalhaNoEnvioDeAnexo(motivo, 'a.png')), contains('a.png'));
      }
    });

    test('arquivos demais fala do limite de 10', () {
      expect(
        mensagemDaFalhaNoEnvio(textosPt, const FalhaNoEnvioDeAnexo(MotivoDaFalha.arquivosDemais, '')),
        textosPt.conversaErroAnexosDemais,
      );
    });

    test('erro de acesso sem anexo segue o texto de sempre', () {
      expect(
        mensagemDaFalhaNoEnvio(textosPt, ErroDeAcesso.credenciais),
        mensagemDoErroDeEnvio(textosPt, ErroDeAcesso.credenciais),
      );
    });

    test('erro de outro tipo vira o texto do servidor', () {
      expect(
        mensagemDaFalhaNoEnvio(textosPt, StateError('x')),
        mensagemDoErroDeEnvio(textosPt, ErroDeAcesso.servidor),
      );
    });
  });

  group('AnexosAEnviar', () {
    AnexosAEnviar controle(Bancada bancada) => AnexosAEnviar(bancada.envio);

    test('um fluxo que fecha sem resultado vira falha do servidor', () async {
      final bancada = Bancada(escolhidos: [foto]);
      final anexos = controle(bancada);
      await anexos.escolher();
      final envio = anexos.enviar('x', null);
      unawaited(bancada.eventos.close());

      await expectLater(
        envio,
        throwsA(isA<FalhaNoEnvioDeAnexo>().having((falha) => falha.motivo, 'motivo', MotivoDaFalha.servidor)),
      );
      expect(anexos.enviando, isFalse);
      expect(anexos.vazio, isFalse);
    });

    test('falha com índice fora da lista não quebra e usa nome vazio', () async {
      final bancada = Bancada(escolhidos: [foto]);
      final anexos = controle(bancada);
      await anexos.escolher();
      final envio = anexos.enviar('x', null);
      bancada.eventos.add(falhou(MotivoDaFalha.arquivoGrande, indice: 7));

      await expectLater(envio, throwsA(isA<FalhaNoEnvioDeAnexo>().having((falha) => falha.nome, 'nome', '')));
      unawaited(bancada.eventos.close());
    });

    test('remover com índice inválido ou durante o envio não muda a lista', () async {
      final bancada = Bancada(escolhidos: [foto]);
      final anexos = controle(bancada);
      await anexos.escolher();

      anexos
        ..remover(-1)
        ..remover(3);
      expect(anexos.arquivos, [foto]);

      final envio = anexos.enviar('x', null);
      anexos.remover(0);
      expect(anexos.arquivos, [foto]);
      bancada.eventos.add(falhou(MotivoDaFalha.servidor));
      await expectLater(envio, throwsA(isA<FalhaNoEnvioDeAnexo>()));
      unawaited(bancada.eventos.close());
    });
  });
}
