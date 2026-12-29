import 'package:astra_app/banner_do_perfil.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<AjusteDoBanner?> pedirAjusteDoBanner(
  BuildContext context, {
  required ImageProvider fonte,
  required Color? cor,
  required AjusteDoBanner inicial,
}) => abrirDialogo<AjusteDoBanner>(
  context,
  titulo: Textos.of(context).configuracoesBannerTitulo,
  corpo: (contexto, responder) => _CorpoDoAjuste(fonte: fonte, cor: cor, inicial: inicial, responder: responder),
);

class _CorpoDoAjuste extends StatefulWidget {
  const _CorpoDoAjuste({required this.fonte, required this.cor, required this.inicial, required this.responder});

  final ImageProvider fonte;
  final Color? cor;
  final AjusteDoBanner inicial;
  final ValueChanged<AjusteDoBanner?> responder;

  @override
  State<_CorpoDoAjuste> createState() => _CorpoDoAjusteState();
}

class _CorpoDoAjusteState extends State<_CorpoDoAjuste> {
  late var _escala = widget.inicial.escala;
  late var _posicaoY = widget.inicial.posicaoY;

  void _mudarEscala(int passo) => setState(
    () => _escala = (_escala + passo * passoDoBanner).clamp(zoomMinimoDoBanner, zoomMaximoDoBanner),
  );

  void _mudarPosicao(int passo) => setState(
    () => _posicaoY = (_posicaoY + passo * passoDoBanner).clamp(posicaoMinimaDoBanner, posicaoMaximaDoBanner),
  );

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Espacos.rodapeDoDialogo),
        Center(
          child: SizedBox(
            width: Medidas.larguraDoBannerNoCartao,
            height: Medidas.faixaDoPerfil,
            child: PlacaDoBanner(cor: widget.cor, fonte: widget.fonte, escala: _escala, posicaoY: _posicaoY),
          ),
        ),
        const SizedBox(height: Espacos.respiroDoDialogo),
        _LinhaDeAjuste(
          rotulo: textos.configuracoesBannerZoom,
          valor: '$_escala%',
          menos: BotaoIcone(
            rotulo: textos.configuracoesFotoAfastar,
            icone: const Icon(LucideIcons.zoomOut),
            aoToque: _escala > zoomMinimoDoBanner ? () => _mudarEscala(-1) : null,
          ),
          mais: BotaoIcone(
            rotulo: textos.configuracoesFotoAproximar,
            icone: const Icon(LucideIcons.zoomIn),
            aoToque: _escala < zoomMaximoDoBanner ? () => _mudarEscala(1) : null,
          ),
        ),
        _LinhaDeAjuste(
          rotulo: textos.configuracoesBannerPosicao,
          valor: '$_posicaoY%',
          menos: BotaoIcone(
            rotulo: textos.configuracoesBannerTopo,
            icone: const Icon(LucideIcons.arrowUp),
            aoToque: _posicaoY > posicaoMinimaDoBanner ? () => _mudarPosicao(-1) : null,
          ),
          mais: BotaoIcone(
            rotulo: textos.configuracoesBannerBase,
            icone: const Icon(LucideIcons.arrowDown),
            aoToque: _posicaoY < posicaoMaximaDoBanner ? () => _mudarPosicao(1) : null,
          ),
        ),
        const SizedBox(height: Espacos.respiroDoDialogo),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Botao(
              texto: textos.conversaCancelar,
              aoToque: () => widget.responder(null),
              variante: VarianteDeBotao.secundario,
            ),
            const SizedBox(width: Espacos.rodapeDoDialogo),
            Botao(
              texto: textos.configuracoesBannerAplicar,
              aoToque: () => widget.responder((escala: _escala, posicaoY: _posicaoY)),
            ),
          ],
        ),
      ],
    );
  }
}

class _LinhaDeAjuste extends StatelessWidget {
  const _LinhaDeAjuste({required this.rotulo, required this.valor, required this.menos, required this.mais});

  final String rotulo;
  final String valor;
  final Widget menos;
  final Widget mais;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(rotulo, style: context.tema.corpo)),
      menos,
      SizedBox(
        width: Medidas.larguraDoValorDoZoom,
        child: Text(valor, style: context.tema.apoio, textAlign: TextAlign.center),
      ),
      mais,
    ],
  );
}
