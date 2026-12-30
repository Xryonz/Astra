import 'package:flutter/widgets.dart';

import 'linhas_de_configuracao.dart';
import 'tema.dart';
import 'tokens.dart';

class ListaDeEscolha<T> extends StatelessWidget {
  const ListaDeEscolha({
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
    explicitChildNodes: true,
    label: rotulo,
    hint: descricao,
    child: GrupoDeConfiguracao(
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Espacos.respiroDoDialogo, vertical: Espacos.campoY),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rotulo, style: context.tema.corpo),
                Text(descricao, style: context.tema.apoio),
              ],
            ),
          ),
        ),
        RadioGroup<T>(
          groupValue: escolhida,
          onChanged: (valor) {
            if (valor != null) aoEscolher(valor);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final opcao in opcoes)
                _Escolha<T>(key: ValueKey(opcao.valor), valor: opcao.valor, rotulo: opcao.rotulo),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Escolha<T> extends StatefulWidget {
  const _Escolha({super.key, required this.valor, required this.rotulo});

  final T valor;
  final String rotulo;

  @override
  State<_Escolha<T>> createState() => _EscolhaState<T>();
}

class _EscolhaState<T> extends State<_Escolha<T>> {
  final _no = FocusNode();

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: RawRadio<T>(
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
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: Raios.itemDeLista,
              border: anel ? Border.all(color: context.tema.accent, width: Medidas.anelDeFoco) : null,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: sobre ? context.tema.hover : Cores.transparente,
                borderRadius: Raios.itemDeLista,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Medidas.alturaDoBotao),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Espacos.respiroDoDialogo,
                    vertical: Espacos.cartaoYCompacto,
                  ),
                  child: Row(
                    children: [
                      _Marca(ligada: escolhida),
                      const SizedBox(width: Espacos.cartaoX),
                      Expanded(
                        child: Text(
                          widget.rotulo,
                          style: escolhida
                              ? context.tema.corpo
                              : context.tema.corpo.copyWith(color: context.tema.text2),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _Marca extends StatelessWidget {
  const _Marca({required this.ligada});

  final bool ligada;

  @override
  Widget build(BuildContext context) => Container(
    width: Medidas.bolinhaDoTrilho,
    height: Medidas.bolinhaDoTrilho,
    padding: const EdgeInsets.all(Medidas.margemDaBolinha),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: ligada ? context.tema.accent : context.tema.borderMid, width: Medidas.bordaFina),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: ligada ? context.tema.accent : Cores.transparente),
    ),
  );
}
