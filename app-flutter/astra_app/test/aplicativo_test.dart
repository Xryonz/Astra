import 'dart:async';

import 'package:astra_app/ao_vivo.dart' show AoVivo;
import 'package:astra_app/aplicativo.dart';
import 'package:astra_app/edicao_do_perfil.dart' show EdicaoDoPerfil;
import 'package:astra_app/preferencias.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, PresencaAoVivo;
import 'package:astra_app/src/rust/api/constelacoes.dart' show Constelacao;
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show PerfilEditavel;
import 'package:astra_app/src/rust/api/perfil_ao_vivo.dart' show PerfilAoVivo;
import 'package:astra_app/src/rust/api/preferencias.dart' show Densidade, PlanoDeFundo, Preferencias, TamanhoDaFonte;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso, Usuario;
import 'package:astra_app/src/rust/api/voz.dart' show EstadoDaVoz;
import 'package:astra_app/src/rust/api/voz_ao_vivo.dart' show PresencaDeVoz;
import 'package:astra_app/voz.dart' show Voz;
import 'package:astra_ui/astra_ui.dart'
    show
        Botao,
        CampoDeEstrelas,
        Cores,
        ItemDaBarra,
        ItemDeLista,
        LinhaDeChave,
        LinhaDeOpcoes,
        PainelDeAbas,
        Tema,
        TemaNoContexto;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';
import 'apoio/toque.dart';
import 'tela_inicial_test.dart' show perfilDeAna, semEdicaoDoPerfil;

const pessoa = Usuario(id: 'u1', username: 'pessoa', nomeDeExibicao: 'Pessoa de Teste');

class NucleoFalso {
  Usuario? aberta;
  Usuario? restauravel;
  EdicaoDoPerfil edicaoDoPerfil = semEdicaoDoPerfil;
  ErroDeAcesso? erroAoEntrar;
  Completer<void>? esperaDaRestauracao;
  final encerramentos = StreamController<void>.broadcast(sync: true);
  var saidas = 0;
  Future<List<Constelacao>> Function() listaDeConstelacoes = () async => [];
  var preferenciasNoDisco = preferenciasPadrao;
  final gravacoes = <Preferencias>[];
  Future<void> Function() esperaDaGravacao = () async {};
  Object? erroAoGravar;
  var adocoesDoTema = 0;
  Future<bool> Function() adocaoDoTema = () async => false;
  final temasEnviados = <(String, String)>[];
  Object? erroAoEnviarTema;

  Future<bool> adotarTemaDaConta() {
    adocoesDoTema++;
    return adocaoDoTema();
  }

  Future<void> enviarTemaParaAConta({required String destaque, required String fundo}) async {
    temasEnviados.add((destaque, fundo));
    if (erroAoEnviarTema case final erro?) throw erro;
  }

  Preferencias carregarPreferencias() => preferenciasNoDisco;

  Future<void> definirPreferencias({required Preferencias novas}) async {
    gravacoes.add(novas);
    await esperaDaGravacao();
    if (erroAoGravar case final erro?) throw erro;
    preferenciasNoDisco = novas;
  }

  Future<DadosDaConta> obterConta() async => const DadosDaConta(
    usuario: 'ana',
    email: 'ana@exemplo.test',
    emailVerificado: true,
    criadoEm: '2026-03-15T12:00:00.000Z',
  );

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
    listarConstelacoes: () => listaDeConstelacoes(),
    obterConta: obterConta,
    edicaoDoPerfil: edicaoDoPerfil,
    versao: () => '0.1.0',
    carregarPreferencias: carregarPreferencias,
    definirPreferencias: definirPreferencias,
    adotarTemaDaConta: adotarTemaDaConta,
    enviarTemaParaAConta: enviarTemaParaAConta,
    aoVivo: AoVivo(
      iniciar: () => const Stream<MensagemAoVivo>.empty(),
      iniciarPresenca: () => const Stream<PresencaAoVivo>.empty(),
      iniciarPerfis: () => const Stream<PerfilAoVivo>.empty(),
      parar: () {},
      acompanhar: ({canal}) {},
    ),
    voz: Voz(
      lerPresenca: ({required canais}) async => const [],
      iniciarPresenca: () => const Stream<PresencaDeVoz>.empty(),
      iniciar: () => const Stream<EstadoDaVoz>.empty(),
      sair: () {},
    ),
  );
}

Finder get chaveDoMovimento => find.widgetWithText(LinhaDeChave, textosPt.configuracoesAcessibilidadeReduzirMovimento);

Finder get chaveDoContraste => find.widgetWithText(LinhaDeChave, textosPt.configuracoesAcessibilidadeAltoContraste);

void main() {
  setUpAll(prepararDatas);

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
    final semantica = tester.ensureSemantics();
    final nucleo = NucleoFalso()..restauravel = pessoa;
    await tester.pumpWidget(nucleo.aplicativo());
    await tester.pump();

    expect(find.bySemanticsLabel('Conectado como Pessoa de Teste'), findsOneWidget);
    expect(find.text('E-mail'), findsNothing);
    semantica.dispose();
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
    expect(find.text('Sair'), findsOneWidget);

    await tester.tap(find.text('Sair'));
    await tester.pump();
    expect(nucleo.saidas, 1);
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Sair'), findsNothing);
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
    expect(find.text('Sair'), findsOneWidget);

    nucleo.aberta = null;
    nucleo.encerramentos.add(null);
    await tester.pump();

    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Sair'), findsNothing);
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

  testWidgets('depois de entrar a tela inicial mostra as constelações da pessoa', (tester) async {
    final semantica = tester.ensureSemantics();
    final nucleo = NucleoFalso()
      ..restauravel = pessoa
      ..listaDeConstelacoes = () async => [
        const Constelacao(id: 'c1', nome: 'Órbita', membros: 4, online: 2, grupos: []),
      ];
    await tester.pumpWidget(nucleo.aplicativo());
    await tester.pump();
    await tester.pump();

    expect(
      find.bySemanticsLabel('Órbita, 4 membros · 2 online, toque de novo para ver os membros'),
      findsOneWidget,
    );
    semantica.dispose();
  });

  testWidgets('sessão encerrada com a lista ainda carregando volta para a entrada sem erro', (tester) async {
    final espera = Completer<List<Constelacao>>();
    final nucleo = NucleoFalso()
      ..restauravel = pessoa
      ..listaDeConstelacoes = () => espera.future;
    await tester.pumpWidget(nucleo.aplicativo());
    await tester.pump();
    expect(find.text('Carregando constelações…'), findsOneWidget);

    nucleo.aberta = null;
    nucleo.encerramentos.add(null);
    await tester.pump();
    espera.completeError(ErroDeAcesso.credenciais);
    await tester.pump();

    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Carregando constelações…'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('salvar um nome novo no perfil troca o nome conectado na barra, sem entrar de novo', (tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantica = tester.ensureSemantics();
    final nucleo = NucleoFalso()..restauravel = pessoa;
    final envios = <PerfilEditavel>[];
    nucleo.edicaoDoPerfil = EdicaoDoPerfil(
      obter: () async => perfilDeAna,
      salvar: ({required original, required novo}) async {
        envios.add(novo);
        nucleo.aberta = Usuario(id: pessoa.id, username: pessoa.username, nomeDeExibicao: novo.nome);
        return novo;
      },
    );
    await tester.pumpWidget(nucleo.aplicativo());
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Conectado como Pessoa de Teste'), findsOneWidget);

    await tester.tap(find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == 'Configurações'));
    await tester.pumpAndSettle();
    final campoDoNome = find.descendant(of: find.byType(PainelDeAbas), matching: find.byType(EditableText)).first;
    await tester.tap(campoDoNome);
    await tester.enterText(campoDoNome, 'Ana Costa');
    await tester.pump();
    await tocarVisivel(tester, find.widgetWithText(Botao, textosPt.configuracoesPerfilSalvar));
    await tester.pumpAndSettle();

    expect(envios.single.nome, 'Ana Costa');
    expect(find.bySemanticsLabel('Conectado como Ana Costa'), findsOneWidget);
    expect(find.bySemanticsLabel('Conectado como Pessoa de Teste'), findsNothing);
    expect(find.text(textosPt.configuracoesPerfilSalvo), findsOneWidget);
    semantica.dispose();
  });

  group('acessibilidade', () {
    final ligada = preferenciasPadrao.com(reduzirMovimento: true);
    final desligada = preferenciasPadrao;
    final configuracoes = find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == 'Configurações');

    bool semAnimacoes(WidgetTester tester, Finder dentro) => MediaQuery.disableAnimationsOf(tester.element(dentro));

    Future<void> abrirAcessibilidade(WidgetTester tester, NucleoFalso nucleo) async {
      await tester.pumpWidget(nucleo.aplicativo());
      await tester.pumpAndSettle();
      await tester.tap(configuracoes);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(PainelDeAbas), matching: find.byType(ItemDeLista)).at(3));
      await tester.pumpAndSettle();
    }

    Future<void> alternar(WidgetTester tester) async {
      await tester.tap(find.text(textosPt.configuracoesAcessibilidadeReduzirMovimento));
      await tester.pump();
    }

    bool chaveLigada(WidgetTester tester) => tester.widget<LinhaDeChave>(chaveDoMovimento).ligada;

    NucleoFalso dentro() => NucleoFalso()..restauravel = pessoa;

    testWidgets('sem preferência e sem ajuste do sistema o aplicativo anima', (tester) async {
      final nucleo = NucleoFalso()..esperaDaRestauracao = Completer<void>();
      await tester.pumpWidget(nucleo.aplicativo());

      expect(semAnimacoes(tester, find.text('Conectando…')), isFalse);
    });

    testWidgets('a preferência gravada como ligada faz o aplicativo nascer sem animações', (tester) async {
      final nucleo = NucleoFalso()
        ..esperaDaRestauracao = Completer<void>()
        ..preferenciasNoDisco = preferenciasPadrao.com(reduzirMovimento: true);
      await tester.pumpWidget(nucleo.aplicativo());

      expect(semAnimacoes(tester, find.text('Conectando…')), isTrue);
    });

    testWidgets('o ajuste de movimento do sistema continua valendo com a preferência desligada', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final nucleo = NucleoFalso()..esperaDaRestauracao = Completer<void>();
      await tester.pumpWidget(nucleo.aplicativo());

      expect(semAnimacoes(tester, find.text('Conectando…')), isTrue);
    });

    testWidgets('a aba Acessibilidade mostra a chave como está no disco', (tester) async {
      final nucleo = dentro()..preferenciasNoDisco = preferenciasPadrao.com(reduzirMovimento: true);
      await abrirAcessibilidade(tester, nucleo);

      expect(chaveLigada(tester), isTrue);
    });

    testWidgets('ligar a chave grava e tira as animações do aplicativo inteiro', (tester) async {
      final nucleo = dentro();
      await abrirAcessibilidade(tester, nucleo);
      expect(semAnimacoes(tester, chaveDoMovimento), isFalse);

      await alternar(tester);
      await tester.pump();

      expect(nucleo.gravacoes, [ligada]);
      expect(nucleo.preferenciasNoDisco.reduzirMovimento, isTrue);
      expect(chaveLigada(tester), isTrue);
      expect(semAnimacoes(tester, chaveDoMovimento), isTrue);
    });

    testWidgets('desligar a chave devolve as animações', (tester) async {
      final nucleo = dentro()..preferenciasNoDisco = preferenciasPadrao.com(reduzirMovimento: true);
      await abrirAcessibilidade(tester, nucleo);

      await alternar(tester);
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes, [desligada]);
      expect(chaveLigada(tester), isFalse);
      expect(semAnimacoes(tester, chaveDoMovimento), isFalse);
    });

    testWidgets('a chave muda na hora, antes de a gravação terminar', (tester) async {
      final fim = Completer<void>();
      final nucleo = dentro()..esperaDaGravacao = () => fim.future;
      await abrirAcessibilidade(tester, nucleo);

      await alternar(tester);

      expect(chaveLigada(tester), isTrue);
      expect(semAnimacoes(tester, chaveDoMovimento), isTrue);
      expect(nucleo.preferenciasNoDisco.reduzirMovimento, isFalse);
      fim.complete();
      await tester.pumpAndSettle();
      expect(nucleo.preferenciasNoDisco.reduzirMovimento, isTrue);
    });

    testWidgets('se a gravação falha, a chave volta ao que está no disco', (tester) async {
      final nucleo = dentro()..erroAoGravar = StateError('disco cheio');
      await abrirAcessibilidade(tester, nucleo);

      await alternar(tester);
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes, [ligada]);
      expect(chaveLigada(tester), isFalse);
      expect(semAnimacoes(tester, chaveDoMovimento), isFalse);
      expect(tester.takeException(), isNull);
    });

    Future<void> alternarContraste(WidgetTester tester) async {
      await tester.tap(find.text(textosPt.configuracoesAcessibilidadeAltoContraste));
      await tester.pump();
    }

    bool contrasteLigado(WidgetTester tester) => tester.widget<LinhaDeChave>(chaveDoContraste).ligada;

    Tema temaDe(WidgetTester tester, Finder dentro) => tester.element(dentro).tema;

    Color? corDoTexto(WidgetTester tester, String texto) => tester.widget<Text>(find.text(texto)).style?.color;

    testWidgets('sem preferência o aplicativo nasce com o tema de fábrica', (tester) async {
      final nucleo = NucleoFalso()..esperaDaRestauracao = Completer<void>();
      await tester.pumpWidget(nucleo.aplicativo());

      expect(temaDe(tester, find.text('Conectando…')), equals(Tema.fabrica));
    });

    testWidgets('o contraste gravado como ligado faz o aplicativo nascer com o tema de alto contraste', (tester) async {
      final nucleo = NucleoFalso()
        ..esperaDaRestauracao = Completer<void>()
        ..preferenciasNoDisco = preferenciasPadrao.com(altoContraste: true);
      await tester.pumpWidget(nucleo.aplicativo());

      expect(temaDe(tester, find.text('Conectando…')), equals(Tema.altoContraste));
    });

    testWidgets('a aba mostra o contraste como está no disco', (tester) async {
      final nucleo = dentro()..preferenciasNoDisco = preferenciasPadrao.com(altoContraste: true);
      await abrirAcessibilidade(tester, nucleo);

      expect(contrasteLigado(tester), isTrue);
      expect(chaveLigada(tester), isFalse);
    });

    testWidgets('ligar o alto contraste grava o conjunto e troca o tema do aplicativo inteiro', (tester) async {
      final nucleo = dentro();
      await abrirAcessibilidade(tester, nucleo);
      expect(temaDe(tester, chaveDoContraste), equals(Tema.fabrica));
      expect(corDoTexto(tester, textosPt.configuracoesAcessibilidadeAltoContraste), Cores.text1);

      await alternarContraste(tester);
      await tester.pump();

      expect(nucleo.gravacoes, [preferenciasPadrao.com(altoContraste: true)]);
      expect(nucleo.preferenciasNoDisco.altoContraste, isTrue);
      expect(contrasteLigado(tester), isTrue);
      expect(temaDe(tester, chaveDoContraste), equals(Tema.altoContraste));
      expect(temaDe(tester, configuracoes), equals(Tema.altoContraste));
      expect(corDoTexto(tester, textosPt.configuracoesAcessibilidadeAltoContraste), Cores.text1Alto);
    });

    testWidgets('desligar o alto contraste devolve o tema de fábrica', (tester) async {
      final nucleo = dentro()..preferenciasNoDisco = preferenciasPadrao.com(altoContraste: true);
      await abrirAcessibilidade(tester, nucleo);
      expect(temaDe(tester, chaveDoContraste), equals(Tema.altoContraste));

      await alternarContraste(tester);
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes, [preferenciasPadrao]);
      expect(contrasteLigado(tester), isFalse);
      expect(temaDe(tester, chaveDoContraste), equals(Tema.fabrica));
    });

    testWidgets('o contraste muda na hora, antes de a gravação terminar', (tester) async {
      final fim = Completer<void>();
      final nucleo = dentro()..esperaDaGravacao = () => fim.future;
      await abrirAcessibilidade(tester, nucleo);

      await alternarContraste(tester);

      expect(contrasteLigado(tester), isTrue);
      expect(temaDe(tester, chaveDoContraste), equals(Tema.altoContraste));
      expect(nucleo.preferenciasNoDisco.altoContraste, isFalse);
      fim.complete();
      await tester.pumpAndSettle();
      expect(nucleo.preferenciasNoDisco.altoContraste, isTrue);
    });

    testWidgets('se a gravação falha, o contraste volta ao que está no disco', (tester) async {
      final nucleo = dentro()..erroAoGravar = StateError('disco cheio');
      await abrirAcessibilidade(tester, nucleo);

      await alternarContraste(tester);
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes, [preferenciasPadrao.com(altoContraste: true)]);
      expect(contrasteLigado(tester), isFalse);
      expect(temaDe(tester, chaveDoContraste), equals(Tema.fabrica));
      expect(tester.takeException(), isNull);
    });

    testWidgets('ligar o contraste conserva o movimento, a fonte e a densidade do disco', (tester) async {
      final nucleo = dentro()
        ..preferenciasNoDisco = preferenciasPadrao.com(
          reduzirMovimento: true,
          tamanhoDaFonte: TamanhoDaFonte.grande,
          densidade: Densidade.espacosa,
        );
      await abrirAcessibilidade(tester, nucleo);

      await alternarContraste(tester);
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes, [
        preferenciasPadrao.com(
          reduzirMovimento: true,
          altoContraste: true,
          tamanhoDaFonte: TamanhoDaFonte.grande,
          densidade: Densidade.espacosa,
        ),
      ]);
    });

    TamanhoDaFonte fonteEscolhida(WidgetTester tester) =>
        tester.widget<LinhaDeOpcoes<TamanhoDaFonte>>(find.byType(LinhaDeOpcoes<TamanhoDaFonte>)).escolhida;

    Densidade densidadeEscolhida(WidgetTester tester) =>
        tester.widget<LinhaDeOpcoes<Densidade>>(find.byType(LinhaDeOpcoes<Densidade>)).escolhida;

    testWidgets('a aba mostra fonte e densidade como estão no disco', (tester) async {
      final nucleo = dentro()
        ..preferenciasNoDisco = preferenciasPadrao.com(
          tamanhoDaFonte: TamanhoDaFonte.maior,
          densidade: Densidade.compacta,
        );
      await abrirAcessibilidade(tester, nucleo);

      expect(fonteEscolhida(tester), TamanhoDaFonte.maior);
      expect(densidadeEscolhida(tester), Densidade.compacta);
    });

    testWidgets('escolher uma fonte grava o conjunto inteiro e guarda o movimento e a densidade', (tester) async {
      final nucleo = dentro()
        ..preferenciasNoDisco = preferenciasPadrao.com(reduzirMovimento: true, densidade: Densidade.espacosa);
      await abrirAcessibilidade(tester, nucleo);

      await tester.tap(find.text('Maior'));
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes, [
        preferenciasPadrao.com(
          reduzirMovimento: true,
          altoContraste: false,
          tamanhoDaFonte: TamanhoDaFonte.maior,
          densidade: Densidade.espacosa,
        ),
      ]);
      expect(nucleo.preferenciasNoDisco.tamanhoDaFonte, TamanhoDaFonte.maior);
    });

    testWidgets('escolher uma densidade grava o conjunto inteiro e guarda a fonte', (tester) async {
      final nucleo = dentro()..preferenciasNoDisco = preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.pequena);
      await abrirAcessibilidade(tester, nucleo);

      await tester.tap(find.text('Compacta'));
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes, [
        preferenciasPadrao.com(
          reduzirMovimento: false,
          altoContraste: false,
          tamanhoDaFonte: TamanhoDaFonte.pequena,
          densidade: Densidade.compacta,
        ),
      ]);
    });

    testWidgets('a escolha vale na hora, antes de a gravação terminar', (tester) async {
      final fim = Completer<void>();
      final nucleo = dentro()..esperaDaGravacao = () => fim.future;
      await abrirAcessibilidade(tester, nucleo);

      await tester.tap(find.text('Grande'));
      await tester.pump();

      expect(fonteEscolhida(tester), TamanhoDaFonte.grande);
      expect(
        PreferenciasDoAplicativo.of(tester.element(find.byType(PainelDeAbas))).tamanhoDaFonte,
        TamanhoDaFonte.grande,
      );
      expect(nucleo.preferenciasNoDisco.tamanhoDaFonte, TamanhoDaFonte.padrao);
      fim.complete();
      await tester.pumpAndSettle();
      expect(nucleo.preferenciasNoDisco.tamanhoDaFonte, TamanhoDaFonte.grande);
    });

    testWidgets('se a gravação falha, as opções voltam ao que está no disco', (tester) async {
      final nucleo = dentro()..erroAoGravar = StateError('disco cheio');
      await abrirAcessibilidade(tester, nucleo);

      await tester.tap(find.text('Espaçosa'));
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes.length, 1);
      expect(densidadeEscolhida(tester), Densidade.confortavel);
      expect(PreferenciasDoAplicativo.of(tester.element(find.byType(PainelDeAbas))), preferenciasPadrao);
      expect(tester.takeException(), isNull);
    });

    testWidgets('três trocas seguidas gravam na ordem e cada uma parte da anterior', (tester) async {
      final primeira = Completer<void>();
      var chamadas = 0;
      final nucleo = dentro()..esperaDaGravacao = () => ++chamadas == 1 ? primeira.future : Future<void>.value();
      await abrirAcessibilidade(tester, nucleo);

      await tester.tap(find.text('Maior'));
      await tester.pump();
      await tester.tap(find.text('Compacta'));
      await tester.pump();
      await alternar(tester);

      expect(nucleo.gravacoes.length, 1);
      primeira.complete();
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes, [
        preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.maior),
        preferenciasPadrao.com(tamanhoDaFonte: TamanhoDaFonte.maior, densidade: Densidade.compacta),
        preferenciasPadrao.com(
          reduzirMovimento: true,
          altoContraste: false,
          tamanhoDaFonte: TamanhoDaFonte.maior,
          densidade: Densidade.compacta,
        ),
      ]);
      expect(nucleo.preferenciasNoDisco, nucleo.gravacoes.last);
    });

    testWidgets('duas trocas seguidas gravam na ordem em que foram feitas, uma de cada vez', (tester) async {
      final primeira = Completer<void>();
      var chamadas = 0;
      final nucleo = dentro()..esperaDaGravacao = () => ++chamadas == 1 ? primeira.future : Future<void>.value();
      await abrirAcessibilidade(tester, nucleo);

      await alternar(tester);
      await alternar(tester);

      expect(nucleo.gravacoes, [ligada]);
      primeira.complete();
      await tester.pumpAndSettle();
      expect(nucleo.gravacoes, [ligada, desligada]);
      expect(nucleo.preferenciasNoDisco.reduzirMovimento, isFalse);
    });
  });

  group('aparência', () {
    final configuracoes = find.byWidgetPredicate((item) => item is ItemDaBarra && item.rotulo == 'Configurações');
    final solar = preferenciasPadrao.com(destaque: 'gold', fundo: 'void');

    NucleoFalso dentro() => NucleoFalso()..restauravel = pessoa;

    Future<void> abrirAparencia(WidgetTester tester, NucleoFalso nucleo) async {
      await tester.pumpWidget(nucleo.aplicativo());
      await tester.pumpAndSettle();
      await tester.tap(configuracoes);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(PainelDeAbas), matching: find.byType(ItemDeLista)).at(2));
      await tester.pumpAndSettle();
    }

    Tema temaDe(WidgetTester tester, Finder dentro) => tester.element(dentro).tema;

    String? marcado(WidgetTester tester) =>
        tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>)).groupValue;

    Future<void> escolherSolar(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Solar'));
      await tester.tap(find.text('Solar'));
      await tester.pump();
    }

    testWidgets('o par gravado faz o aplicativo nascer com o tema derivado dele', (tester) async {
      final nucleo = NucleoFalso()
        ..esperaDaRestauracao = Completer<void>()
        ..preferenciasNoDisco = solar;
      await tester.pumpWidget(nucleo.aplicativo());

      expect(temaDe(tester, find.text('Conectando…')), Tema.derivar(destaque: 'gold', fundo: 'void'));
      expect(temaDe(tester, find.text('Conectando…')), isNot(Tema.fabrica));
    });

    testWidgets('a aba marca o tema que está no disco', (tester) async {
      await abrirAparencia(tester, dentro()..preferenciasNoDisco = solar);

      expect(marcado(tester), 'solar');
    });

    testWidgets('sem preferência o marcado é o Preto e branco, o tema de fábrica', (tester) async {
      await abrirAparencia(tester, dentro());

      expect(marcado(tester), 'preto-e-branco');
      expect(temaDe(tester, find.text('Solar')), equals(Tema.fabrica));
    });

    testWidgets('escolher um tema grava o conjunto e troca o tema do aplicativo inteiro', (tester) async {
      final nucleo = dentro();
      await abrirAparencia(tester, nucleo);

      await escolherSolar(tester);
      await tester.pump();

      expect(nucleo.gravacoes, [solar]);
      expect(nucleo.preferenciasNoDisco, solar);
      expect(marcado(tester), 'solar');
      expect(temaDe(tester, find.text('Solar')), Tema.derivar(destaque: 'gold', fundo: 'void'));
      expect(temaDe(tester, configuracoes), Tema.derivar(destaque: 'gold', fundo: 'void'));
    });

    testWidgets('o tema muda na hora, antes de a gravação terminar', (tester) async {
      final fim = Completer<void>();
      final nucleo = dentro()..esperaDaGravacao = () => fim.future;
      await abrirAparencia(tester, nucleo);

      await escolherSolar(tester);

      expect(marcado(tester), 'solar');
      expect(temaDe(tester, find.text('Solar')), Tema.derivar(destaque: 'gold', fundo: 'void'));
      expect(nucleo.preferenciasNoDisco, preferenciasPadrao);
      fim.complete();
      await tester.pumpAndSettle();
      expect(nucleo.preferenciasNoDisco, solar);
    });

    testWidgets('se a gravação falha, o tema volta ao que está no disco', (tester) async {
      final nucleo = dentro()..erroAoGravar = StateError('disco cheio');
      await abrirAparencia(tester, nucleo);

      await escolherSolar(tester);
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes, [solar]);
      expect(marcado(tester), 'preto-e-branco');
      expect(temaDe(tester, find.text('Solar')), equals(Tema.fabrica));
      expect(tester.takeException(), isNull);
    });

    testWidgets('escolher Estrelas põe o céu atrás do aplicativo sem fechar a tela, e Liso o tira', (tester) async {
      final nucleo = dentro();
      await abrirAparencia(tester, nucleo);
      expect(find.byType(CampoDeEstrelas), findsNothing);

      await tocarVisivel(tester, find.text('Estrelas'));
      await tester.pump();

      expect(find.byType(CampoDeEstrelas), findsOneWidget);
      expect(find.byType(PainelDeAbas), findsOneWidget);
      expect(nucleo.gravacoes, [preferenciasPadrao.com(planoDeFundo: PlanoDeFundo.estrelas)]);

      await tocarVisivel(tester, find.text('Liso'));
      await tester.pump();

      expect(find.byType(CampoDeEstrelas), findsNothing);
      expect(find.byType(PainelDeAbas), findsOneWidget);
      expect(nucleo.preferenciasNoDisco, preferenciasPadrao);
    });

    testWidgets('o fundo gravado faz o aplicativo nascer com as estrelas', (tester) async {
      final nucleo = dentro()..preferenciasNoDisco = preferenciasPadrao.com(planoDeFundo: PlanoDeFundo.estrelas);
      await tester.pumpWidget(nucleo.aplicativo());
      await tester.pump();

      expect(find.byType(CampoDeEstrelas), findsOneWidget);
    });

    testWidgets('o tema escolhido e o alto contraste valem juntos, em qualquer ordem', (tester) async {
      final nucleo = dentro()..preferenciasNoDisco = preferenciasPadrao.com(altoContraste: true);
      await abrirAparencia(tester, nucleo);
      expect(temaDe(tester, find.text('Solar')), equals(Tema.altoContraste));

      await escolherSolar(tester);
      await tester.pumpAndSettle();

      expect(nucleo.gravacoes, [solar.com(altoContraste: true)]);
      expect(
        temaDe(tester, find.text('Solar')),
        Tema.derivar(destaque: 'gold', fundo: 'void', altoContraste: true),
      );
    });

    testWidgets('escolher um tema conserva o movimento, o contraste, a fonte e a densidade do disco', (tester) async {
      final nucleo = dentro()
        ..preferenciasNoDisco = preferenciasPadrao.com(
          reduzirMovimento: true,
          altoContraste: true,
          tamanhoDaFonte: TamanhoDaFonte.maior,
          densidade: Densidade.compacta,
        );
      await abrirAparencia(tester, nucleo);

      await escolherSolar(tester);
      await tester.pumpAndSettle();

      expect(
        nucleo.gravacoes,
        [
          preferenciasPadrao.com(
            reduzirMovimento: true,
            altoContraste: true,
            tamanhoDaFonte: TamanhoDaFonte.maior,
            densidade: Densidade.compacta,
            destaque: 'gold',
            fundo: 'void',
          ),
        ],
      );
    });

    testWidgets('ao entrar pede o tema da conta uma vez e adota o que ela trouxer', (tester) async {
      final nucleo = dentro();
      nucleo.adocaoDoTema = () async {
        nucleo.preferenciasNoDisco = solar;
        return true;
      };
      await tester.pumpWidget(nucleo.aplicativo());
      await tester.pumpAndSettle();

      expect(nucleo.adocoesDoTema, 1);
      expect(temaDe(tester, configuracoes), Tema.derivar(destaque: 'gold', fundo: 'void'));
      expect(nucleo.temasEnviados, isEmpty);
    });

    testWidgets('se a conta não trouxe tema novo, o tema do aparelho fica como estava', (tester) async {
      final nucleo = dentro();
      await tester.pumpWidget(nucleo.aplicativo());
      await tester.pumpAndSettle();

      expect(nucleo.adocoesDoTema, 1);
      expect(temaDe(tester, configuracoes), equals(Tema.fabrica));
    });

    testWidgets('sem sessão não pede o tema da conta', (tester) async {
      final nucleo = NucleoFalso();
      await tester.pumpWidget(nucleo.aplicativo());
      await tester.pumpAndSettle();

      expect(nucleo.adocoesDoTema, 0);
    });

    testWidgets('falha ao ler o tema da conta não derruba o aplicativo nem muda o tema', (tester) async {
      final nucleo = dentro()..adocaoDoTema = () async => throw StateError('sem rede');
      await tester.pumpWidget(nucleo.aplicativo());
      await tester.pumpAndSettle();

      expect(find.text('Conectando…'), findsNothing);
      expect(temaDe(tester, configuracoes), equals(Tema.fabrica));
      expect(tester.takeException(), isNull);
    });

    testWidgets('escolher um tema manda o par para a conta', (tester) async {
      final nucleo = dentro();
      await abrirAparencia(tester, nucleo);

      await escolherSolar(tester);
      await tester.pumpAndSettle();

      expect(nucleo.temasEnviados, [('gold', 'void')]);
    });

    testWidgets('mudar só o fundo da janela não manda nada para a conta', (tester) async {
      final nucleo = dentro();
      await abrirAparencia(tester, nucleo);

      await tocarVisivel(tester, find.text('Estrelas'));
      await tester.pump();

      expect(nucleo.gravacoes, hasLength(1));
      expect(nucleo.temasEnviados, isEmpty);
    });

    testWidgets('se o envio falha, o tema escolhido continua no aparelho', (tester) async {
      final nucleo = dentro()..erroAoEnviarTema = StateError('sem rede');
      await abrirAparencia(tester, nucleo);

      await escolherSolar(tester);
      await tester.pumpAndSettle();

      expect(nucleo.temasEnviados, [('gold', 'void')]);
      expect(nucleo.preferenciasNoDisco, solar);
      expect(marcado(tester), 'solar');
      expect(tester.takeException(), isNull);
    });
  });
}
