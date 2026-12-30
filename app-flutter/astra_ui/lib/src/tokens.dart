import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

abstract final class Cores {
  static const transparente = Color(0x00000000);
  static const vazio = Color(0xFF040404);
  static const base = Color(0xFF0B0B0B);
  static const raised = Color(0xFF121212);
  static const overlay = Color(0xFF1D1D1D);
  static const hover = Color(0xFF252525);
  static const active = Color(0xFF2D2D2D);
  static const accent = Color(0xFFD8D8D8);
  static const accentDim = Color(0x33D8D8D8);
  static const anelApagado = Color(0x00D8D8D8);
  static const borderDim = Color(0xFF393939);
  static const borderMid = Color(0xFF4D4D4D);
  static const text1 = Color(0xFFE4E4EB);
  static const text2 = Color(0xFFC0C0C6);
  static const text3 = Color(0xFF93939B);
  static const borderDimAlto = Color(0xFF656565);
  static const borderMidAlto = Color(0xFF808080);
  static const text1Alto = Color(0xFFF7F7FA);
  static const text2Alto = Color(0xFFE0E0E6);
  static const text3Alto = Color(0xFFB8B8C0);
  static const textInv = Color(0xFF09091A);
  static const danger = Color(0xFFE07A7A);
  static const success = Color(0xFF6FCFA0);
  static const warning = Color(0xFFE8B86D);
  static const perigoFraco = Color(0x14E07A7A);
  static const perigoFracoSobre = Color(0x1FE07A7A);
  static const veu = Color(0xB8040404);
  static const camadaSobre = Color(0x14E4E4EB);
  static const sombra = Color(0x66000000);
}

abstract final class Raios {
  static const padrao = BorderRadius.all(Radius.circular(8));
  static const itemDePainel = BorderRadius.all(Radius.circular(6));
  static const chave = BorderRadius.all(Radius.circular(11));
  static const pilula = BorderRadius.all(Radius.circular(999));
  static const painelDeMenu = BorderRadius.all(Radius.circular(10));
  static const itemDeMenu = Radius.circular(4);
  static const itemDeMenuArredondado = Radius.circular(6);
  static const painelDeDialogo = painelDeMenu;
  static const faixaDeEdicao = painelDeMenu;
  static const campoDeTexto = painelDeMenu;
  static const botao = painelDeMenu;
  static const colunaDeCanais = painelDeMenu;
  static const itemDeLista = cartaoDeMensagem;
  static const itemDaBarra = cartaoDeMensagem;
  static const balao = cartaoDeMensagem;
  static const listaDeMensagens = painelDeMenu;
  static const cartaoDeMensagem = BorderRadius.all(Radius.circular(8));
}

abstract final class Sombras {
  static const menu = [BoxShadow(color: Cores.sombra, blurRadius: 16, offset: Offset(0, 4))];
  static const dialogo = menu;
}

abstract final class Espacos {
  static const respiroDoDialogo = 20.0;
  static const margemDaJanela = 24.0;
  static const botaoX = 14.0;
  static const campoX = 12.0;
  static const campoY = 10.0;
  static const cartaoX = 12.0;
  static const cartaoY = 10.0;
  static const cartaoYCompacto = 5.0;
  static const rodapeDoDialogo = 8.0;
  static const entreMensagensCompactas = 4.0;
  static const entreMensagensConfortaveis = 8.0;
  static const entreMensagensEspacosas = 16.0;
  static const encaixeDoSegmento = 3.0;
  static const rotuloAoCampo = 6.0;
  static const respiroDoMenu = 4.0;
  static const dicaX = 9.0;
  static const dicaY = 5.0;
  static const etiquetaX = 7.0;
  static const etiquetaY = 3.0;
}

abstract final class Medidas {
  static const alturaDoBotao = 32.0;
  static const alvoDoIcone = 34.0;
  static const alvoMinimo = 24.0;
  static const avatarDoCartao = 64.0;
  static const faixaDoPerfil = 80.0;
  static const larguraDoBannerNoCartao = 256.0;
  static const larguraDaAmostraDeTema = 56.0;
  static const alturaDaAmostraDeTema = 40.0;
  static const pontoDaAmostraDeTema = 14.0;
  static const colunasDeTemas = 2;
  static const anelDoAvatar = 4.0;
  static const avatarNaSala = 20.0;
  static const iconeNaSala = 14.0;
  static const iconeNaMensagem = 12.0;
  static const sinalDePresenca = 10.0;
  static const icone = 16.0;
  static const iconeDoBotaoPequeno = 14.0;
  static const bordaFina = 1.0;
  static const anelDeFoco = 2.0;
  static const anelDeFala = 2.0;
  static const escalaDoAperto = 0.96;
  static const larguraMinimaDoMenu = 168.0;
  static const escalaDaEntradaDoMenu = 0.96;
  static const escalaDaEntradaDoDialogo = escalaDaEntradaDoMenu;
  static const subidaDaMensagemNova = 8.0;
  static const opacidadeDoOffline = 0.4;
  static const imagemMaximaLargura = 320.0;
  static const imagemMaximaAltura = 240.0;
  static const figurinha = 150.0;
  static const nomeDeArquivoMaximo = 220.0;
  static const larguraDasAbas = 220.0;
  static const larguraDoDialogoMedio = 440.0;
  static const alturaMaximaDaListaDeBusca = 360.0;
  static const colunasDoSeletor = 3;
  static const proporcaoDaCelulaDoSeletor = 4 / 3;
  static const alturaDaGradeDoSeletor = 320.0;
  static const tamanhoDoEmoji = 17.0;
  static const larguraDoConteudoDeConfiguracao = 640.0;
  static const larguraMaximaDoPainelDeAbas = 900.0;
  static const alturaMaximaDoPainelDeAbas = 640.0;
  static const alturaDaLinhaDeConfiguracao = 58.0;
  static const larguraDoTrilho = 38.0;
  static const alturaDoTrilho = 22.0;
  static const bolinhaDoTrilho = 16.0;
  static const margemDaBolinha = 3.0;
  static const passoDoTecladoNoRecorte = 8.0;
  static const rolagemPorZoomInteiro = 400.0;
  static const larguraDoValorDoZoom = 48.0;
  static const escalaDaFontePequena = 0.9;
  static const escalaDaFontePadrao = 1.0;
  static const escalaDaFonteGrande = 1.12;
  static const escalaDaFonteMaior = 1.25;
  static const derivaDasEstrelasX = 14.0;
  static const derivaDasEstrelasY = 9.0;
  static const vagueioDasEstrelas = 9.0;
  static const achatamentoDoVagueio = 0.7;
  static const halo = 2.4;
  static const caudaDoMeteoro = 0.06;
  static const espessuraDaCauda = 1.5;
  static const cabecaDoMeteoro = 2.2;
}

abstract final class Duracoes {
  static const resposta = Duration(milliseconds: 120);
  static const estado = Duration(milliseconds: 160);
  static const painel = Duration(milliseconds: 220);
  static const bordaDoPainel = Duration(milliseconds: 300);
  static const atrasoDoBalao = Duration(milliseconds: 90);
  static const entradaDoMenu = Duration(milliseconds: 130);
  static const saidaDoMenu = Duration(milliseconds: 90);
  static const entradaDoDialogo = Duration(milliseconds: 160);
  static const saidaDoDialogo = saidaDoMenu;
  static const entradaDaFaixa = entradaDoDialogo;
  static const saidaDaFaixa = saidaDoMenu;
  static const entradaDaMensagem = entradaDoDialogo;
  static const rolagemAteAMensagem = painel;
  static const destaqueDaMensagem = Duration(milliseconds: 1200);
  static const esperaDaBusca = Duration(milliseconds: 300);
  static const quadroDasEstrelas = Duration(microseconds: 33333);
}

abstract final class Opacidades {
  static const painelSobreOFundo = 0.62;
  static const estrelaDeFundo = 0.34;
  static const piscarMinimo = 0.25;
  static const piscarAmplitude = 0.7;
  static const halo = 0.16;
  static const caudaDoMeteoro = 0.7;
}

abstract final class Curvas {
  static const easeOutStd = Cubic(0, 0, 0.2, 1);
  static const espacial = Cubic(0.38, 1.21, 0.22, 1);
}

abstract final class Tipos {
  static const corpo = TextStyle(fontFamily: 'DM Sans', package: 'astra_ui', fontSize: 13, color: Cores.text1);
  static const rotulo = TextStyle(fontFamily: 'DM Sans', package: 'astra_ui', fontSize: 12, color: Cores.text2);
  static const apoio = TextStyle(fontFamily: 'DM Sans', package: 'astra_ui', fontSize: 11, color: Cores.text3);
  static const inicialGrande = TextStyle(fontFamily: 'DM Sans', package: 'astra_ui', fontSize: 26, color: Cores.text1);
  static const tituloDoDialogo = TextStyle(
    fontFamily: 'DM Sans',
    package: 'astra_ui',
    fontSize: 17,
    height: 22 / 17,
    color: Cores.text1,
  );
}

typedef CoresDoFundo = ({Color vazio, Color raised});

abstract final class Destaques {
  static const porId = <String, Color>{
    'neutral-white': Color(0xFFD8D8D8),
    'white': Color(0xFFD4D8E0),
    'gold': Color(0xFFC9A96E),
    'violet': Color(0xFF9B7AC4),
    'teal': Color(0xFF6AAECA),
    'crimson': Color(0xFFC46A6A),
    'emerald': Color(0xFF6EC99B),
    'indigo': Color(0xFF7A78C4),
    'sage': Color(0xFF9EB98A),
    'copper': Color(0xFFC98660),
    'slate': Color(0xFF7A8DA0),
    'lilac': Color(0xFFB48CC9),
    'cobalt': Color(0xFF7B9BC7),
    'rose': Color(0xFFCA7A9B),
    'orange': Color(0xFFCA9A6E),
    'red': Color(0xFFEF4444),
    'yellow': Color(0xFFFACC15),
    'blue': Color(0xFF3B82F6),
    'green': Color(0xFF22C55E),
    'black': Color(0xFF18181B),
  };
}

abstract final class Fundos {
  static const porId = <String, CoresDoFundo>{
    'neutral-black': (vazio: Color(0xFF070707), raised: Color(0xFF121212)),
    'void': (vazio: Color(0xFF06060E), raised: Color(0xFF0F0F24)),
    'dark': (vazio: Color(0xFF0D0D0D), raised: Color(0xFF161616)),
    'navy': (vazio: Color(0xFF05080F), raised: Color(0xFF0B1020)),
    'forest': (vazio: Color(0xFF060E09), raised: Color(0xFF0C1A10)),
    'wine': (vazio: Color(0xFF0E0609), raised: Color(0xFF1A0C10)),
    'pure-black': (vazio: Color(0xFF000000), raised: Color(0xFF0A0A0A)),
    'arctic': (vazio: Color(0xFF070A10), raised: Color(0xFF0F131E)),
    'clay': (vazio: Color(0xFF0C0805), raised: Color(0xFF1C140D)),
    'indigo-night': (vazio: Color(0xFF06070F), raised: Color(0xFF0D1026)),
    'mauve': (vazio: Color(0xFF0A070D), raised: Color(0xFF16121D)),
    'petrol': (vazio: Color(0xFF05090A), raised: Color(0xFF0B171A)),
    'olive': (vazio: Color(0xFF080D07), raised: Color(0xFF131F10)),
    'haze': (vazio: Color(0xFF08070B), raised: Color(0xFF151220)),
    'lead': (vazio: Color(0xFF06070A), raised: Color(0xFF0E1018)),
    'pure-red': (vazio: Color(0xFF1A0808), raised: Color(0xFF2A1010)),
    'pure-yellow': (vazio: Color(0xFF1A1605), raised: Color(0xFF2A2410)),
    'pure-blue': (vazio: Color(0xFF08081A), raised: Color(0xFF10102A)),
    'pure-green': (vazio: Color(0xFF081A08), raised: Color(0xFF102A10)),
  };
}
