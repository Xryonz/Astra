import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'tema.dart';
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
  void remover() {
    if (!aberto) return;
    aberto = false;
    entrada
      ..remove()
      ..dispose();
  }

  entrada = OverlayEntry(
    builder: (_) => _Menu(posicao: posicao, itens: itens, aoRemover: remover),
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

class _Menu extends StatefulWidget {
  const _Menu({required this.posicao, required this.itens, required this.aoRemover});

  final Offset posicao;
  final List<ItemDeMenu> itens;
  final VoidCallback aoRemover;

  @override
  State<_Menu> createState() => _MenuState();
}

class _MenuState extends State<_Menu> {
  var _saindo = false;

  void _fechar() {
    if (_saindo) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      widget.aoRemover();
      return;
    }
    setState(() => _saindo = true);
  }

  void _escolher(ItemDeMenu item) {
    if (_saindo) return;
    _fechar();
    WidgetsBinding.instance.addPostFrameCallback((_) => item.aoEscolher());
  }

  KeyEventResult _aoTecla(FocusNode no, KeyEvent evento) {
    if (evento is KeyUpEvent || evento.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    _fechar();
    return KeyEventResult.handled;
  }

  Widget _painel({required bool autofocar, bool entrando = false}) {
    final painel = _PainelDoMenu(itens: widget.itens, autofocar: autofocar, aoEscolher: _escolher);
    return CustomSingleChildLayout(
      delegate: _PosicaoDoMenu(widget.posicao),
      child: entrando ? _EntradaDoMenu(child: painel) : painel,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_saindo) {
      return IgnorePointer(
        child: ExcludeFocus(
          child: ExcludeSemantics(
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 1, end: 0),
              duration: Duracoes.saidaDoMenu,
              curve: Curvas.easeOutStd,
              onEnd: widget.aoRemover,
              builder: (_, opacidade, filho) => Opacity(opacity: opacidade, child: filho),
              child: _painel(autofocar: false),
            ),
          ),
        ),
      );
    }
    return FocusScope(
      autofocus: true,
      onKeyEvent: _aoTecla,
      child: Stack(
        children: [
          ModalBarrier(onDismiss: _fechar),
          _painel(autofocar: true, entrando: !MediaQuery.disableAnimationsOf(context)),
        ],
      ),
    );
  }
}

class _EntradaDoMenu extends StatelessWidget {
  const _EntradaDoMenu({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: 1),
    duration: Duracoes.entradaDoMenu,
    curve: Curvas.easeOutStd,
    builder: (_, avanco, filho) => Opacity(
      opacity: avanco,
      child: Transform.scale(
        scale: Medidas.escalaDaEntradaDoMenu + (1 - Medidas.escalaDaEntradaDoMenu) * avanco,
        alignment: Alignment.topLeft,
        child: filho,
      ),
    ),
    child: child,
  );
}

class _PainelDoMenu extends StatelessWidget {
  const _PainelDoMenu({required this.itens, required this.autofocar, required this.aoEscolher});

  final List<ItemDeMenu> itens;
  final bool autofocar;
  final ValueChanged<ItemDeMenu> aoEscolher;

  @override
  Widget build(BuildContext context) => IntrinsicWidth(
    child: DecoratedBox(
      decoration: BoxDecoration(color: context.tema.overlay, borderRadius: Raios.painelDeMenu, boxShadow: Sombras.menu),
      child: Padding(
        padding: const EdgeInsets.all(Espacos.respiroDoMenu),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: Medidas.larguraMinimaDoMenu),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (posicao, item) in itens.indexed)
                _ItemDoMenu(
                  item: item,
                  autofoco: autofocar && posicao == 0,
                  primeiro: posicao == 0,
                  ultimo: posicao == itens.length - 1,
                  aoEscolher: () => aoEscolher(item),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ItemDoMenu extends StatefulWidget {
  const _ItemDoMenu({
    required this.item,
    required this.autofoco,
    required this.primeiro,
    required this.ultimo,
    required this.aoEscolher,
  });

  final ItemDeMenu item;
  final bool autofoco;
  final bool primeiro;
  final bool ultimo;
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

  BorderRadius get _forma => _sobre
      ? const BorderRadius.all(Raios.itemDeMenuArredondado)
      : BorderRadius.vertical(
          top: widget.primeiro ? Raios.itemDeMenuArredondado : Raios.itemDeMenu,
          bottom: widget.ultimo ? Raios.itemDeMenuArredondado : Raios.itemDeMenu,
        );

  @override
  Widget build(BuildContext context) {
    final perigo = widget.item.perigo;
    final camada = perigo ? Cores.perigoFraco : context.tema.camadaSobre;
    final fundo = _sobre ? camada : camada.withValues(alpha: 0);
    final cor = perigo ? Cores.danger : (_sobre ? context.tema.text1 : context.tema.text2);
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
              borderRadius: _forma,
              border: _anel ? Border.all(color: context.tema.accent, width: Medidas.anelDeFoco) : null,
            ),
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duracoes.resposta,
              curve: Curvas.easeOutStd,
              decoration: BoxDecoration(color: fundo, borderRadius: _forma),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Espacos.campoX, vertical: Espacos.rodapeDoDialogo),
                child: Text(widget.item.rotulo, style: context.tema.corpo.copyWith(color: cor)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
