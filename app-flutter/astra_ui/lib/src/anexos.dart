import 'dart:math';

import 'package:flutter/widgets.dart';

import 'primeiro_quadro.dart';
import 'superficie.dart';
import 'tema.dart';
import 'tokens.dart';

typedef FabricaDeImagem = ImageProvider Function(String url);

ImageProvider _imagemDaRede(String url) => NetworkImage(url);

class ProvedorDeImagens extends InheritedWidget {
  const ProvedorDeImagens({super.key, required this.fabrica, required super.child});

  final FabricaDeImagem fabrica;

  static FabricaDeImagem of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProvedorDeImagens>()?.fabrica ?? _imagemDaRede;

  @override
  bool updateShouldNotify(ProvedorDeImagens antigo) => fabrica != antigo.fabrica;
}

class ControleDeAnimacao {
  const ControleDeAnimacao({required this.selo, required this.rotuloDeReproduzir, required this.rotuloDeParar});

  final String selo;
  final String rotuloDeReproduzir;
  final String rotuloDeParar;
}

sealed class AnexoDaMensagem {
  const AnexoDaMensagem({required this.rotulo});

  final String rotulo;
}

final class ImagemDeAnexo extends AnexoDaMensagem {
  const ImagemDeAnexo({
    required super.rotulo,
    required this.url,
    required this.textoDeFalha,
    this.miniatura,
    this.largura,
    this.altura,
    this.figurinha = false,
    this.animacao,
  });

  final String url;
  final String textoDeFalha;
  final String? miniatura;
  final int? largura;
  final int? altura;
  final bool figurinha;
  final ControleDeAnimacao? animacao;
}

final class ArquivoDeAnexo extends AnexoDaMensagem {
  const ArquivoDeAnexo({required super.rotulo, required this.nome, this.detalhe});

  final String nome;
  final String? detalhe;
}

Size tamanhoDaImagem(int? largura, int? altura) {
  const maximo = Size(Medidas.imagemMaximaLargura, Medidas.imagemMaximaAltura);
  if (largura == null || altura == null) return maximo;
  final escala = min(1.0, min(maximo.width / largura, maximo.height / altura));
  return Size(largura * escala, altura * escala);
}

class AnexosDaMensagem extends StatelessWidget {
  const AnexosDaMensagem({super.key, required this.anexos, required this.reproduzindo, required this.aoAlternar});

  final List<AnexoDaMensagem> anexos;
  final Set<int> reproduzindo;
  final ValueChanged<int> aoAlternar;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (indice, anexo) in anexos.indexed) ...[
        if (indice > 0) const SizedBox(height: Espacos.rodapeDoDialogo),
        switch (anexo) {
          final ImagemDeAnexo imagem => _Imagem(
            imagem: imagem,
            reproduzindo: reproduzindo.contains(indice),
            aoAlternar: () => aoAlternar(indice),
          ),
          final ArquivoDeAnexo arquivo => _Arquivo(arquivo: arquivo),
        },
      ],
    ],
  );
}

class _Imagem extends StatelessWidget {
  const _Imagem({required this.imagem, required this.reproduzindo, required this.aoAlternar});

  final ImagemDeAnexo imagem;
  final bool reproduzindo;
  final VoidCallback aoAlternar;

  @override
  Widget build(BuildContext context) {
    final figurinha = imagem.figurinha;
    final animacao = imagem.animacao;
    final tamanho = figurinha ? const Size.square(Medidas.figurinha) : tamanhoDaImagem(imagem.largura, imagem.altura);
    final medidasConhecidas = imagem.largura != null && imagem.altura != null;
    final ajuste = medidasConhecidas && !figurinha ? BoxFit.cover : BoxFit.contain;
    final endereco = animacao != null || figurinha ? imagem.url : imagem.miniatura ?? imagem.url;
    final fonte = ResizeImage.resizeIfNeeded(
      (tamanho.width * MediaQuery.devicePixelRatioOf(context)).round(),
      null,
      ProvedorDeImagens.of(context)(endereco),
    );
    final falha = _Falha(texto: imagem.textoDeFalha);
    final Widget foto = switch (animacao) {
      null => Image(image: fonte, fit: ajuste, errorBuilder: (_, _, _) => falha),
      final controle => _AlvoDoGif(
        rotulo: reproduzindo ? controle.rotuloDeParar : controle.rotuloDeReproduzir,
        aoToque: aoAlternar,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (reproduzindo)
              Image(image: fonte, fit: ajuste, errorBuilder: (_, _, _) => falha)
            else ...[
              PrimeiroQuadro(fonte: fonte, ajuste: ajuste, falha: falha),
              Positioned(
                left: Espacos.rodapeDoDialogo,
                bottom: Espacos.rodapeDoDialogo,
                child: _Selo(texto: controle.selo),
              ),
            ],
          ],
        ),
      ),
    };
    final caixa = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: tamanho.width, maxHeight: tamanho.height),
      child: AspectRatio(aspectRatio: tamanho.width / tamanho.height, child: foto),
    );
    if (figurinha) return caixa;
    return ClipRRect(
      borderRadius: Raios.padrao,
      child: ColoredBox(color: corDaSuperficie(context.tema, NivelDeSuperficie.of(context) + 1), child: caixa),
    );
  }
}

class _AlvoDoGif extends StatefulWidget {
  const _AlvoDoGif({required this.rotulo, required this.aoToque, required this.child});

  final String rotulo;
  final VoidCallback aoToque;
  final Widget child;

  @override
  State<_AlvoDoGif> createState() => _AlvoDoGifState();
}

class _AlvoDoGifState extends State<_AlvoDoGif> {
  final _no = FocusNode();
  var _foco = false;

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: widget.rotulo,
    excludeSemantics: true,
    onTap: widget.aoToque,
    onFocus: _no.requestFocus,
    child: FocusableActionDetector(
      focusNode: _no,
      mouseCursor: SystemMouseCursors.click,
      onShowFocusHighlight: (valor) => setState(() => _foco = valor),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.aoToque();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.aoToque,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: Raios.padrao,
            border: _foco ? Border.all(color: context.tema.accent, width: Medidas.anelDeFoco) : null,
          ),
          child: widget.child,
        ),
      ),
    ),
  );
}

class _Selo extends StatelessWidget {
  const _Selo({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: context.tema.veu, borderRadius: Raios.pilula),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Espacos.etiquetaX, vertical: Espacos.etiquetaY),
      child: Text(texto, style: context.tema.rotulo.copyWith(color: context.tema.text1)),
    ),
  );
}

class _Falha extends StatelessWidget {
  const _Falha({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Espacos.rodapeDoDialogo),
      child: Text(texto, style: context.tema.apoio, textAlign: TextAlign.center),
    ),
  );
}

class _Arquivo extends StatelessWidget {
  const _Arquivo({required this.arquivo});

  final ArquivoDeAnexo arquivo;

  @override
  Widget build(BuildContext context) => Cartao(
    respiro: const EdgeInsets.symmetric(horizontal: Espacos.cartaoX, vertical: Espacos.cartaoYCompacto),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Medidas.nomeDeArquivoMaximo),
            child: Text(arquivo.nome, style: context.tema.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
        if (arquivo.detalhe case final detalhe?) ...[
          const SizedBox(width: Espacos.rodapeDoDialogo),
          Text(detalhe, style: context.tema.apoio),
        ],
      ],
    ),
  );
}
