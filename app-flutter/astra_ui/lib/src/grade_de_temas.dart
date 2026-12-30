import 'dart:math';

import 'package:flutter/widgets.dart';

import 'superficie.dart';
import 'tema.dart';
import 'temas_predefinidos.dart';
import 'tokens.dart';

typedef TitulosDasFamilias = ({String neutro, String quente, String frio});

class GradeDeTemas extends StatelessWidget {
  const GradeDeTemas({
    super.key,
    required this.destaque,
    required this.fundo,
    required this.titulos,
    required this.aoEscolher,
  });

  final String destaque;
  final String fundo;
  final TitulosDasFamilias titulos;
  final ValueChanged<TemaPredefinido> aoEscolher;

  String _titulo(FamiliaDeTema familia) => switch (familia) {
    FamiliaDeTema.neutro => titulos.neutro,
    FamiliaDeTema.quente => titulos.quente,
    FamiliaDeTema.frio => titulos.frio,
  };

  @override
  Widget build(BuildContext context) {
    final atual = temasPredefinidos.where((tema) => tema.destaque == destaque && tema.fundo == fundo).firstOrNull;
    return RadioGroup<String>(
      groupValue: atual?.id,
      onChanged: (id) {
        final escolhido = temasPredefinidos.where((tema) => tema.id == id).firstOrNull;
        if (escolhido != null) aoEscolher(escolhido);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Espacos.respiroDoDialogo,
        children: [
          for (final familia in FamiliaDeTema.values)
            _GrupoDeTemas(
              titulo: _titulo(familia),
              temas: [
                for (final tema in temasPredefinidos)
                  if (tema.familia == familia) tema,
              ],
            ),
        ],
      ),
    );
  }
}

class _GrupoDeTemas extends StatelessWidget {
  const _GrupoDeTemas({required this.titulo, required this.temas});

  final String titulo;
  final List<TemaPredefinido> temas;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Espacos.rotuloAoCampo,
    children: [
      Semantics(
        header: true,
        child: Text(titulo, style: context.tema.rotulo),
      ),
      LayoutBuilder(
        builder: (context, caixa) {
          final largura = (caixa.maxWidth - (Medidas.colunasDeTemas - 1) * Espacos.cartaoX) / Medidas.colunasDeTemas;
          return Wrap(
            spacing: Espacos.cartaoX,
            runSpacing: Espacos.cartaoX,
            children: [
              for (final tema in temas)
                SizedBox(
                  width: largura,
                  child: _CartaoDeTema(tema: tema),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _CartaoDeTema extends StatefulWidget {
  const _CartaoDeTema({required this.tema});

  final TemaPredefinido tema;

  @override
  State<_CartaoDeTema> createState() => _CartaoDeTemaState();
}

class _CartaoDeTemaState extends State<_CartaoDeTema> {
  final _no = FocusNode();

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawRadio<String>(
    value: widget.tema.id,
    mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
    toggleable: false,
    focusNode: _no,
    autofocus: false,
    groupRegistry: RadioGroup.maybeOf<String>(context),
    enabled: true,
    builder: (context, estado) => Listener(
      onPointerDown: (_) => _no.requestFocus(),
      child: _Moldura(
        tema: widget.tema,
        escolhido: estado.states.contains(WidgetState.selected),
        sobre: estado.states.contains(WidgetState.hovered),
        anel: estado.states.contains(WidgetState.focused),
      ),
    ),
  );
}

class _Moldura extends StatelessWidget {
  const _Moldura({required this.tema, required this.escolhido, required this.sobre, required this.anel});

  final TemaPredefinido tema;
  final bool escolhido;
  final bool sobre;
  final bool anel;

  @override
  Widget build(BuildContext context) {
    final atual = context.tema;
    final ultimo = atual.superficies.length - 1;
    final nivel = min(NivelDeSuperficie.of(context) + 1, ultimo);
    final subiu = escolhido || sobre;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: Raios.painelDeMenu,
        border: anel ? Border.all(color: atual.accent, width: Medidas.anelDeFoco) : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(Medidas.anelDeFoco),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: corDaSuperficie(atual, nivel + (subiu ? 1 : 0)),
            borderRadius: Raios.padrao,
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: Raios.padrao,
              border: escolhido ? Border.all(color: atual.accent, width: Medidas.bordaFina) : null,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Espacos.cartaoX, vertical: Espacos.cartaoY),
              child: Row(
                spacing: Espacos.cartaoX,
                children: [
                  _Amostra(
                    tema: Tema.derivar(destaque: tema.destaque, fundo: tema.fundo),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tema.nome, style: atual.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(tema.frase, style: atual.apoio, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Amostra extends StatelessWidget {
  const _Amostra({required this.tema});

  final Tema tema;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: tema.vazio, borderRadius: Raios.itemDePainel),
    child: Padding(
      padding: const EdgeInsets.all(Espacos.encaixeDoSegmento),
      child: SizedBox(
        width: Medidas.larguraDaAmostraDeTema - 2 * Espacos.encaixeDoSegmento,
        height: Medidas.alturaDaAmostraDeTema - 2 * Espacos.encaixeDoSegmento,
        child: DecoratedBox(
          decoration: BoxDecoration(color: tema.raised, borderRadius: const BorderRadius.all(Raios.itemDeMenu)),
          child: Center(
            child: SizedBox.square(
              dimension: Medidas.pontoDaAmostraDeTema,
              child: DecoratedBox(
                decoration: BoxDecoration(color: tema.accent, shape: BoxShape.circle),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
