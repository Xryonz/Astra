import 'dart:async';
import 'dart:ui' as ui;

import 'package:astra_app/configuracoes/bloco_da_foto.dart' show BlocoDaFoto;
import 'package:astra_app/configuracoes/controle_do_perfil.dart' show ControleDoPerfil;
import 'package:astra_app/configuracoes/dialogo_da_foto.dart' show pedirRecorteDaFoto;
import 'package:astra_app/configuracoes/erros_da_foto.dart';
import 'package:astra_app/edicao_do_perfil.dart';
import 'package:astra_app/foto_do_perfil.dart';
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show PerfilEditavel;
import 'package:astra_app/src/rust/api/foto_de_perfil.dart' show ErroDaFoto, RecorteNaVista;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart'
    show AreaDeRecorte, AvatarDeInicial, Botao, BotaoIcone, Duracoes, VarianteDeBotao;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/textos_de_teste.dart';
import 'configuracoes_test.dart' show painel;

const enderecoNovo = 'http://exemplo.test/nova.webp';
const enderecoAntigo = 'http://exemplo.test/antiga.webp';
const caminhoEscolhido = '/imagens/foto.png';
const larguraDaOriginal = 400;
const alturaDaOriginal = 200;

typedef Envio = ({String caminho, RecorteNaVista vista});

class FotoDeTeste {
  FotoDeTeste(this.base);

  final ui.Image base;
  String? escolhida = caminhoEscolhido;
  Object? erroAoConferir;
  Object? erroAoPrever;
  Object? erroAoEnviar;
  Object? erroAoRemover;
  Completer<void>? esperaDoEnvio;
  final filtros = <String>[];
  final conferidos = <String>[];
  final previas = <PreviaDaFoto>[];
  final envios = <Envio>[];
  var remocoes = 0;

  FotoDoPerfil get fachada => FotoDoPerfil(
    escolher: (filtro) async {
      filtros.add(filtro);
      return escolhida;
    },
    conferir: ({required caminho}) async {
      conferidos.add(caminho);
      if (erroAoConferir case final erro?) throw erro;
    },
    previa: (caminho) async {
      if (erroAoPrever case final erro?) throw erro;
      final previa = PreviaDaFoto(
        imagem: base.clone(),
        tamanho: const Size(larguraDaOriginal + 0.0, alturaDaOriginal + 0.0),
      );
      previas.add(previa);
      return previa;
    },
    enviar: ({required caminho, required vista}) async {
      envios.add((caminho: caminho, vista: vista));
      await esperaDoEnvio?.future;
      if (erroAoEnviar case final erro?) throw erro;
      return enderecoNovo;
    },
    remover: () async {
      remocoes++;
      if (erroAoRemover case final erro?) throw erro;
    },
  );
}

Future<FotoDeTeste> prepararFoto(WidgetTester tester) async {
  final base = (await tester.runAsync(() => createTestImage(width: 40, height: 20)))!;
  return FotoDeTeste(base);
}

EdicaoDoPerfil edicaoCom(FotoDeTeste foto, {String? avatar}) => EdicaoDoPerfil(
  obter: () async =>
      PerfilEditavel(nome: 'Ana Souza', pronomes: 'ela/dela', sobreMim: 'Gosto de café.', avatar: avatar),
  salvar: ({required original, required novo}) async => novo,
  foto: foto.fachada,
);

Future<void> abrir(WidgetTester tester, FotoDeTeste foto, {String? avatar}) async {
  await tester.pumpWidget(painel(edicaoDoPerfil: edicaoCom(foto, avatar: avatar)));
  await tester.pump();
  await tester.pump();
}

Finder botao(String texto) => find.widgetWithText(Botao, texto);

Finder get trocar => botao(textosPt.configuracoesPerfilTrocarFoto);

Finder get remover => botao(textosPt.configuracoesPerfilRemoverFoto);

Finder get salvarDoDialogo => botao(textosPt.configuracoesPerfilSalvar).last;

Finder get cancelarDoDialogo => botao(textosPt.conversaCancelar);

Finder get dialogo => find.text(textosPt.configuracoesFotoTitulo);

Finder get area => find.byType(AreaDeRecorte);

Finder botaoDeZoom(String rotulo) =>
    find.byWidgetPredicate((widget) => widget is BotaoIcone && widget.rotulo == rotulo);

Finder get aproximar => botaoDeZoom(textosPt.configuracoesFotoAproximar);

Finder get afastar => botaoDeZoom(textosPt.configuracoesFotoAfastar);

String? fotoDoAvatar(WidgetTester tester) => tester.widget<AvatarDeInicial>(find.byType(AvatarDeInicial)).foto;

Future<void> assentar(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

Future<void> escolherFoto(WidgetTester tester) async {
  await tester.tap(trocar);
  await assentar(tester);
}

void main() {
  setUpAll(prepararDatas);

  group('o bloco da foto', () {
    testWidgets('sem foto: mostra a inicial, o botão de trocar e nenhum de remover', (tester) async {
      await abrir(tester, await prepararFoto(tester));

      expect(find.text(textosPt.configuracoesPerfilFoto), findsOneWidget);
      expect(fotoDoAvatar(tester), isNull);
      expect(trocar, findsOneWidget);
      expect(remover, findsNothing);
    });

    testWidgets('com foto: o avatar mostra a foto e aparece o botão de remover', (tester) async {
      await abrir(tester, await prepararFoto(tester), avatar: enderecoAntigo);

      expect(fotoDoAvatar(tester), enderecoAntigo);
      expect(remover, findsOneWidget);
    });

    testWidgets('o avatar é grande e animado, e só o remover é secundário', (tester) async {
      await abrir(tester, await prepararFoto(tester), avatar: enderecoAntigo);

      final avatar = tester.widget<AvatarDeInicial>(find.byType(AvatarDeInicial));
      expect(avatar.grande, isTrue);
      expect(avatar.animada, isTrue);
      expect(tester.widget<Botao>(remover).variante, VarianteDeBotao.secundario);
      expect(tester.widget<Botao>(trocar).variante, VarianteDeBotao.principal);
    });

    testWidgets('o aviso da foto é uma região viva para o leitor de tela', (tester) async {
      await abrir(tester, await prepararFoto(tester));

      final vivas = find.descendant(
        of: find.byType(BlocoDaFoto),
        matching: find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.liveRegion == true),
      );

      expect(vivas, findsOneWidget);
    });

    testWidgets('a inicial do avatar acompanha o nome que se digita', (tester) async {
      await abrir(tester, await prepararFoto(tester));

      expect(tester.widget<AvatarDeInicial>(find.byType(AvatarDeInicial)).nome, 'Ana Souza');
      await tester.enterText(find.byType(EditableText).first, 'Beto');
      await tester.pump();

      expect(tester.widget<AvatarDeInicial>(find.byType(AvatarDeInicial)).nome, 'Beto');
    });
  });

  group('trocar a foto', () {
    testWidgets('escolhe o arquivo com o rótulo do filtro, confere e abre o enquadramento', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto);

      await escolherFoto(tester);

      expect(foto.filtros, [textosPt.configuracoesPerfilFiltroDeImagens]);
      expect(foto.conferidos, [caminhoEscolhido]);
      expect(dialogo, findsOneWidget);
      expect(area, findsOneWidget);
      expect(foto.envios, isEmpty);
    });

    testWidgets('Salvar envia o enquadramento inicial e passa a mostrar a foto nova', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto);
      await escolherFoto(tester);

      await tester.tap(salvarDoDialogo);
      await assentar(tester);

      expect(foto.envios, [
        (
          caminho: caminhoEscolhido,
          vista: const RecorteNaVista(largura: larguraDaOriginal, altura: alturaDaOriginal, x: 100, y: 0, lado: 200),
        ),
      ]);
      expect(fotoDoAvatar(tester), enderecoNovo);
      expect(remover, findsOneWidget);
      expect(dialogo, findsNothing);
    });

    testWidgets('a área de enquadramento tem nome para o leitor de tela', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto);
      await escolherFoto(tester);

      expect(tester.widget<AreaDeRecorte>(area).rotulo, textosPt.configuracoesFotoEnquadramento);
    });

    testWidgets('o zoom pelos botões muda o enquadramento enviado', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto);
      await escolherFoto(tester);

      await tester.tap(aproximar);
      await tester.pump();
      await tester.tap(aproximar);
      await tester.pump();
      await tester.tap(salvarDoDialogo);
      await assentar(tester);

      expect(
        foto.envios.single.vista,
        const RecorteNaVista(largura: larguraDaOriginal, altura: alturaDaOriginal, x: 133, y: 33, lado: 133),
      );
    });

    testWidgets('o zoom mostra a porcentagem e os botões desligam nos limites', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto);
      await escolherFoto(tester);

      expect(find.text('100%'), findsOneWidget);
      expect(tester.widget<BotaoIcone>(afastar).aoToque, isNull);
      expect(tester.widget<BotaoIcone>(aproximar).aoToque, isNotNull);

      for (var i = 0; i < 12; i++) {
        await tester.tap(aproximar, warnIfMissed: false);
        await tester.pump();
      }

      expect(find.text('400%'), findsOneWidget);
      expect(tester.widget<BotaoIcone>(aproximar).aoToque, isNull);
      expect(tester.widget<BotaoIcone>(afastar).aoToque, isNotNull);
    });

    testWidgets('a área de enquadramento começa com o foco, e a seta mexe no recorte', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto);
      await escolherFoto(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.tap(salvarDoDialogo);
      await assentar(tester);

      expect(foto.envios.single.vista.x, greaterThan(100));
    });

    testWidgets('Cancelar não envia nada, solta a prévia e deixa a foto como estava', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto, avatar: enderecoAntigo);
      await escolherFoto(tester);

      await tester.tap(cancelarDoDialogo);
      await assentar(tester);

      expect(foto.envios, isEmpty);
      expect(fotoDoAvatar(tester), enderecoAntigo);
      expect(dialogo, findsNothing);
      expect(foto.previas.single.imagem.debugDisposed, isTrue);
    });

    testWidgets('Esc também cancela', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto);
      await escolherFoto(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await assentar(tester);

      expect(foto.envios, isEmpty);
      expect(dialogo, findsNothing);
    });

    testWidgets('depois de enviar a prévia também é solta', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto);
      await escolherFoto(tester);

      await tester.tap(salvarDoDialogo);
      await assentar(tester);

      expect(foto.previas.single.imagem.debugDisposed, isTrue);
    });

    testWidgets('fechar o seletor sem escolher nada não faz nada', (tester) async {
      final foto = await prepararFoto(tester);
      foto.escolhida = null;
      await abrir(tester, foto);

      await escolherFoto(tester);

      expect(foto.conferidos, isEmpty);
      expect(dialogo, findsNothing);
      expect(find.text(textosPt.configuracoesPerfilFotoOcupada), findsNothing);
      expect(tester.widget<Botao>(trocar).aoToque, isNotNull);
    });

    testWidgets('enquanto envia, o aviso aparece e os botões desligam', (tester) async {
      final foto = await prepararFoto(tester);
      foto.esperaDoEnvio = Completer<void>();
      await abrir(tester, foto, avatar: enderecoAntigo);
      await escolherFoto(tester);

      await tester.tap(salvarDoDialogo);
      await assentar(tester);

      expect(find.text(textosPt.configuracoesPerfilFotoOcupada), findsOneWidget);
      expect(tester.widget<Botao>(trocar).aoToque, isNull);
      expect(tester.widget<Botao>(remover).aoToque, isNull);
      expect(fotoDoAvatar(tester), enderecoAntigo);

      foto.esperaDoEnvio!.complete();
      await assentar(tester);

      expect(find.text(textosPt.configuracoesPerfilFotoOcupada), findsNothing);
      expect(tester.widget<Botao>(trocar).aoToque, isNotNull);
      expect(fotoDoAvatar(tester), enderecoNovo);
    });

    testWidgets('um segundo toque durante o envio não abre outro seletor', (tester) async {
      final foto = await prepararFoto(tester);
      foto.esperaDoEnvio = Completer<void>();
      await abrir(tester, foto);
      await escolherFoto(tester);
      await tester.tap(salvarDoDialogo);
      await assentar(tester);

      await tester.tap(trocar, warnIfMissed: false);
      await assentar(tester);

      expect(foto.filtros, hasLength(1));
      foto.esperaDoEnvio!.complete();
      await assentar(tester);
    });

    testWidgets('fechar o painel com o envio em andamento não dá erro', (tester) async {
      final foto = await prepararFoto(tester);
      foto.esperaDoEnvio = Completer<void>();
      await abrir(tester, foto);
      await escolherFoto(tester);
      await tester.tap(salvarDoDialogo);
      await assentar(tester);

      await tester.pumpWidget(const SizedBox());
      foto.esperaDoEnvio!.complete();
      await assentar(tester);

      expect(tester.takeException(), isNull);
    });
  });

  group('o controlador, sem a tela', () {
    const vista = RecorteNaVista(largura: larguraDaOriginal, altura: alturaDaOriginal, x: 100, y: 0, lado: 200);

    Future<RecorteNaVista?> aceitar(PreviaDaFoto previa) async => vista;

    Future<(FotoDeTeste, ControleDoPerfil)> preparar(WidgetTester tester) async {
      final foto = await prepararFoto(tester);
      final controle = ControleDoPerfil(edicao: edicaoCom(foto), aoSalvar: () {});
      await assentar(tester);
      return (foto, controle);
    }

    testWidgets('pedir a troca de novo enquanto uma corre não escolhe nem envia outra vez', (tester) async {
      final (foto, controle) = await preparar(tester);
      addTearDown(controle.dispose);
      foto.esperaDoEnvio = Completer<void>();

      final primeira = controle.trocarFoto(rotuloDoFiltro: 'Imagens', pedirRecorte: aceitar);
      await assentar(tester);
      final segunda = controle.trocarFoto(rotuloDoFiltro: 'Imagens', pedirRecorte: aceitar);
      await assentar(tester);
      foto.esperaDoEnvio!.complete();
      await assentar(tester);
      await Future.wait([primeira, segunda]);

      expect(foto.filtros, hasLength(1));
      expect(foto.envios, hasLength(1));
      expect(controle.fotoOcupada, isFalse);
    });

    testWidgets('fechar o painel durante o enquadramento não envia e ainda libera a prévia', (tester) async {
      final (foto, controle) = await preparar(tester);
      final resposta = Completer<RecorteNaVista?>();

      final troca = controle.trocarFoto(rotuloDoFiltro: 'Imagens', pedirRecorte: (_) => resposta.future);
      await assentar(tester);
      controle.dispose();
      resposta.complete(vista);
      await assentar(tester);
      await troca;

      expect(foto.envios, isEmpty);
      expect(foto.previas.single.imagem.debugDisposed, isTrue);
    });

    testWidgets('fechar o painel durante o envio não deixa o erro do envio no controlador', (tester) async {
      final (foto, controle) = await preparar(tester);
      foto.esperaDoEnvio = Completer<void>();
      foto.erroAoEnviar = ErroDaFoto.servidor;

      final troca = controle.trocarFoto(rotuloDoFiltro: 'Imagens', pedirRecorte: aceitar);
      await assentar(tester);
      expect(foto.envios, hasLength(1));
      controle.dispose();
      foto.esperaDoEnvio!.complete();
      await assentar(tester);
      await troca;

      expect(controle.erroDaFoto, isNull);
    });
  });

  group('o diálogo fechando, com animação ligada', () {
    Future<(Future<RecorteNaVista?>, PreviaDaFoto)> abrirDialogoComAnimacao(WidgetTester tester) async {
      final base = (await tester.runAsync(() => createTestImage(width: 40, height: 20)))!;
      final previa = PreviaDaFoto(
        imagem: base.clone(),
        tamanho: const Size(larguraDaOriginal + 0.0, alturaDaOriginal + 0.0),
      );
      late BuildContext contexto;
      await tester.pumpWidget(
        comTextos(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(size: Size(1000, 700)),
              child: Overlay.wrap(
                child: Builder(
                  builder: (context) {
                    contexto = context;
                    return const SizedBox();
                  },
                ),
              ),
            ),
          ),
        ),
      );
      final resposta = pedirRecorteDaFoto(contexto, previa);
      await tester.pump();
      await tester.pump(Duracoes.entradaDoDialogo * 2);
      return (resposta, previa);
    }

    testWidgets('continua desenhando a imagem quando a prévia é liberada no meio da saída', (tester) async {
      final (resposta, previa) = await abrirDialogoComAnimacao(tester);

      await tester.tap(salvarDoDialogo);
      await tester.pump();
      previa.liberar();
      await tester.pump(Duracoes.saidaDoDialogo ~/ 3);

      expect(previa.imagem.debugDisposed, isTrue);
      expect(tester.takeException(), isNull);
      expect(area, findsOneWidget);
      await tester.pump(Duracoes.saidaDoDialogo);
      expect(dialogo, findsNothing);
      expect(await resposta, isNotNull);
    });
  });

  group('quando dá errado', () {
    testWidgets('erro ao conferir o arquivo mostra o motivo e não abre o enquadramento', (tester) async {
      final foto = await prepararFoto(tester);
      foto.erroAoConferir = ErroDaFoto.formatoNaoSuportado;
      await abrir(tester, foto);

      await escolherFoto(tester);

      expect(find.text(textosPt.configuracoesFotoErroFormato), findsOneWidget);
      expect(dialogo, findsNothing);
      expect(foto.previas, isEmpty);
      expect(tester.widget<Botao>(trocar).aoToque, isNotNull);
    });

    testWidgets('erro ao ler a prévia mostra que a imagem não pôde ser lida', (tester) async {
      final foto = await prepararFoto(tester);
      foto.erroAoPrever = ErroDaFoto.imagemRecusada;
      await abrir(tester, foto);

      await escolherFoto(tester);

      expect(find.text(textosPt.configuracoesFotoErroImagem), findsOneWidget);
      expect(dialogo, findsNothing);
    });

    testWidgets('erro no envio mostra o motivo e a foto fica como estava', (tester) async {
      final foto = await prepararFoto(tester);
      foto.erroAoEnviar = ErroDaFoto.arquivoGrande;
      await abrir(tester, foto, avatar: enderecoAntigo);
      await escolherFoto(tester);

      await tester.tap(salvarDoDialogo);
      await assentar(tester);

      expect(find.text(textosPt.configuracoesFotoErroGrande), findsOneWidget);
      expect(fotoDoAvatar(tester), enderecoAntigo);
      expect(foto.previas.single.imagem.debugDisposed, isTrue);
    });

    testWidgets('a próxima tentativa apaga a mensagem de erro', (tester) async {
      final foto = await prepararFoto(tester);
      foto.erroAoConferir = ErroDaFoto.formatoNaoSuportado;
      await abrir(tester, foto);
      await escolherFoto(tester);
      expect(find.text(textosPt.configuracoesFotoErroFormato), findsOneWidget);

      foto.erroAoConferir = null;
      await escolherFoto(tester);

      expect(find.text(textosPt.configuracoesFotoErroFormato), findsNothing);
      expect(dialogo, findsOneWidget);
    });

    testWidgets('erro que não é da foto vira a mensagem de servidor', (tester) async {
      final foto = await prepararFoto(tester);
      foto.erroAoEnviar = StateError('qualquer coisa');
      await abrir(tester, foto);
      await escolherFoto(tester);

      await tester.tap(salvarDoDialogo);
      await assentar(tester);

      expect(find.text(textosPt.entradaErroServidor), findsOneWidget);
    });

    test('cada motivo tem a sua mensagem', () {
      final esperadas = {
        ErroDaFoto.arquivoGrande: textosPt.configuracoesFotoErroGrande,
        ErroDaFoto.formatoNaoSuportado: textosPt.configuracoesFotoErroFormato,
        ErroDaFoto.imagemRecusada: textosPt.configuracoesFotoErroImagem,
        ErroDaFoto.arquivoIndisponivel: textosPt.configuracoesFotoErroArquivo,
        ErroDaFoto.dadosInvalidos: textosPt.configuracoesFotoErroEnquadramento,
        ErroDaFoto.credenciais: textosPt.configuracoesPerfilErroSessao,
        ErroDaFoto.muitasTentativas: textosPt.configuracoesPerfilErroMuitas,
        ErroDaFoto.semConexao: textosPt.entradaErroSemConexao,
        ErroDaFoto.servidor: textosPt.entradaErroServidor,
        ErroDaFoto.recusado: textosPt.entradaErroServidor,
      };

      expect(esperadas.keys.toSet(), ErroDaFoto.values.toSet());
      for (final MapEntry(key: erro, value: texto) in esperadas.entries) {
        expect(mensagemDoErroDaFoto(textosPt, erro), texto, reason: '$erro');
      }
      expect(mensagemDoErroDaFoto(textosPt, ErroDeAcesso.credenciais), textosPt.entradaErroServidor);
    });
  });

  group('remover a foto', () {
    testWidgets('remove no servidor, volta para a inicial e some o botão', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto, avatar: enderecoAntigo);

      await tester.tap(remover);
      await assentar(tester);

      expect(foto.remocoes, 1);
      expect(fotoDoAvatar(tester), isNull);
      expect(remover, findsNothing);
    });

    testWidgets('se a remoção falha, a foto fica e a mensagem aparece', (tester) async {
      final foto = await prepararFoto(tester);
      foto.erroAoRemover = ErroDaFoto.semConexao;
      await abrir(tester, foto, avatar: enderecoAntigo);

      await tester.tap(remover);
      await assentar(tester);

      expect(fotoDoAvatar(tester), enderecoAntigo);
      expect(remover, findsOneWidget);
      expect(find.text(textosPt.entradaErroSemConexao), findsOneWidget);
      expect(tester.widget<Botao>(remover).aoToque, isNotNull);
    });

    testWidgets('trocar depois de remover mostra a foto nova', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto, avatar: enderecoAntigo);
      await tester.tap(remover);
      await assentar(tester);

      await escolherFoto(tester);
      await tester.tap(salvarDoDialogo);
      await assentar(tester);

      expect(fotoDoAvatar(tester), enderecoNovo);
    });
  });
}
