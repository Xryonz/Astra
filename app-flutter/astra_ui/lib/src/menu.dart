import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'tokens.dart';

class ItemDeMenu {
  const ItemDeMenu({required this.rotulo, required this.aoEscolher, this.perigo = false});

  final String rotulo;
  final VoidCallback aoEscolher;
  final bool perigo;
}

void abrirMenuDeContexto(BuildContext context, {required Offset posicao, required List<ItemDeMenu> itens}) {
  late final OverlayEntry entrada;
  var aberto = true;
  void fechar() {
    if (!aberto) return;
    aberto = false;
    entrada
      ..remove()
      ..dispose();
  }

  entrada = OverlayEntry(
    builder: (_) => _Menu(
      posicao: posicao,
      itens: itens,
      aoFechar: fechar,
      aoEscolher: (item) {
        fechar();
        WidgetsBinding.instance.addPostFrameCallback((_) => item.aoEscolher());
      },
    ),
  );
  Overlay.of(context).insert(entrada);
}

class _PosicaoDoMenu extends SingleChildLayoutDelegate {
  const _PosicaoDoMenu(this.posicao);

  final Offset posicao;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size tela, Size menu) => Offset(
    posicao.dx.clamp(
      Espacos.rodapeDoDialogo,
      max(Espacos.rodapeDoDialogo, tela.width - menu.width - Espacos.rodapeDoDialogo),
    ),
    posicao.dy.clamp(
      Espacos.rodapeDoDialogo,
      max(Espacos.rodapeDoDialogo, tela.height - menu.height - Espacos.rodapeDoDialogo),
    ),
  );

  @override
  bool shouldRelayout(_PosicaoDoMenu antigo) => antigo.posicao != posicao;
}

class _Menu extends StatelessWidget {
  const _Menu({required this.posicao, required this.itens, required this.aoFechar, required this.aoEscolher});

  final Offset posicao;
  final List<ItemDeMenu> itens;
  final VoidCallback aoFechar;
  final ValueChanged<ItemDeMenu> aoEscolher;

  KeyEventResult _aoTecla(FocusNode no, KeyEvent evento) {
    if (evento is KeyUpEvent || evento.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    aoFechar();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => FocusScope(
    autofocus: true,
    onKeyEvent: _aoTecla,
    child: Stack(
      children: [
        ModalBarrier(onDismiss: aoFechar),
        CustomSingleChildLayout(
          delegate: _PosicaoDoMenu(posicao),
          child: IntrinsicWidth(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Cores.overlay,
                borderRadius: Raios.painel,
                border: Border.all(color: Cores.borderDim, width: Medidas.bordaFina),
              ),
              child: Padding(
                padding: const EdgeInsets.all(Espacos.respiroDoMenu),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (posicao, item) in itens.indexed)
                      _ItemDoMenu(item: item, autofoco: posicao == 0, aoEscolher: () => aoEscolher(item)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _ItemDoMenu extends StatefulWidget {
  const _ItemDoMenu({required this.item, required this.autofoco, required this.aoEscolher});

  final ItemDeMenu item;
  final bool autofoco;
  final VoidCallback aoEscolher;

  @override
  State<_ItemDoMenu> createState() => _ItemDoMenuState();
}

class _ItemDoMenuState extends State<_ItemDoMenu> {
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
    final perigo = widget.item.perigo;
    final fundo = !_sobre ? Cores.transparente : (perigo ? Cores.perigoFracoSobre : Cores.hover);
    final cor = perigo ? Cores.danger : (_sobre ? Cores.text1 : Cores.text2);
    return Semantics(
      button: true,
      focused: _comFoco,
      label: widget.item.rotulo,
      excludeSemantics: true,
      onTap: widget.aoEscolher,
      onFocus: _no.requestFocus,
      child: FocusableActionDetector(
        focusNode: _no,
        autofocus: widget.autofoco,
        onFocusChange: (valor) => setState(() => _comFoco = valor),
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (valor) => setState(() => _sobre = valor),
        onShowFocusHighlight: (valor) => setState(() => _anel = valor),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.aoEscolher())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.aoEscolher,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: Raios.itemDePainel,
              border: _anel ? Border.all(color: Cores.accent, width: Medidas.anelDeFoco) : null,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(color: fundo, borderRadius: Raios.itemDePainel),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Espacos.campoX, vertical: Espacos.rodapeDoDialogo),
                child: Text(widget.item.rotulo, style: Tipos.corpo.copyWith(color: cor)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
