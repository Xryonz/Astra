import 'package:flutter/widgets.dart';

import 'tema.dart';
import 'tokens.dart';

class LinhaDeOpcoes<T> extends StatelessWidget {
  const LinhaDeOpcoes({
    super.key,
    required this.rotulo,
    required this.descricao,
    required this.opcoes,
    required this.escolhida,
    required this.aoEscolher,
  });

  final String rotulo;
  final String descricao;
  final List<({T valor, String rotulo})> opcoes;
  final T escolhida;
  final ValueChanged<T> aoEscolher;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: rotulo,
    hint: descricao,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Medidas.alturaDaLinhaDeConfiguracao),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Espacos.respiroDoDialogo, vertical: Espacos.campoY),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Espacos.cartaoX,
          runSpacing: Espacos.cartaoY,
          children: [
            ExcludeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(rotulo, style: context.tema.corpo),
                  Text(descricao, style: context.tema.apoio),
                ],
              ),
            ),
            Segmentos<T>(opcoes: opcoes, escolhida: escolhida, aoEscolher: aoEscolher),
          ],
        ),
      ),
    ),
  );
}

class Segmentos<T> extends StatelessWidget {
  const Segmentos({super.key, required this.opcoes, required this.escolhida, required this.aoEscolher});

  final List<({T valor, String rotulo})> opcoes;
  final T escolhida;
  final ValueChanged<T> aoEscolher;

  @override
  Widget build(BuildContext context) => RadioGroup<T>(
    groupValue: escolhida,
    onChanged: (valor) {
      if (valor != null) aoEscolher(valor);
    },
    child: DecoratedBox(
      decoration: BoxDecoration(color: context.tema.overlay, borderRadius: Raios.chave),
      child: Padding(
        padding: const EdgeInsets.all(Espacos.encaixeDoSegmento),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Espacos.encaixeDoSegmento,
          children: [for (final opcao in opcoes) _Segmento<T>(valor: opcao.valor, rotulo: opcao.rotulo)],
        ),
      ),
    ),
  );
}

class _Segmento<T> extends StatefulWidget {
  const _Segmento({required this.valor, required this.rotulo});

  final T valor;
  final String rotulo;

  @override
  State<_Segmento<T>> createState() => _SegmentoState<T>();
}

class _SegmentoState<T> extends State<_Segmento<T>> {
  final _no = FocusNode();

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duracao = MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duracoes.estado;
    return RawRadio<T>(
      value: widget.valor,
      mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
      toggleable: false,
      focusNode: _no,
      autofocus: false,
      groupRegistry: RadioGroup.maybeOf<T>(context),
      enabled: true,
      builder: (context, estado) {
        final escolhida = estado.states.contains(WidgetState.selected);
        final sobre = estado.states.contains(WidgetState.hovered);
        final anel = estado.states.contains(WidgetState.focused);
        return Listener(
          onPointerDown: (_) => _no.requestFocus(),
          child: AnimatedContainer(
            duration: duracao,
            curve: Curvas.easeOutStd,
            height: Medidas.alturaDoBotao,
            padding: const EdgeInsets.all(Medidas.anelDeFoco),
            decoration: BoxDecoration(
              color: escolhida
                  ? context.tema.accent
                  : sobre
                  ? context.tema.hover
                  : Cores.transparente,
              borderRadius: Raios.padrao,
            ),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: Raios.itemDePainel,
                border: anel
                    ? Border.all(color: escolhida ? Cores.textInv : context.tema.accent, width: Medidas.anelDeFoco)
                    : null,
              ),
              child: Center(
                widthFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Espacos.botaoX),
                  child: AnimatedDefaultTextStyle(
                    duration: duracao,
                    curve: Curvas.easeOutStd,
                    style: context.tema.rotulo.copyWith(color: escolhida ? Cores.textInv : context.tema.text2),
                    child: Text(widget.rotulo),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
