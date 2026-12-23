import 'dart:async';

import 'package:astra_app/api_de_fixadas.dart';
import 'package:astra_app/conversa.dart';
import 'package:astra_app/conversa/erros_da_conversa.dart';
import 'package:astra_app/falha.dart' show Falha;
import 'package:astra_app/fixadas/linha_da_fixada.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, TipoDeAviso;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;
import 'package:astra_app/titulo_da_coluna.dart';
import 'package:astra_ui/astra_ui.dart' show BotaoIcone, CartaoDeMensagem, Duracoes, Medidas;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'apoio/textos_de_teste.dart';

DateTime hojeAs(int hora, int minuto) {
  final agora = DateTime.now();
  return DateTime(agora.year, agora.month, agora.day, hora, minuto);
}

Mensagem fala(String id, String texto, {String autor = 'Ana', bool fixada = false, DateTime? quando}) => Mensagem(
  id: id,
  autor: autor,
  autorId: 'ana',
  conteudo: texto,
  criadaEm: (quando ?? hojeAs(9, 0)).toUtc().toIso8601String(),
  editada: false,
  fixada: fixada,
  anexos: [],
);

final _sempre = ValueNotifier<bool>(true);

class Fixacoes {
  final fixados = <String>[];
  final desafixados = <String>[];
  var leituras = 0;
  final canaisLidos = <String>[];
  var lista = <Mensagem>[];
  Object? erro;
  Object? erroDaLista;
  Completer<void>? espera;
  Completer<List<Mensagem>>? listaEmEspera;

  Future<void> fixar({required String canal, required String mensagem}) {
    fixados.add('$canal/$mensagem');
    return _agir();
  }

  Future<void> desafixar({required String canal, required String mensagem}) {
    desafixados.add('$canal/$mensagem');
    return _agir();
  }

  Future<void> _agir() async {
    if (espera case final pendente?) await pendente.future;
    if (erro case final erro?) throw erro;
  }

  Future<List<Mensagem>> listar({required String canal}) {
    leituras++;
    canaisLidos.add(canal);
    if (erroDaLista case final erro?) return Future.error(erro);
    return listaEmEspera?.future ?? Future.value(lista);
  }

  ApiDeFixadas get api => ApiDeFixadas(fixar: fixar, desafixar: desafixar, listar: listar);
}

MensagemAoVivo mudouAFixacao(String id, {required bool fixada, String canal = 'c1'}) => MensagemAoVivo(
  canal: canal,
  tipo: TipoDeAviso.fixacao,
  mensagem: fala(id, '', autor: '', fixada: fixada),
);

MensagemAoVivo chegou(Mensagem mensagem) => MensagemAoVivo(canal: 'c1', tipo: TipoDeAviso.nova, mensagem: mensagem);

Widget coluna(
  List<Mensagem> mensagens, {
  ApiDeFixadas? fixadas,
  Stream<MensagemAoVivo> aoVivo = const Stream.empty(),
  Future<PaginaDeMensagens> Function(String cursor)? anteriores,
  String? proxima,
  ValueListenable<bool>? presente,
}) => comTextos(
  Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: const MediaQueryData(size: Size(800, 600), disableAnimations: true),
      child: Shortcuts(
        shortcuts: WidgetsApp.defaultShortcuts,
        child: Actions(
          actions: WidgetsApp.defaultActions,
          child: Overlay.wrap(
            child: ValueListenableBuilder<bool>(
              valueListenable: presente ?? _sempre,
              builder: (_, aqui, _) => !aqui
                  ? const SizedBox()
                  : Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: 400,
                        height: 500,
                        child: ColunaDaConversa(
                          canal: 'c1',
                          nome: 'geral',
                          mensagens: Future.value(PaginaDeMensagens(mensagens: mensagens, proxima: proxima)),
                          anteriores: anteriores ?? (cursor) => throw StateError('pediu "$cursor" sem ninguém esperar'),
                          aoVivo: aoVivo,
                          tentarDeNovo: () {},
                          enviar: (texto, respondeA) => throw StateError('enviou "$texto"'),
                          meuId: 'eu',
                          apagar: (mensagem) => throw StateError('apagou "$mensagem"'),
                          rascunho: '',
                          guardarRascunho: (_) {},
                          fixadas: fixadas,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    ),
  ),
);

Finder cartaoDe(String texto) => find.ancestor(of: find.text(texto), matching: find.byType(CartaoDeMensagem));

Finder marcaDe(String texto) => find.descendant(of: cartaoDe(texto), matching: find.byIcon(LucideIcons.pin));

Future<void> botaoDireito(WidgetTester tester, String texto) async {
  await tester.tapAt(tester.getCenter(find.text(texto)), buttons: kSecondaryButton);
  await tester.pump();
}

Future<void> escolher(WidgetTester tester, String rotulo) async {
  await tester.tap(find.text(rotulo));
  await tester.pump();
  await tester.pump();
  await tester.pump(Duracoes.saidaDoMenu * 2);
}

Future<void> abrirPainel(WidgetTester tester) async {
  await tester.tap(find.byType(BotaoIcone));
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(prepararDatas);

  late Fixacoes api;

  setUp(() => api = Fixacoes());

  group('mensagemDoErroDeFixacao', () {
    String texto(ErroDeAcesso erro, {bool fixando = true}) => mensagemDoErroDeFixacao(textosPt, erro, fixando: fixando);

    test('recusado diz que falta permissão, com o verbo da ação', () {
      expect(texto(ErroDeAcesso.recusado), 'Você não tem permissão para fixar esta mensagem.');
      expect(texto(ErroDeAcesso.recusado, fixando: false), 'Você não tem permissão para desafixar esta mensagem.');
    });

    test('sessão encerrada e excesso de ações têm texto próprio', () {
      expect(texto(ErroDeAcesso.credenciais), 'A sessão terminou. Entre de novo para fixar mensagens.');
      expect(texto(ErroDeAcesso.muitasTentativas), contains('Muitas ações seguidas'));
    });

    test('sem conexão usa o texto geral de rede', () {
      expect(texto(ErroDeAcesso.semConexao), isNot(texto(ErroDeAcesso.servidor)));
    });

    test('dados inválidos e erro do servidor caem no texto do servidor', () {
      expect(texto(ErroDeAcesso.servidor), mensagemDoErro(textosPt, ErroDeAcesso.servidor));
      expect(texto(ErroDeAcesso.dadosInvalidos), texto(ErroDeAcesso.servidor));
    });
  });

  group('conversa sem fixadas, como a de sussurros', () {
    testWidgets('o menu não traz Fixar e o cabeçalho não traz o alfinete', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi')]));
      await tester.pump();

      await botaoDireito(tester, 'oi');

      expect(find.text('Responder'), findsOneWidget);
      expect(find.text('Fixar mensagem'), findsNothing);
      expect(find.byType(BotaoIcone), findsNothing);
    });

    testWidgets('uma mensagem fixada não ganha marca', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi', fixada: true)]));
      await tester.pump();

      expect(marcaDe('oi'), findsNothing);
    });
  });

  group('menu', () {
    testWidgets('traz Fixar mensagem logo depois de Responder, em qualquer mensagem', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();

      await botaoDireito(tester, 'oi');

      expect(find.text('Fixar mensagem'), findsOneWidget);
      expect(find.text('Desafixar mensagem'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Responder')).dy,
        lessThan(tester.getTopLeft(find.text('Fixar mensagem')).dy),
      );
    });

    testWidgets('mensagem já fixada oferece Desafixar no lugar de Fixar', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi', fixada: true)], fixadas: api.api));
      await tester.pump();

      await botaoDireito(tester, 'oi');

      expect(find.text('Desafixar mensagem'), findsOneWidget);
      expect(find.text('Fixar mensagem'), findsNothing);
    });
  });

  group('fixar e desafixar', () {
    testWidgets('a marca tem nome para o leitor de tela: a mensagem se lê como fixada', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(coluna([fala('m1', 'oi', fixada: true)], fixadas: api.api));
      await tester.pump();

      expect(find.bySemanticsLabel(RegExp(r'^Ana, \d\d:\d\d, fixada: oi$')), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('Fixar manda o canal e a mensagem, e a marca aparece', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi'), fala('m2', 'tchau')], fixadas: api.api));
      await tester.pump();
      expect(marcaDe('oi'), findsNothing);

      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Fixar mensagem');

      expect(api.fixados, ['c1/m1']);
      expect(api.desafixados, isEmpty);
      expect(marcaDe('oi'), findsOneWidget);
      expect(marcaDe('tchau'), findsNothing);
    });

    testWidgets('depois de fixar, o menu da mesma mensagem passa a oferecer Desafixar', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();
      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Fixar mensagem');

      await botaoDireito(tester, 'oi');

      expect(find.text('Desafixar mensagem'), findsOneWidget);
    });

    testWidgets('Desafixar manda a chamada de desafixar e tira a marca', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi', fixada: true)], fixadas: api.api));
      await tester.pump();
      expect(marcaDe('oi'), findsOneWidget);

      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Desafixar mensagem');

      expect(api.desafixados, ['c1/m1']);
      expect(api.fixados, isEmpty);
      expect(marcaDe('oi'), findsNothing);
    });

    testWidgets('enquanto o servidor não responde a marca não aparece', (tester) async {
      api.espera = Completer<void>();
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();

      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Fixar mensagem');
      expect(marcaDe('oi'), findsNothing);

      api.espera!.complete();
      await tester.pump();
      await tester.pump();

      expect(marcaDe('oi'), findsOneWidget);
    });

    testWidgets('sem permissão para fixar mostra o aviso e não deixa marca', (tester) async {
      api.erro = ErroDeAcesso.recusado;
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();

      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Fixar mensagem');

      expect(find.text('Você não tem permissão para fixar esta mensagem.'), findsOneWidget);
      expect(marcaDe('oi'), findsNothing);
    });

    testWidgets('sem permissão para desafixar mostra o aviso e mantém a marca', (tester) async {
      api.erro = ErroDeAcesso.recusado;
      await tester.pumpWidget(coluna([fala('m1', 'oi', fixada: true)], fixadas: api.api));
      await tester.pump();

      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Desafixar mensagem');

      expect(find.text('Você não tem permissão para desafixar esta mensagem.'), findsOneWidget);
      expect(marcaDe('oi'), findsOneWidget);
    });

    testWidgets('sessão encerrada mostra o aviso próprio', (tester) async {
      api.erro = ErroDeAcesso.credenciais;
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();

      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Fixar mensagem');

      expect(find.text('A sessão terminou. Entre de novo para fixar mensagens.'), findsOneWidget);
    });

    testWidgets('um erro que não é de acesso cai no aviso do servidor', (tester) async {
      api.erro = StateError('quebrou');
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();

      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Fixar mensagem');

      expect(find.text(mensagemDoErroDeFixacao(textosPt, ErroDeAcesso.servidor, fixando: true)), findsOneWidget);
    });

    testWidgets('escolher no menu depois de a conversa sair não chama nada nem quebra', (tester) async {
      final presente = ValueNotifier(true);
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api, presente: presente));
      await tester.pump();
      await botaoDireito(tester, 'oi');

      presente.value = false;
      await tester.pump();
      await tester.tap(find.text('Fixar mensagem'));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(api.fixados, isEmpty);
    });

    testWidgets('sair da conversa com a chamada em andamento não quebra quando ela termina', (tester) async {
      api.espera = Completer<void>();
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();
      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Fixar mensagem');

      await tester.pumpWidget(const SizedBox());
      api.espera!.complete();
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('sair da conversa com a chamada falhando em andamento também não quebra', (tester) async {
      api.espera = Completer<void>();
      api.erro = ErroDeAcesso.recusado;
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();
      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Fixar mensagem');

      await tester.pumpWidget(const SizedBox());
      api.espera!.complete();
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  group('ao vivo', () {
    late StreamController<MensagemAoVivo> chegadas;

    setUp(() => chegadas = StreamController<MensagemAoVivo>.broadcast());

    tearDown(() => chegadas.close());

    testWidgets('fixação feita por outra pessoa põe a marca', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api, aoVivo: chegadas.stream));
      await tester.pump();

      chegadas.add(mudouAFixacao('m1', fixada: true));
      await tester.pump();

      expect(marcaDe('oi'), findsOneWidget);
    });

    testWidgets('desafixar feito por outra pessoa tira a marca', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi', fixada: true)], fixadas: api.api, aoVivo: chegadas.stream));
      await tester.pump();

      chegadas.add(mudouAFixacao('m1', fixada: false));
      await tester.pump();

      expect(marcaDe('oi'), findsNothing);
    });

    testWidgets('o aviso de outro canal não muda nada', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api, aoVivo: chegadas.stream));
      await tester.pump();

      chegadas.add(mudouAFixacao('m1', fixada: true, canal: 'c2'));
      await tester.pump();

      expect(marcaDe('oi'), findsNothing);
    });

    testWidgets('o aviso de uma mensagem que a lista não tem passa sem erro', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api, aoVivo: chegadas.stream));
      await tester.pump();

      chegadas.add(mudouAFixacao('sumida', fixada: true));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(marcaDe('oi'), findsNothing);
    });

    testWidgets('o aviso que chega depois da minha ação vale mais que ela', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api, aoVivo: chegadas.stream));
      await tester.pump();
      await botaoDireito(tester, 'oi');
      await escolher(tester, 'Fixar mensagem');
      expect(marcaDe('oi'), findsOneWidget);

      chegadas.add(mudouAFixacao('m1', fixada: false));
      await tester.pump();
      await tester.pump();

      expect(marcaDe('oi'), findsNothing);
    });

    testWidgets('mensagem nova que chega sem estar fixada não tem marca', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api, aoVivo: chegadas.stream));
      await tester.pump();

      chegadas.add(chegou(fala('m2', 'nova')));
      await tester.pump();

      expect(find.text('nova'), findsOneWidget);
      expect(marcaDe('nova'), findsNothing);
    });
  });

  group('título da coluna', () {
    Widget titulo(String texto, {Widget? acao}) => comTextos(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 120,
            child: TituloDaColuna(titulo: texto, acao: acao),
          ),
        ),
      ),
    );

    testWidgets('título comprido fica em uma linha de 24 dp, cortado com reticências', (tester) async {
      await tester.pumpWidget(titulo('x' * 200));

      final texto = tester.widget<Text>(find.byType(Text));
      expect(tester.getSize(find.byType(TituloDaColuna)), const Size(120, Medidas.alvoMinimo));
      expect(texto.maxLines, 1);
      expect(texto.overflow, TextOverflow.ellipsis);
    });

    testWidgets('a ação fica à direita e o título cede o espaço dela', (tester) async {
      await tester.pumpWidget(titulo('x' * 200, acao: const SizedBox(key: Key('acao'), width: 24, height: 24)));

      expect(tester.getRect(find.byKey(const Key('acao'))).right, 120);
      expect(tester.getSize(find.byType(Text)).width, 96);
    });

    testWidgets('sem ação o título usa a largura toda', (tester) async {
      await tester.pumpWidget(titulo('x' * 200));

      expect(tester.getSize(find.byType(Text)).width, 120);
    });
  });

  group('linha da fixada', () {
    Widget linha(Mensagem mensagem) => comTextos(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(800, 600), disableAnimations: true),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 400,
              child: LinhaDaFixada(mensagem: mensagem, aoToque: () {}),
            ),
          ),
        ),
      ),
    );

    testWidgets('o texto comprido é cortado em três linhas, com reticências', (tester) async {
      await tester.pumpWidget(linha(fala('m1', 'palavra ' * 100, autor: 'Beto')));

      final texto = tester.widget<Text>(find.textContaining('palavra'));
      expect(texto.maxLines, 3);
      expect(texto.overflow, TextOverflow.ellipsis);
    });

    testWidgets('o nome do autor fica em uma linha só', (tester) async {
      await tester.pumpWidget(linha(fala('m1', 'oi', autor: 'Beto ' * 60)));

      expect(tester.widget<Text>(find.textContaining('Beto')).maxLines, 1);
    });

    testWidgets('data ilegível deixa o horário vazio sem quebrar', (tester) async {
      const mensagem = Mensagem(
        id: 'm1',
        autor: 'Beto',
        autorId: '',
        conteudo: 'oi',
        criadaEm: 'sem data',
        editada: false,
        fixada: true,
        anexos: [],
      );
      await tester.pumpWidget(linha(mensagem));

      expect(tester.takeException(), isNull);
      expect(find.text(''), findsOneWidget);
    });

    testWidgets('o leitor de tela lê autor, quando e texto numa frase só', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(linha(fala('m1', 'primeira fixada', autor: 'Beto')));

      expect(find.bySemanticsLabel('Beto, hoje, 09:00: primeira fixada'), findsOneWidget);
      semantica.dispose();
    });
  });

  group('cabeçalho', () {
    testWidgets('o alfinete tem o nome Mensagens fixadas e o alvo mínimo de 24 dp', (tester) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();

      expect(find.bySemanticsLabel('Mensagens fixadas'), findsOneWidget);
      expect(tester.getSize(find.byType(BotaoIcone)), const Size.square(Medidas.alvoMinimo));
      semantica.dispose();
    });

    testWidgets('o título ocupa uma linha de 24 dp no topo da coluna, com o alfinete na mesma linha', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();

      final titulo = tester.getRect(find.text('# geral'));
      final alfinete = tester.getRect(find.byType(BotaoIcone));

      expect(alfinete.top, 0);
      expect(alfinete.height, Medidas.alvoMinimo);
      expect(titulo.center.dy, closeTo(alfinete.center.dy, 0.5));
      expect(alfinete.right, 400);
    });
  });

  group('painel das fixadas', () {
    final fixadas = [fala('m1', 'primeira fixada', autor: 'Beto'), fala('m2', 'segunda fixada', quando: hojeAs(8, 55))];

    testWidgets('abre com o título e avisa enquanto lê', (tester) async {
      api.listaEmEspera = Completer<List<Mensagem>>();
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();

      await abrirPainel(tester);

      expect(find.text('Mensagens fixadas'), findsOneWidget);
      expect(find.text(textosPt.fixadasCarregando), findsOneWidget);
      expect(api.leituras, 1);
      expect(api.canaisLidos, ['c1']);
    });

    testWidgets('mostra quem fixou o quê, com a hora, em uma linha por mensagem', (tester) async {
      api.lista = fixadas;
      await tester.pumpWidget(coluna([fala('m9', 'oi')], fixadas: api.api));
      await tester.pump();

      await abrirPainel(tester);

      expect(find.byType(LinhaDaFixada), findsNWidgets(2));
      expect(find.descendant(of: find.byType(LinhaDaFixada), matching: find.text('Beto')), findsOneWidget);
      expect(find.text('primeira fixada'), findsOneWidget);
      expect(find.text('segunda fixada'), findsOneWidget);
      expect(find.text('hoje, 09:00'), findsOneWidget);
      expect(find.text('hoje, 08:55'), findsOneWidget);
    });

    testWidgets('canal sem fixadas mostra o texto de vazio', (tester) async {
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();

      await abrirPainel(tester);

      expect(find.text(textosPt.fixadasVazia), findsOneWidget);
      expect(find.byType(LinhaDaFixada), findsNothing);
    });

    testWidgets('falha na leitura mostra o erro e Tentar de novo lê outra vez', (tester) async {
      api.erroDaLista = ErroDeAcesso.semConexao;
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();
      await abrirPainel(tester);
      expect(find.byType(Falha), findsOneWidget);

      api
        ..erroDaLista = null
        ..lista = fixadas;
      await tester.tap(find.text('Tentar de novo'));
      await tester.pump();
      await tester.pump();

      expect(api.leituras, 2);
      expect(find.byType(Falha), findsNothing);
      expect(find.byType(LinhaDaFixada), findsNWidgets(2));
    });

    testWidgets('Escape fecha o painel sem ir a lugar nenhum', (tester) async {
      api.lista = fixadas;
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();
      await abrirPainel(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(find.byType(LinhaDaFixada), findsNothing);
      expect(find.text('Mensagens fixadas'), findsNothing);
    });

    testWidgets('a primeira linha já nasce com o foco, para o teclado', (tester) async {
      api.lista = fixadas;
      await tester.pumpWidget(coluna([fala('m1', 'oi')], fixadas: api.api));
      await tester.pump();
      await abrirPainel(tester);
      await tester.pump();

      final contexto = FocusManager.instance.primaryFocus?.context;
      expect(contexto, isNotNull);
      expect(
        find.descendant(
          of: find.byType(LinhaDaFixada).first,
          matching: find.byElementPredicate((elemento) => identical(elemento, contexto)),
        ),
        findsOneWidget,
      );
    });

    testWidgets('fixação do canal com o painel aberto lê a lista outra vez e mostra a nova linha', (tester) async {
      final chegadas = StreamController<MensagemAoVivo>.broadcast();
      addTearDown(chegadas.close);
      api.lista = [fixadas.first];
      await tester.pumpWidget(coluna([fala('m9', 'oi')], fixadas: api.api, aoVivo: chegadas.stream));
      await tester.pump();
      await abrirPainel(tester);
      expect(find.byType(LinhaDaFixada), findsOneWidget);

      api.lista = fixadas;
      chegadas.add(mudouAFixacao('m2', fixada: true));
      await tester.pump();
      await tester.pump();

      expect(api.leituras, 2);
      expect(find.byType(LinhaDaFixada), findsNWidgets(2));
    });

    testWidgets('aviso de outro canal ou de outro tipo não faz ler de novo', (tester) async {
      final chegadas = StreamController<MensagemAoVivo>.broadcast();
      addTearDown(chegadas.close);
      api.lista = fixadas;
      await tester.pumpWidget(coluna([fala('m9', 'oi')], fixadas: api.api, aoVivo: chegadas.stream));
      await tester.pump();
      await abrirPainel(tester);

      chegadas
        ..add(mudouAFixacao('m2', fixada: true, canal: 'c2'))
        ..add(chegou(fala('m3', 'nova')));
      await tester.pump();
      await tester.pump();

      expect(api.leituras, 1);
    });

    testWidgets('com o painel fechado a fixação ao vivo não lê a lista', (tester) async {
      final chegadas = StreamController<MensagemAoVivo>.broadcast();
      addTearDown(chegadas.close);
      await tester.pumpWidget(coluna([fala('m9', 'oi')], fixadas: api.api, aoVivo: chegadas.stream));
      await tester.pump();

      chegadas.add(mudouAFixacao('m2', fixada: true));
      await tester.pump();

      expect(api.leituras, 0);
    });

    testWidgets('fechar o painel para de acompanhar as fixações', (tester) async {
      final chegadas = StreamController<MensagemAoVivo>.broadcast();
      addTearDown(chegadas.close);
      api.lista = fixadas;
      await tester.pumpWidget(coluna([fala('m9', 'oi')], fixadas: api.api, aoVivo: chegadas.stream));
      await tester.pump();
      await abrirPainel(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      chegadas.add(mudouAFixacao('m2', fixada: true));
      await tester.pump();

      expect(api.leituras, 1);
    });
  });

  group('ir até a mensagem fixada', () {
    final recentes = [for (var i = 60; i < 100; i++) fala('m$i', 'texto $i', quando: hojeAs(8, i % 60))];
    final antigas = [for (var i = 0; i < 60; i++) fala('m$i', 'texto $i', quando: hojeAs(7, i))];
    final pedidos = <String>[];

    setUp(pedidos.clear);

    Future<PaginaDeMensagens> historico(String cursor) async {
      pedidos.add(cursor);
      return PaginaDeMensagens(mensagens: antigas);
    }

    bool? destacada(WidgetTester tester, String id) {
      final cartao = find.descendant(of: find.byKey(ValueKey(id)), matching: find.byType(CartaoDeMensagem));
      return cartao.evaluate().isEmpty ? null : tester.widget<CartaoDeMensagem>(cartao).destacada;
    }

    Future<void> chegar(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 1));
    }

    testWidgets('tocar numa fixada que já está carregada fecha o painel e a destaca, sem pedir mais nada', (
      tester,
    ) async {
      api.lista = [fala('m80', 'texto 80', autor: 'Beto')];
      await tester.pumpWidget(coluna(recentes, fixadas: api.api, anteriores: historico, proxima: 'p1'));
      await chegar(tester);
      await abrirPainel(tester);

      await tester.tap(find.byType(LinhaDaFixada));
      await chegar(tester);

      expect(find.text('Mensagens fixadas'), findsNothing);
      expect(destacada(tester, 'm80'), isTrue);
      expect(pedidos, isEmpty);
    });

    testWidgets('tocar numa fixada que está nas páginas antigas pede o histórico até achar e a destaca', (
      tester,
    ) async {
      api.lista = [fala('m10', 'texto 10', autor: 'Beto')];
      await tester.pumpWidget(coluna(recentes, fixadas: api.api, anteriores: historico, proxima: 'p1'));
      await chegar(tester);
      await abrirPainel(tester);

      await tester.tap(find.byType(LinhaDaFixada));
      await chegar(tester);

      expect(pedidos, ['p1']);
      expect(destacada(tester, 'm10'), isTrue);
    });

    testWidgets('tocar na segunda linha leva à segunda mensagem, não à primeira', (tester) async {
      api.lista = [fala('m80', 'texto 80', autor: 'Beto'), fala('m10', 'texto 10', autor: 'Caio')];
      await tester.pumpWidget(coluna(recentes, fixadas: api.api, anteriores: historico, proxima: 'p1'));
      await chegar(tester);
      await abrirPainel(tester);

      await tester.tap(find.byType(LinhaDaFixada).last);
      await chegar(tester);

      expect(destacada(tester, 'm10'), isTrue);
      expect(destacada(tester, 'm80'), isNot(isTrue));
    });

    testWidgets('fechar o painel sem escolher não destaca nada', (tester) async {
      api.lista = [fala('m80', 'texto 80', autor: 'Beto')];
      await tester.pumpWidget(coluna(recentes, fixadas: api.api, anteriores: historico, proxima: 'p1'));
      await chegar(tester);
      await abrirPainel(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await chegar(tester);

      expect([for (var i = 60; i < 100; i++) destacada(tester, 'm$i')], everyElement(isNot(isTrue)));
    });

    testWidgets('trocar de conversa com o painel aberto e escolher depois não quebra', (tester) async {
      final presente = ValueNotifier(true);
      api.lista = [fala('m80', 'texto 80', autor: 'Beto')];
      await tester.pumpWidget(
        coluna(recentes, fixadas: api.api, anteriores: historico, proxima: 'p1', presente: presente),
      );
      await chegar(tester);
      await abrirPainel(tester);

      presente.value = false;
      await tester.pump();
      await tester.tap(find.byType(LinhaDaFixada));
      await chegar(tester);

      expect(tester.takeException(), isNull);
      expect(pedidos, isEmpty);
    });
  });
}
