import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class ImagemDoSeletor {
  const ImagemDoSeletor({required this.rotulo, required this.endereco, required this.aoEscolher});

  final String rotulo;
  final String endereco;
  final VoidCallback aoEscolher;
}

class GradeDoSeletor extends StatelessWidget {
  const GradeDoSeletor({super.key, required this.imagens, required this.ajuste, this.autofocoNaPrimeira = false});

  final List<ImagemDoSeletor> imagens;
  final BoxFit ajuste;
  final bool autofocoNaPrimeira;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: Medidas.alturaDaGradeDoSeletor),
    child: GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: Medidas.colunasDoSeletor,
        mainAxisSpacing: Espacos.rodapeDoDialogo,
        crossAxisSpacing: Espacos.rodapeDoDialogo,
        childAspectRatio: Medidas.proporcaoDaCelulaDoSeletor,
      ),
      itemCount: imagens.length,
      itemBuilder: (_, indice) {
        final imagem = imagens[indice];
        return CelulaDeImagem(
          rotulo: imagem.rotulo,
          aoToque: imagem.aoEscolher,
          autofoco: autofocoNaPrimeira && indice == 0,
          child: LayoutBuilder(
            builder: (contexto, caixa) => PrimeiroQuadro(
              fonte: ResizeImage.resizeIfNeeded(
                (caixa.maxWidth * MediaQuery.devicePixelRatioOf(contexto)).round(),
                null,
                ProvedorDeImagens.of(contexto)(imagem.endereco),
              ),
              ajuste: ajuste,
              falha: const SizedBox.shrink(),
            ),
          ),
        );
      },
    ),
  );
}
