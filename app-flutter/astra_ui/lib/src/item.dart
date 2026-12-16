import 'package:flutter/widgets.dart';

import 'superficie.dart';
import 'tema.dart';
import 'tokens.dart';

class ItemDeLista extends StatefulWidget {
  const ItemDeLista({
    super.key,
    required this.child,
    this.aoToque,
    this.selecionado = false,
    this.compacto = false,
    this.autofoco = false,
  });

  final Widget child;
  final VoidCallback? aoToque;
  final bool selecionado;
  final bool compacto;
  final bool autofoco;

  @override
  State<ItemDeLista> createState() => _ItemDeListaState();
}

class _ItemDeListaState extends State<ItemDeLista> {
  final _no = FocusNode();
  var _sobre = false;
  var _anel = false;
  var _comFoco = false;

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ativo = widget.aoToque != null;
    final tema = context.tema;
    return MergeSemantics(
      child: Semantics(
        button: ativo,
        selected: ativo ? widget.selecionado : null,
        focusable: ativo,
        focused: ativo ? _comFoco : null,
        onFocus: ativo ? _no.requestFocus : null,
        onTap: widget.aoToque,
        child: FocusableActionDetector(
          focusNode: _no,
          autofocus: widget.autofoco,
          enabled: ativo,
          onFocusChange: (valor) => setState(() => _comFoco = valor),
          onShowFocusHighlight: (valor) => setState(() => _anel = valor),
          actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.aoToque?.call())},
          child: MouseRegion(
            cursor: ativo ? SystemMouseCursors.click : MouseCursor.defer,
            onEnter: (_) => setState(() => _sobre = true),
            onExit: (_) => setState(() => _sobre = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: widget.aoToque,
              onTapDown: (_) => _no.requestFocus(),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: Raios.itemDeLista,
                  border: _anel ? Border.all(color: tema.accent, width: Medidas.anelDeFoco) : null,
                ),
                child: Cartao(
                  raio: Raios.itemDeLista,
                  comBorda: widget.selecionado || tema.comBordaDeRepouso,
                  corDaBorda: tema.comBordaDeRepouso && _sobre && ativo ? tema.borderMid : null,
                  fundo: _sobre && ativo ? tema.hover : null,
                  respiro: EdgeInsets.symmetric(
                    horizontal: Espacos.cartaoX,
                    vertical: widget.compacto ? Espacos.cartaoYCompacto : Espacos.cartaoY,
                  ),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
