import 'dart:async';

import 'package:astra_app/banner_do_perfil.dart';
import 'package:astra_app/configuracoes/controle_do_perfil.dart';
import 'package:astra_app/edicao_do_perfil.dart';
import 'package:astra_app/foto_do_perfil.dart' show PreviaDaFoto;
import 'package:astra_app/src/rust/api/banner_do_perfil.dart' show BannerDoPerfil;
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show PerfilEditavel;
import 'package:astra_app/src/rust/api/foto_de_perfil.dart' show ErroDaFoto;
import 'package:astra_ui/astra_ui.dart' show Botao, BotaoIcone, PlacaDoBanner, ProvedorDeImagens;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio/imagens_de_teste.dart';
import 'apoio/textos_de_teste.dart';
import 'configuracoes_test.dart' show painel;
import 'foto_do_perfil_test.dart' show FotoDeTeste, prepararFoto;

const enderecoDoBanner = 'http://exemplo.test/banner.webp';
const enderecoNovoDoBanner = 'http://exemplo.test/banner-novo.webp';
const bannerDoServidor = BannerDoPerfil(url: enderecoDoBanner, posicaoY: 20, escala: 150);

typedef EnvioDoBanner = ({String caminho, int escala, int posicaoY});

class BannerDeTeste {
  Object? erroAoEnviar;
  Completer<void>? esperaDoEnvio;
  final envios = <EnvioDoBanner>[];
  final ajustes = <AjusteDoBanner>[];
  var remocoes = 0;

  AcoesDoBanner get acoes => AcoesDoBanner(
    enviar: ({required caminho, required escala, required posicaoY}) async {
      envios.add((caminho: caminho, escala: escala, posicaoY: posicaoY));
      await esperaDoEnvio?.future;
      if (erroAoEnviar case final erro?) throw erro;
      return BannerDoPerfil(url: enderecoNovoDoBanner, posicaoY: posicaoY, escala: escala);
    },
    ajustar: ({required escala, required posicaoY}) async {
      ajustes.add((escala: escala, posicaoY: posicaoY));
      return BannerDoPerfil(url: enderecoDoBanner, posicaoY: posicaoY, escala: escala);
    },
    remover: () async {
      remocoes++;
    },
  );
}

Future<ImagensDeTeste> abrir(
  WidgetTester tester,
  FotoDeTeste foto,
  BannerDeTeste banner, {
  BannerDoPerfil? atual,
  String? cor,
}) async {
  final imagens = await prepararImagens(tester);
  await tester.pumpWidget(
    ProvedorDeImagens(
      fabrica: imagens.fabrica,
      child: painel(
        edicaoDoPerfil: EdicaoDoPerfil(
          obter: () async => PerfilEditavel(
            nome: 'Ana Souza',
            pronomes: 'ela/dela',
            sobreMim: 'Gosto de café.',
            cor: cor,
            banner: atual,
          ),
          salvar: ({required original, required novo}) async => novo,
          foto: foto.fachada,
          banner: banner.acoes,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return imagens;
}

Future<void> assentar(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

Finder botao(String texto) => find.widgetWithText(Botao, texto);

Finder get trocar => botao(textosPt.configuracoesBannerTrocar);

Finder get ajustar => botao(textosPt.configuracoesBannerAjustar);

Finder get remover => botao(textosPt.configuracoesBannerRemover);

Finder get aplicar => botao(textosPt.configuracoesBannerAplicar);

Finder get cancelar => botao(textosPt.conversaCancelar);

Finder get dialogo => find.text(textosPt.configuracoesBannerTitulo);

Finder botaoDoDialogo(String rotulo) =>
    find.byWidgetPredicate((widget) => widget is BotaoIcone && widget.rotulo == rotulo);

Finder get aproximar => botaoDoDialogo(textosPt.configuracoesFotoAproximar);

Finder get afastar => botaoDoDialogo(textosPt.configuracoesFotoAfastar);

Finder get maisTopo => botaoDoDialogo(textosPt.configuracoesBannerTopo);

Finder get maisBase => botaoDoDialogo(textosPt.configuracoesBannerBase);

bool ligado(WidgetTester tester, Finder finder) => tester.widget<BotaoIcone>(finder).aoToque != null;

PlacaDoBanner previaDoBloco(WidgetTester tester) => tester.widget<PlacaDoBanner>(find.byType(PlacaDoBanner).first);

PlacaDoBanner previaDoDialogo(WidgetTester tester) => tester.widget<PlacaDoBanner>(find.byType(PlacaDoBanner).last);

Future<void> abrirODialogoDeNovo(WidgetTester tester) async {
  await tester.tap(trocar);
  await assentar(tester);
}

void main() {
  setUpAll(prepararDatas);

  group('o zoom que cobre a faixa do cartão', () {
    test('é a razão entre a proporção da faixa e a da imagem, de 100 a 300, com a posição no meio', () {
      final casos = {
        const Size(1920, 1080): 180,
        const Size(256, 80): 100,
        const Size(512, 80): 200,
        const Size(1000, 1000): 300,
        const Size(500, 1000): 300,
        const Size(5000, 80): 300,
      };
      casos.forEach((tamanho, esperado) {
        expect(ajusteQueCobre(tamanho), (escala: esperado, posicaoY: 50), reason: '$tamanho');
      });
    });
  });

  group('o bloco do banner', () {
    testWidgets('sem banner mostra só a faixa da cor e o botão de trocar', (tester) async {
      await abrir(tester, await prepararFoto(tester), BannerDeTeste(), cor: '#3a7bd5');

      expect(find.text(textosPt.configuracoesBannerRotulo), findsOneWidget);
      expect(trocar, findsOneWidget);
      expect(ajustar, findsNothing);
      expect(remover, findsNothing);
      final previa = previaDoBloco(tester);
      expect((previa.fonte, previa.cor), (null, const Color(0xFF3A7BD5)));
    });

    testWidgets('com banner mostra a imagem na faixa, com o zoom e a posição, e os três botões', (tester) async {
      final imagens = await abrir(tester, await prepararFoto(tester), BannerDeTeste(), atual: bannerDoServidor);

      expect(imagens.pedidos, contains(enderecoDoBanner));
      final previa = previaDoBloco(tester);
      expect((previa.fonte != null, previa.escala, previa.posicaoY), (true, 150, 20));
      expect([trocar, ajustar, remover], everyElement(findsOneWidget));
    });

    testWidgets('remover chama o núcleo, tira a imagem da faixa e esconde Ajustar e Remover', (tester) async {
      final banner = BannerDeTeste();
      await abrir(tester, await prepararFoto(tester), banner, atual: bannerDoServidor);

      await tester.tap(remover);
      await assentar(tester);

      expect(banner.remocoes, 1);
      expect(previaDoBloco(tester).fonte, isNull);
      expect(ajustar, findsNothing);
      expect(remover, findsNothing);
    });
  });

  group('trocar o banner', () {
    testWidgets('escolhe, confere, prevê e abre o diálogo já no zoom que cobre a faixa, no meio', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto, BannerDeTeste());

      await abrirODialogoDeNovo(tester);

      expect(foto.filtros, hasLength(1));
      expect(foto.conferidos, ['/imagens/foto.png']);
      expect(dialogo, findsOneWidget);
      expect(find.text('160%'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      final previa = previaDoDialogo(tester);
      expect((previa.fonte != null, previa.escala, previa.posicaoY), (true, 160, 50));
    });

    testWidgets('Aplicar manda o arquivo com os números escolhidos e a faixa passa a mostrar o banner novo', (
      tester,
    ) async {
      final foto = await prepararFoto(tester);
      final banner = BannerDeTeste();
      final imagens = await abrir(tester, foto, banner);
      await abrirODialogoDeNovo(tester);

      await tester.tap(aproximar);
      await tester.tap(maisBase);
      await tester.pump();
      await tester.tap(aplicar);
      await assentar(tester);

      expect(banner.envios, [(caminho: '/imagens/foto.png', escala: 170, posicaoY: 60)]);
      expect(dialogo, findsNothing);
      expect(imagens.pedidos, contains(enderecoNovoDoBanner));
      final previa = previaDoBloco(tester);
      expect((previa.fonte != null, previa.escala, previa.posicaoY), (true, 170, 60));
      expect([ajustar, remover], everyElement(findsOneWidget));
      expect(foto.previas.single.imagem.debugDisposed, isTrue);
    });

    testWidgets('Cancelar fecha o diálogo sem mandar nada e libera a prévia', (tester) async {
      final foto = await prepararFoto(tester);
      final banner = BannerDeTeste();
      await abrir(tester, foto, banner);
      await abrirODialogoDeNovo(tester);

      await tester.tap(cancelar);
      await assentar(tester);

      expect(banner.envios, isEmpty);
      expect(dialogo, findsNothing);
      expect(previaDoBloco(tester).fonte, isNull);
      expect(foto.previas.single.imagem.debugDisposed, isTrue);
    });

    testWidgets('sem arquivo escolhido nada acontece', (tester) async {
      final foto = await prepararFoto(tester)
        ..escolhida = null;
      await abrir(tester, foto, BannerDeTeste());

      await abrirODialogoDeNovo(tester);

      expect(dialogo, findsNothing);
      expect(foto.conferidos, isEmpty);
    });

    testWidgets('arquivo que a conferência recusa mostra o motivo, sem prévia e sem diálogo', (tester) async {
      final foto = await prepararFoto(tester)
        ..erroAoConferir = ErroDaFoto.formatoNaoSuportado;
      final banner = BannerDeTeste();
      await abrir(tester, foto, banner);

      await abrirODialogoDeNovo(tester);

      expect(find.text(textosPt.configuracoesFotoErroFormato), findsOneWidget);
      expect(dialogo, findsNothing);
      expect(foto.previas, isEmpty);
      expect(banner.envios, isEmpty);
    });

    testWidgets('servidor que recusa o envio mostra o motivo e o banner continua sem imagem', (tester) async {
      final banner = BannerDeTeste()..erroAoEnviar = ErroDaFoto.arquivoGrande;
      await abrir(tester, await prepararFoto(tester), banner);
      await abrirODialogoDeNovo(tester);

      await tester.tap(aplicar);
      await assentar(tester);

      expect(find.text(textosPt.configuracoesFotoErroGrande), findsOneWidget);
      expect(previaDoBloco(tester).fonte, isNull);
      expect(trocar, findsOneWidget);
    });

    testWidgets('enquanto envia mostra o aviso e deixa os botões desligados', (tester) async {
      final banner = BannerDeTeste()..esperaDoEnvio = Completer<void>();
      await abrir(tester, await prepararFoto(tester), banner, atual: bannerDoServidor);
      await tester.tap(trocar);
      await assentar(tester);
      await tester.tap(aplicar);
      await assentar(tester);

      expect(find.text(textosPt.configuracoesBannerOcupado), findsOneWidget);
      for (final desligado in [trocar, ajustar, remover]) {
        expect(tester.widget<Botao>(desligado).aoToque, isNull);
      }

      banner.esperaDoEnvio!.complete();
      await assentar(tester);

      expect(find.text(textosPt.configuracoesBannerOcupado), findsNothing);
      expect(tester.widget<Botao>(trocar).aoToque, isNotNull);
    });
  });

  group('os botões do diálogo', () {
    testWidgets('o zoom anda de 10 em 10 e para em 50 e em 300, desligando o botão no limite', (tester) async {
      await abrir(tester, await prepararFoto(tester), BannerDeTeste());
      await abrirODialogoDeNovo(tester);

      for (var i = 0; i < 20; i++) {
        if (ligado(tester, aproximar)) await tester.tap(aproximar);
        await tester.pump();
      }
      expect(find.text('300%'), findsOneWidget);
      expect((ligado(tester, aproximar), ligado(tester, afastar)), (false, true));
      expect(previaDoDialogo(tester).escala, 300);

      for (var i = 0; i < 40; i++) {
        if (ligado(tester, afastar)) await tester.tap(afastar);
        await tester.pump();
      }
      expect(find.text('50%'), findsNWidgets(2));
      expect((ligado(tester, aproximar), ligado(tester, afastar)), (true, false));
      expect(previaDoDialogo(tester).escala, 50);
    });

    testWidgets('a posição anda de 10 em 10 entre 0 (topo) e 100 (base), desligando o botão no limite', (tester) async {
      await abrir(tester, await prepararFoto(tester), BannerDeTeste());
      await abrirODialogoDeNovo(tester);

      for (var i = 0; i < 5; i++) {
        await tester.tap(maisTopo);
        await tester.pump();
      }
      expect(previaDoDialogo(tester).posicaoY, 0);
      expect((ligado(tester, maisTopo), ligado(tester, maisBase)), (false, true));

      for (var i = 0; i < 10; i++) {
        await tester.tap(maisBase);
        await tester.pump();
      }
      expect(previaDoDialogo(tester).posicaoY, 100);
      expect((ligado(tester, maisTopo), ligado(tester, maisBase)), (true, false));
    });
  });

  group('ajustar o banner que já existe', () {
    testWidgets('o diálogo abre com os números guardados e a imagem do servidor, sem pedir arquivo', (tester) async {
      final foto = await prepararFoto(tester);
      await abrir(tester, foto, BannerDeTeste(), atual: bannerDoServidor);

      await tester.tap(ajustar);
      await assentar(tester);

      expect(dialogo, findsOneWidget);
      expect(find.text('150%'), findsOneWidget);
      expect(find.text('20%'), findsOneWidget);
      expect(foto.filtros, isEmpty);
    });

    testWidgets('Aplicar com mudança manda só os dois números e a faixa acompanha', (tester) async {
      final banner = BannerDeTeste();
      await abrir(tester, await prepararFoto(tester), banner, atual: bannerDoServidor);
      await tester.tap(ajustar);
      await assentar(tester);

      await tester.tap(maisBase);
      await tester.pump();
      await tester.tap(aplicar);
      await assentar(tester);

      expect(banner.ajustes, [(escala: 150, posicaoY: 30)]);
      expect(banner.envios, isEmpty);
      final previa = previaDoBloco(tester);
      expect((previa.escala, previa.posicaoY), (150, 30));
    });

    testWidgets('Aplicar sem mexer em nada nem chama o núcleo', (tester) async {
      final banner = BannerDeTeste();
      await abrir(tester, await prepararFoto(tester), banner, atual: bannerDoServidor);
      await tester.tap(ajustar);
      await assentar(tester);

      await tester.tap(aplicar);
      await assentar(tester);

      expect(banner.ajustes, isEmpty);
      expect(dialogo, findsNothing);
    });
  });

  group('o controlador, sem a tela', () {
    testWidgets('pedir a troca de novo enquanto uma corre não escolhe nem envia outra vez', (tester) async {
      final foto = await prepararFoto(tester);
      final banner = BannerDeTeste()..esperaDoEnvio = Completer<void>();
      final controle = ControleDoPerfil(
        edicao: EdicaoDoPerfil(
          obter: () async => const PerfilEditavel(nome: 'Ana Souza', pronomes: '', sobreMim: ''),
          salvar: ({required original, required novo}) async => novo,
          foto: foto.fachada,
          banner: banner.acoes,
        ),
        aoSalvar: () {},
      );
      addTearDown(controle.dispose);
      await assentar(tester);
      Future<AjusteDoBanner?> aceitar(PreviaDaFoto previa, AjusteDoBanner inicial) async => inicial;

      final primeira = controle.trocarBanner(rotuloDoFiltro: 'Imagens', pedirAjuste: aceitar);
      await assentar(tester);
      final segunda = controle.trocarBanner(rotuloDoFiltro: 'Imagens', pedirAjuste: aceitar);
      await assentar(tester);
      banner.esperaDoEnvio!.complete();
      await assentar(tester);
      await Future.wait([primeira, segunda]);

      expect(foto.filtros, hasLength(1));
      expect(banner.envios, hasLength(1));
      expect(controle.bannerOcupado, isFalse);
    });
  });
}
