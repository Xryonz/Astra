import 'package:astra_app/banner_do_perfil.dart';
import 'package:astra_app/configuracoes/controle_do_perfil.dart';
import 'package:astra_app/configuracoes/dialogo_do_banner.dart';
import 'package:astra_app/configuracoes/erros_da_foto.dart';
import 'package:astra_app/cor_do_perfil.dart';
import 'package:astra_app/imagem_decodificada.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class BlocoDoBanner extends StatelessWidget {
  const BlocoDoBanner({super.key, required this.controle});

  final ControleDoPerfil controle;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final banner = controle.banner;
    final erro = controle.erroDoBanner;
    final ocupado = controle.bannerOcupado;
    return GrupoDeConfiguracao(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Espacos.respiroDoDialogo, vertical: Espacos.campoY),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(textos.configuracoesBannerRotulo, style: context.tema.corpo),
              const SizedBox(height: Espacos.rotuloAoCampo),
              SizedBox(
                width: Medidas.larguraDoBannerNoCartao,
                height: Medidas.faixaDoPerfil,
                child: PlacaDoBanner(
                  cor: corDoPerfil(controle.cor.text),
                  fonte: banner == null ? null : ProvedorDeImagens.of(context)(banner.url),
                  escala: banner?.escala ?? zoomSemAmpliar,
                  posicaoY: banner?.posicaoY ?? posicaoCentral,
                ),
              ),
              const SizedBox(height: Espacos.rodapeDoDialogo),
              _AcoesDoBanner(controle: controle),
              Semantics(
                liveRegion: true,
                child: switch ((erro, ocupado)) {
                  (final erro?, _) => Padding(
                    padding: const EdgeInsets.only(top: Espacos.rodapeDoDialogo),
                    child: Text(
                      mensagemDoErroDaFoto(textos, erro),
                      style: context.tema.rotulo.copyWith(color: Cores.danger),
                    ),
                  ),
                  (_, true) => Padding(
                    padding: const EdgeInsets.only(top: Espacos.rodapeDoDialogo),
                    child: Text(textos.configuracoesBannerOcupado, style: context.tema.apoio),
                  ),
                  _ => const SizedBox.shrink(),
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AcoesDoBanner extends StatelessWidget {
  const _AcoesDoBanner({required this.controle});

  final ControleDoPerfil controle;

  Future<AjusteDoBanner?> _ajustarNovo(BuildContext context, ImagemDecodificada fonte, AjusteDoBanner inicial) async {
    try {
      return await pedirAjusteDoBanner(context, fonte: fonte, cor: corDoPerfil(controle.cor.text), inicial: inicial);
    } finally {
      imageCache.evict(fonte);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final banner = controle.banner;
    final ocupado = controle.bannerOcupado;
    return Wrap(
      spacing: Espacos.rodapeDoDialogo,
      runSpacing: Espacos.rodapeDoDialogo,
      children: [
        Botao(
          texto: textos.configuracoesBannerTrocar,
          aoToque: ocupado
              ? null
              : () => controle.trocarBanner(
                  rotuloDoFiltro: textos.configuracoesPerfilFiltroDeImagens,
                  pedirAjuste: (previa, inicial) => _ajustarNovo(context, ImagemDecodificada(previa.imagem), inicial),
                ),
        ),
        if (banner != null) ...[
          Botao(
            texto: textos.configuracoesBannerAjustar,
            aoToque: ocupado
                ? null
                : () => controle.ajustarBanner(
                    pedirAjuste: (atual) => pedirAjusteDoBanner(
                      context,
                      fonte: ProvedorDeImagens.of(context)(atual.url),
                      cor: corDoPerfil(controle.cor.text),
                      inicial: (escala: atual.escala, posicaoY: atual.posicaoY),
                    ),
                  ),
            variante: VarianteDeBotao.secundario,
          ),
          Botao(
            texto: textos.configuracoesBannerRemover,
            aoToque: ocupado ? null : controle.removerBanner,
            variante: VarianteDeBotao.secundario,
          ),
        ],
      ],
    );
  }
}
