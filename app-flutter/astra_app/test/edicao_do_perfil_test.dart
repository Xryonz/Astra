import 'dart:async';

import 'package:astra_app/api_do_seletor.dart' show EmojisDoSeletor;
import 'package:astra_app/configuracoes/erros_do_perfil.dart';
import 'package:astra_app/edicao_do_perfil.dart';
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show PerfilEditavel;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart' show Botao;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';
import 'apoio/toque.dart';
import 'configuracoes_test.dart' show aba, painel;
import 'tela_inicial_test.dart' show perfilDeAna;

typedef Envio = ({PerfilEditavel original, PerfilEditavel novo});

class EdicaoDeTeste {
  EdicaoDeTeste({this.carregado = perfilDeAna});

  PerfilEditavel carregado;
  var leituras = 0;
  final envios = <Envio>[];
  Completer<void>? espera;
  Object? erroAoLer;
  Object? erroAoSalvar;

  EdicaoDoPerfil get fachada => EdicaoDoPerfil(obter: _obter, salvar: _salvar);

  Future<PerfilEditavel> _obter() async {
    leituras++;
    if (erroAoLer case final erro?) throw erro;
    return carregado;
  }

  Future<PerfilEditavel> _salvar({required PerfilEditavel original, required PerfilEditavel novo}) async {
    envios.add((original: original, novo: novo));
    await espera?.future;
    if (erroAoSalvar case final erro?) throw erro;
    return PerfilEditavel(
      nome: novo.nome.trim(),
      pronomes: novo.pronomes.trim(),
      sobreMim: novo.sobreMim.trim(),
      recado: novo.recado?.trim(),
      emojiDoRecado: novo.emojiDoRecado,
      cor: novo.cor?.trim(),
    );
  }
}

Finder get campos => find.byType(EditableText);

String textoDoCampo(WidgetTester tester, int indice) => tester.widget<EditableText>(campos.at(indice)).controller.text;

Finder botao(String texto) => find.widgetWithText(Botao, texto);

bool ligado(WidgetTester tester, String texto) => tester.widget<Botao>(botao(texto)).aoToque != null;

Finder get salvar => botao(textosPt.configuracoesPerfilSalvar);

Finder get descartar => botao(textosPt.configuracoesPerfilDescartar);

Future<void> abrir(
  WidgetTester tester,
  EdicaoDeTeste edicao, {
  VoidCallback? aoSalvar,
  EmojisDoSeletor? emojis,
}) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    painel(edicaoDoPerfil: edicao.fachada, emojis: emojis, aoSalvarPerfil: aoSalvar ?? () {}),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> digitar(WidgetTester tester, int indice, String texto) async {
  await tocarVisivel(tester, campos.at(indice));
  await tester.enterText(campos.at(indice), texto);
  await tester.pump();
}

void main() {
  setUpAll(prepararDatas);

  group('abertura', () {
    testWidgets('o painel abre na aba Perfil com nome, pronomes e sobre mim preenchidos', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      expect(find.text(textosPt.configuracoesPerfilNome), findsOneWidget);
      expect(find.text(textosPt.configuracoesPerfilPronomes), findsOneWidget);
      expect(find.text(textosPt.configuracoesPerfilSobreMim), findsOneWidget);
      expect([for (var i = 0; i < 3; i++) textoDoCampo(tester, i)], ['Ana Souza', 'ela/dela', 'Gosto de café.']);
    });

    testWidgets('o perfil é pedido uma vez só, mesmo trocando de aba e voltando', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrir(tester, edicao);

      await tester.tap(aba.at(4));
      await tester.pump();
      await tester.tap(aba.at(0));
      await tester.pump();

      expect(edicao.leituras, 1);
      expect(campos, findsNWidgets(5));
    });

    testWidgets('enquanto carrega mostra o aviso e nenhum campo', (tester) async {
      final resposta = Completer<PerfilEditavel>();
      await tester.pumpWidget(
        painel(
          edicaoDoPerfil: EdicaoDoPerfil(obter: () => resposta.future, salvar: EdicaoDeTeste().fachada.salvar),
        ),
      );
      await tester.pump();

      expect(find.text(textosPt.configuracoesPerfilCarregando), findsOneWidget);
      expect(campos, findsNothing);

      resposta.complete(perfilDeAna);
      await tester.pump();
      await tester.pump();

      expect(find.text(textosPt.configuracoesPerfilCarregando), findsNothing);
      expect(campos, findsNWidgets(5));
    });

    testWidgets('falha ao carregar oferece tentar de novo e a segunda tentativa mostra os campos', (tester) async {
      final edicao = EdicaoDeTeste()..erroAoLer = ErroDeAcesso.semConexao;
      await abrir(tester, edicao);
      expect(find.text(textosPt.falhaTentarDeNovo), findsOneWidget);
      expect(campos, findsNothing);

      edicao.erroAoLer = null;
      await tester.tap(find.widgetWithText(Botao, textosPt.falhaTentarDeNovo));
      await tester.pump();
      await tester.pump();

      expect(edicao.leituras, 2);
      expect(textoDoCampo(tester, 0), 'Ana Souza');
    });

    testWidgets('espaços nas pontas do que veio do servidor somem do campo', (tester) async {
      final edicao = EdicaoDeTeste(
        carregado: const PerfilEditavel(nome: ' Ana ', pronomes: '', sobreMim: 'Oi.\n'),
      );
      await abrir(tester, edicao);

      expect([for (var i = 0; i < 3; i++) textoDoCampo(tester, i)], ['Ana', '', 'Oi.']);
    });

    testWidgets('o sobre mim tem várias linhas e os outros campos, uma', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      final editaveis = tester.widgetList<EditableText>(campos).toList();
      expect([for (final campo in editaveis) campo.maxLines], [1, 1, 8, 1, 1]);
      expect(editaveis[2].minLines, 4);
    });
  });

  group('rascunho', () {
    testWidgets('Salvar e Descartar começam desligados', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
      expect(ligado(tester, textosPt.configuracoesPerfilDescartar), isFalse);
    });

    testWidgets('mudar um campo liga os dois, e voltar ao valor salvo desliga', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      await digitar(tester, 0, 'Ana Costa');
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isTrue);
      expect(ligado(tester, textosPt.configuracoesPerfilDescartar), isTrue);

      await digitar(tester, 0, 'Ana Souza');
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
      expect(ligado(tester, textosPt.configuracoesPerfilDescartar), isFalse);
    });

    testWidgets('espaços nas pontas não contam como mudança', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      await digitar(tester, 0, '  Ana Souza ');

      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
    });

    testWidgets('o nome vazio desliga o Salvar mas deixa o Descartar', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      await digitar(tester, 0, '   ');

      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
      expect(ligado(tester, textosPt.configuracoesPerfilDescartar), isTrue);
    });

    testWidgets('passar do limite do nome desliga o Salvar e o contador diz o excesso', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      await digitar(tester, 0, 'a' * 65);

      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
      expect(find.bySemanticsLabel(textosPt.configuracoesPerfilExcede(1)), findsOneWidget);
    });

    testWidgets('exatamente no limite de cada campo o Salvar continua ligado', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      await digitar(tester, 0, 'a' * 64);
      await digitar(tester, 1, 'p' * 32);
      await digitar(tester, 2, 's' * 300);

      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isTrue);
    });

    testWidgets('passar do limite dos pronomes ou do sobre mim desliga o Salvar', (tester) async {
      await abrir(tester, EdicaoDeTeste());

      await digitar(tester, 1, 'p' * 33);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);

      await digitar(tester, 1, 'ela');
      await digitar(tester, 2, 's' * 301);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
    });

    testWidgets('Descartar devolve os três campos ao que foi salvo e desliga os botões', (tester) async {
      await abrir(tester, EdicaoDeTeste());
      await digitar(tester, 0, 'Outro');
      await digitar(tester, 1, '');
      await digitar(tester, 2, 'Nova vida.');

      await tocarVisivel(tester, descartar);
      await tester.pump();

      expect([for (var i = 0; i < 3; i++) textoDoCampo(tester, i)], ['Ana Souza', 'ela/dela', 'Gosto de café.']);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
      expect(ligado(tester, textosPt.configuracoesPerfilDescartar), isFalse);
    });

    testWidgets('o rascunho sobrevive à troca de aba', (tester) async {
      await abrir(tester, EdicaoDeTeste());
      await digitar(tester, 2, 'Texto ainda não salvo.');

      await tester.tap(aba.at(1));
      await tester.pump();
      expect(campos, findsNothing);
      await tester.tap(aba.at(0));
      await tester.pump();

      expect(textoDoCampo(tester, 2), 'Texto ainda não salvo.');
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isTrue);
    });
  });

  group('salvar', () {
    testWidgets('manda o original lido e o rascunho digitado, avisa o dono e mostra "Perfil salvo."', (tester) async {
      final edicao = EdicaoDeTeste();
      var avisos = 0;
      await abrir(tester, edicao, aoSalvar: () => avisos++);
      await digitar(tester, 0, 'Ana Costa');
      await digitar(tester, 1, '');

      await tocarVisivel(tester, salvar);
      await tester.pump();
      await tester.pump();

      expect(edicao.envios, hasLength(1));
      expect(edicao.envios.single.original, perfilDeAna);
      expect(
        edicao.envios.single.novo,
        const PerfilEditavel(nome: 'Ana Costa', pronomes: '', sobreMim: 'Gosto de café.', recado: '', cor: ''),
      );
      expect(avisos, 1);
      expect(find.text(textosPt.configuracoesPerfilSalvo), findsOneWidget);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
      expect(ligado(tester, textosPt.configuracoesPerfilDescartar), isFalse);
    });

    testWidgets('um segundo salvamento parte do que acabou de ser salvo', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrir(tester, edicao);
      await digitar(tester, 0, 'Ana Costa');
      await tocarVisivel(tester, salvar);
      await tester.pump();
      await tester.pump();

      await digitar(tester, 1, 'ela');
      await tocarVisivel(tester, salvar);
      await tester.pump();
      await tester.pump();

      expect(edicao.envios.last.original.nome, 'Ana Costa');
      expect(edicao.envios.last.novo.pronomes, 'ela');
    });

    testWidgets('digitar de novo apaga o aviso "Perfil salvo."', (tester) async {
      await abrir(tester, EdicaoDeTeste());
      await digitar(tester, 0, 'Ana Costa');
      await tocarVisivel(tester, salvar);
      await tester.pump();
      await tester.pump();
      expect(find.text(textosPt.configuracoesPerfilSalvo), findsOneWidget);

      await digitar(tester, 0, 'Ana Costa Lima');

      expect(find.text(textosPt.configuracoesPerfilSalvo), findsNothing);
    });

    testWidgets('tocar num campo sem mudar nada deixa o aviso "Perfil salvo."', (tester) async {
      await abrir(tester, EdicaoDeTeste());
      await digitar(tester, 0, 'Ana Costa');
      await tocarVisivel(tester, salvar);
      await tester.pump();
      await tester.pump();

      await tester.tap(campos.at(1));
      await tester.pump();

      expect(find.text(textosPt.configuracoesPerfilSalvo), findsOneWidget);
    });

    testWidgets('o que se digita durante o envio fica como rascunho, sem aviso de salvo e com o Salvar ligado', (
      tester,
    ) async {
      final edicao = EdicaoDeTeste()..espera = Completer<void>();
      await abrir(tester, edicao);
      await digitar(tester, 0, 'Ana Costa');
      await tocarVisivel(tester, salvar);
      await tester.pump();

      await digitar(tester, 1, 'ela');
      edicao.espera!.complete();
      await tester.pump();
      await tester.pump();

      expect(find.text(textosPt.configuracoesPerfilSalvo), findsNothing);
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isTrue);
    });

    testWidgets('Enter no campo do nome salva', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrir(tester, edicao);
      await digitar(tester, 0, 'Ana Costa');

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump();

      expect(edicao.envios, hasLength(1));
    });

    testWidgets('Enter com nada mudado ou nome vazio não manda nada', (tester) async {
      final edicao = EdicaoDeTeste();
      await abrir(tester, edicao);
      await tester.tap(campos.at(0));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      await tester.enterText(campos.at(0), '');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(edicao.envios, isEmpty);
    });

    testWidgets('durante o envio o Salvar fica desligado e um segundo toque não envia de novo', (tester) async {
      final edicao = EdicaoDeTeste()..espera = Completer<void>();
      await abrir(tester, edicao);
      await digitar(tester, 0, 'Ana Costa');

      await tocarVisivel(tester, salvar);
      await tester.pump();
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isFalse);
      expect(ligado(tester, textosPt.configuracoesPerfilDescartar), isFalse);
      await tocarVisivel(tester, salvar, warnIfMissed: false);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(edicao.envios, hasLength(1));
      edicao.espera!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text(textosPt.configuracoesPerfilSalvo), findsOneWidget);
    });

    testWidgets('fechar o painel com o envio no ar não quebra quando a resposta chega', (tester) async {
      final edicao = EdicaoDeTeste()..espera = Completer<void>();
      var avisos = 0;
      await abrir(tester, edicao, aoSalvar: () => avisos++);
      await digitar(tester, 0, 'Ana Costa');
      await tocarVisivel(tester, salvar);
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      edicao.espera!.complete();
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(avisos, 0);
    });
  });

  group('erro ao salvar', () {
    testWidgets('mostra o motivo, mantém o rascunho e deixa tentar de novo', (tester) async {
      final edicao = EdicaoDeTeste()..erroAoSalvar = ErroDeAcesso.semConexao;
      var avisos = 0;
      await abrir(tester, edicao, aoSalvar: () => avisos++);
      await digitar(tester, 0, 'Ana Costa');

      await tocarVisivel(tester, salvar);
      await tester.pump();
      await tester.pump();

      expect(find.text(mensagemDoErroDoPerfil(textosPt, ErroDeAcesso.semConexao)), findsOneWidget);
      expect(find.text(textosPt.configuracoesPerfilSalvo), findsNothing);
      expect(textoDoCampo(tester, 0), 'Ana Costa');
      expect(ligado(tester, textosPt.configuracoesPerfilSalvar), isTrue);
      expect(avisos, 0);

      edicao.erroAoSalvar = null;
      await tocarVisivel(tester, salvar);
      await tester.pump();
      await tester.pump();

      expect(edicao.envios, hasLength(2));
      expect(edicao.envios.last.original, perfilDeAna);
      expect(find.text(textosPt.configuracoesPerfilSalvo), findsOneWidget);
      expect(find.text(mensagemDoErroDoPerfil(textosPt, ErroDeAcesso.semConexao)), findsNothing);
    });

    testWidgets('o aviso de erro some quando o rascunho muda', (tester) async {
      final edicao = EdicaoDeTeste()..erroAoSalvar = ErroDeAcesso.servidor;
      await abrir(tester, edicao);
      await digitar(tester, 0, 'Ana Costa');
      await tocarVisivel(tester, salvar);
      await tester.pump();
      await tester.pump();
      expect(find.text(mensagemDoErroDoPerfil(textosPt, ErroDeAcesso.servidor)), findsOneWidget);

      await digitar(tester, 0, 'Ana Costa Lima');

      expect(find.text(mensagemDoErroDoPerfil(textosPt, ErroDeAcesso.servidor)), findsNothing);
    });

    testWidgets('o aviso de erro é uma região viva para o leitor de tela', (tester) async {
      final semantica = tester.ensureSemantics();
      final edicao = EdicaoDeTeste()..erroAoSalvar = ErroDeAcesso.servidor;
      await abrir(tester, edicao);
      await digitar(tester, 0, 'Ana Costa');
      await tocarVisivel(tester, salvar);
      await tester.pump();
      await tester.pump();

      final no = tester.getSemantics(find.text(mensagemDoErroDoPerfil(textosPt, ErroDeAcesso.servidor)));
      expect(no.flagsCollection.isLiveRegion, isTrue);
      semantica.dispose();
    });

    test('cada motivo tem o seu texto e o que não é erro de acesso cai no do servidor', () {
      final textos = {
        for (final erro in ErroDeAcesso.values) erro: mensagemDoErroDoPerfil(textosPt, erro),
      };

      expect(textos[ErroDeAcesso.dadosInvalidos], textosPt.configuracoesPerfilErroDadosInvalidos);
      expect(textos[ErroDeAcesso.credenciais], textosPt.configuracoesPerfilErroSessao);
      expect(textos[ErroDeAcesso.muitasTentativas], textosPt.configuracoesPerfilErroMuitas);
      expect(textos[ErroDeAcesso.semConexao], textosPt.entradaErroSemConexao);
      expect(textos[ErroDeAcesso.servidor], textosPt.entradaErroServidor);
      expect(textos[ErroDeAcesso.recusado], textosPt.entradaErroServidor);
      expect(mensagemDoErroDoPerfil(textosPt, StateError('x')), textosPt.entradaErroServidor);
    });
  });
}
