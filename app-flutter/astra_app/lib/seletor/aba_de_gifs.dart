import 'dart:async';

import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/seletor/controle_de_gifs.dart';
import 'package:astra_app/seletor/grade_do_seletor.dart';
import 'package:astra_app/src/rust/api/gifs.dart' show Gif, PaginaDeGifs;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AbaDeGifs extends StatefulWidget {
  const AbaDeGifs({super.key, required this.listar, required this.aoEscolher});

  final Future<PaginaDeGifs> Function({String? termo, String? posicao}) listar;
  final ValueChanged<Gif> aoEscolher;

  @override
  State<AbaDeGifs> createState() => _AbaDeGifsState();
}

class _AbaDeGifsState extends State<AbaDeGifs> {
  late final _controle = ControleDeGifs(widget.listar)..addListener(_aoMudar);
  final _texto = TextEditingController();

  @override
  void dispose() {
    _controle.dispose();
    _texto.dispose();
    super.dispose();
  }

  void _aoMudar() => setState(() {});

  Widget _estado(Textos textos) => switch (_controle.etapa) {
    EtapaDosGifs.carregando => Text(textos.seletorCarregando, style: context.tema.apoio),
    EtapaDosGifs.vazios => Text(
      _controle.termo.isEmpty ? textos.seletorGifsSemDestaques : textos.seletorGifsVazio(_controle.termo),
      style: context.tema.apoio,
    ),
    EtapaDosGifs.falha => Falha(erro: _controle.erro!, tentarDeNovo: _controle.recarregar),
    EtapaDosGifs.prontos => const SizedBox.shrink(),
  };

  Widget _rodape(Textos textos) {
    if (_controle.falhouMais) return Falha(erro: _controle.erro!, tentarDeNovo: () => unawaited(_controle.mais()));
    if (!_controle.temMais) return const SizedBox.shrink();
    return Botao(
      texto: _controle.buscandoMais ? textos.seletorCarregando : textos.seletorMais,
      aoToque: _controle.buscandoMais ? null : () => unawaited(_controle.mais()),
      variante: VarianteDeBotao.secundario,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    String contador(int restante) =>
        restante < 0 ? textos.configuracoesPerfilExcede(-restante) : textos.configuracoesPerfilRestam(restante);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Campo(
          rotulo: textos.seletorRotuloDoCampo,
          controle: _texto,
          aoMudar: _controle.mudar,
          autofoco: true,
          limite: termoMaximoDosGifs,
          rotuloDoContador: contador,
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        Semantics(liveRegion: true, child: _estado(textos)),
        if (_controle.gifs.isNotEmpty) ...[
          const SizedBox(height: Espacos.rodapeDoDialogo),
          Flexible(
            child: GradeDoSeletor(
              ajuste: BoxFit.cover,
              imagens: [
                for (final gif in _controle.gifs)
                  ImagemDoSeletor(
                    rotulo: gif.titulo,
                    endereco: gif.miniatura,
                    aoEscolher: () => widget.aoEscolher(gif),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Espacos.rodapeDoDialogo),
          _rodape(textos),
        ],
      ],
    );
  }
}
