import 'package:flutter/widgets.dart';

import 'tema.dart';
import 'tokens.dart';

class LinhaDeChave extends StatefulWidget {
  const LinhaDeChave({
    super.key,
    required this.rotulo,
    required this.descricao,
    required this.ligada,
    required this.aoMudar,
    this.autofoco = false,
  });

  final String rotulo;
  final String descricao;
  final bool ligada;
  final ValueChanged<bool> aoMudar;
  final bool autofoco;

  @override
  State<LinhaDeChave> createState() => _LinhaDeChaveState();
}

class _LinhaDeChaveState extends State<LinhaDeChave> {
  final _no = FocusNode();
  var _sobre = false;
  var _anel = false;
  var _comFoco = false;

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  void _alternar() => widget.aoMudar(!widget.ligada);

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      toggled: widget.ligada,
      focusable: true,
      focused: _comFoco,
      onFocus: _no.requestFocus,
      onTap: _alternar,
      child: FocusableActionDetector(
        focusNode: _no,
        autofocus: widget.autofoco,
        onFocusChange: (valor) => setState(() => _comFoco = valor),
        onShowFocusHighlight: (valor) => setState(() => _anel = valor),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _alternar();
              return null;
            },
          ),
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _sobre = true),
          onExit: (_) => setState(() => _sobre = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _alternar,
            onTapDown: (_) => _no.requestFocus(),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: Raios.itemDeLista,
                border: _anel ? Border.all(color: context.tema.accent, width: Medidas.anelDeFoco) : null,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _sobre ? context.tema.hover : Cores.transparente,
                  borderRadius: Raios.itemDeLista,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: Medidas.alturaDaLinhaDeConfiguracao),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Espacos.respiroDoDialogo, vertical: Espacos.campoY),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.rotulo, style: context.tema.corpo),
                              Text(widget.descricao, style: context.tema.apoio),
                            ],
                          ),
                        ),
                        const SizedBox(width: Espacos.cartaoX),
                        _Trilho(ligada: widget.ligada),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Trilho extends StatelessWidget {
  const _Trilho({required this.ligada});

  final bool ligada;

  @override
  Widget build(BuildContext context) {
    final duracao = MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duracoes.estado;
    return AnimatedContainer(
      duration: duracao,
      curve: Curvas.easeOutStd,
      width: Medidas.larguraDoTrilho,
      height: Medidas.alturaDoTrilho,
      padding: const EdgeInsets.all(Medidas.margemDaBolinha),
      decoration: BoxDecoration(color: ligada ? context.tema.accent : context.tema.overlay, borderRadius: Raios.chave),
      foregroundDecoration: BoxDecoration(
        borderRadius: Raios.chave,
        border: Border.all(color: ligada ? context.tema.accent : context.tema.borderMid, width: Medidas.bordaFina),
      ),
      child: AnimatedAlign(
        duration: duracao,
        curve: Curvas.easeOutStd,
        alignment: ligada ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedContainer(
          duration: duracao,
          curve: Curvas.easeOutStd,
          width: Medidas.bolinhaDoTrilho,
          height: Medidas.bolinhaDoTrilho,
          decoration: BoxDecoration(shape: BoxShape.circle, color: ligada ? context.tema.vazio : context.tema.text3),
        ),
      ),
    );
  }
}
