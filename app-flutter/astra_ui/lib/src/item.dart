import 'package:flutter/widgets.dart';

import 'tokens.dart';

class ItemDeLista extends StatefulWidget {
  const ItemDeLista({super.key, required this.child});

  final Widget child;

  @override
  State<ItemDeLista> createState() => _ItemDeListaState();
}

class _ItemDeListaState extends State<ItemDeLista> {
  final _no = FocusNode();
  var _anel = false;
  var _comFoco = false;

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      focusable: true,
      focused: _comFoco,
      onFocus: _no.requestFocus,
      child: FocusableActionDetector(
        focusNode: _no,
        onFocusChange: (valor) => setState(() => _comFoco = valor),
        onShowFocusHighlight: (valor) => setState(() => _anel = valor),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: (_) => _no.requestFocus(),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: Raios.padrao,
              border: _anel ? Border.all(color: Cores.accent, width: Medidas.anelDeFoco) : null,
            ),
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}
