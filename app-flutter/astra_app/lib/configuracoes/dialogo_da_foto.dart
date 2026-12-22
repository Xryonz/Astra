import 'dart:ui' as ui;

import 'package:astra_app/foto_do_perfil.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/foto_de_perfil.dart' show RecorteNaVista;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<RecorteNaVista?> pedirRecorteDaFoto(BuildContext context, PreviaDaFoto previa) => abrirDialogo<RecorteNaVista>(
  context,
  titulo: Textos.of(context).configuracoesFotoTitulo,
  corpo: (contexto, responder) => _CorpoDoRecorte(previa: previa, responder: responder),
);

class _CorpoDoRecorte extends StatefulWidget {
  const _CorpoDoRecorte({required this.previa, required this.responder});

  final PreviaDaFoto previa;
  final ValueChanged<RecorteNaVista?> responder;

  @override
  State<_CorpoDoRecorte> createState() => _CorpoDoRecorteState();
}

class _CorpoDoRecorteState extends State<_CorpoDoRecorte> {
  late final _controle = ControleDoRecorte(imagem: widget.previa.tamanho);
  late final ui.Image _imagem = widget.previa.imagem.clone();

  @override
  void dispose() {
    _controle.dispose();
    _imagem.dispose();
    super.dispose();
  }

  RecorteNaVista get _vista {
    final quadro = _controle.quadro;
    return RecorteNaVista(
      largura: widget.previa.tamanho.width.toInt(),
      altura: widget.previa.tamanho.height.toInt(),
      x: quadro.x,
      y: quadro.y,
      lado: quadro.lado,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return ListenableBuilder(
      listenable: _controle,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Espacos.rodapeDoDialogo),
          AreaDeRecorte(
            controle: _controle,
            preview: _imagem,
            rotulo: textos.configuracoesFotoEnquadramento,
            autofoco: true,
          ),
          const SizedBox(height: Espacos.rodapeDoDialogo),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              BotaoIcone(
                rotulo: textos.configuracoesFotoAfastar,
                icone: const Icon(LucideIcons.zoomOut),
                aoToque: _controle.podeAfastar ? _controle.afastar : null,
              ),
              SizedBox(
                width: Medidas.larguraDoValorDoZoom,
                child: Text(
                  '${(_controle.zoom * 100).round()}%',
                  style: context.tema.apoio,
                  textAlign: TextAlign.center,
                ),
              ),
              BotaoIcone(
                rotulo: textos.configuracoesFotoAproximar,
                icone: const Icon(LucideIcons.zoomIn),
                aoToque: _controle.podeAproximar ? _controle.aproximar : null,
              ),
            ],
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
              Botao(texto: textos.configuracoesPerfilSalvar, aoToque: () => widget.responder(_vista)),
            ],
          ),
        ],
      ),
    );
  }
}
