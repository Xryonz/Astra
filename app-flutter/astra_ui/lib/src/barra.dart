import 'dart:async';

import 'package:flutter/widgets.dart';

import 'fundo_da_janela.dart';
import 'tema.dart';
import 'tokens.dart';

const _passo = Medidas.alvoDoIcone + Espacos.respiroDoMenu;
const _larguraMaximaDoBalao = 220.0;
const _circulo = BorderRadius.all(Radius.circular(Medidas.alvoDoIcone / 2));

class BarraLateral extends StatefulWidget {
  const BarraLateral({super.key, required this.filhos, this.selecionado});

  final List<Widget> filhos;
  final int? selecionado;

  @override
  State<BarraLateral> createState() => _BarraLateralState();
}

class _BarraLateralState extends State<BarraLateral> {
  var _sobe = false;

  @override
  void didUpdateWidget(BarraLateral antigo) {
    super.didUpdateWidget(antigo);
    if ((antigo.selecionado, widget.selecionado) case (final antes?, final agora?)) {
      _sobe = agora < antes;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduzir = MediaQuery.disableAnimationsOf(context);
    final frente = reduzir ? Duration.zero : Duracoes.painel;
    final tras = reduzir ? Duration.zero : Duracoes.bordaDoPainel;
    return SizedBox(
      width: Medidas.alvoDoIcone + Espacos.respiroDoMenu * 2,
      child: ClipRRect(
        borderRadius: Raios.pilula,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: corSobreOFundo(context, context.tema.raised),
            borderRadius: Raios.pilula,
            border: context.tema.comBordaDeRepouso
                ? Border.all(color: context.tema.borderMid, width: Medidas.bordaFina)
                : null,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(Espacos.respiroDoMenu),
            children: [
              SizedBox(
                width: Medidas.alvoDoIcone,
                height: widget.filhos.length * _passo - Espacos.respiroDoMenu,
                child: Stack(
                  children: [
                    Column(
                      spacing: Espacos.respiroDoMenu,
                      children: [
                        for (final filho in widget.filhos)
                          SizedBox.square(dimension: Medidas.alvoDoIcone, child: filho),
                      ],
                    ),
                    if (widget.selecionado case final indice?)
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: indice * _passo),
                        duration: _sobe ? frente : tras,
                        curve: Curvas.espacial,
                        builder: (context, topo, _) => TweenAnimationBuilder<double>(
                          tween: Tween(end: indice * _passo + Medidas.alvoDoIcone),
                          duration: _sobe ? tras : frente,
                          curve: Curvas.espacial,
                          builder: (context, base, _) => Positioned(
                            left: 0,
                            right: 0,
                            top: topo,
                            height: base - topo,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: Raios.itemDaBarra,
                                  border: Border.fromBorderSide(
                                    BorderSide(color: context.tema.accent, width: Medidas.bordaFina),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ItemDaBarra extends StatefulWidget {
  const ItemDaBarra({
    super.key,
    required this.rotulo,
    required this.child,
    this.aoToque,
    this.selecionado = false,
    this.balao,
  });

  final String rotulo;
  final Widget child;
  final VoidCallback? aoToque;
  final bool selecionado;
  final Widget? balao;

  @override
  State<ItemDaBarra> createState() => _ItemDaBarraState();
}

class _ItemDaBarraState extends State<ItemDaBarra> {
  final _no = FocusNode();
  final _ancora = LayerLink();
  final _portal = OverlayPortalController();
  Timer? _atraso;
  var _sobre = false;
  var _anel = false;
  var _comFoco = false;

  @override
  void dispose() {
    _atraso?.cancel();
    _no.dispose();
    super.dispose();
  }

  void _atualizarBalao() {
    _atraso?.cancel();
    if (widget.balao == null) return;
    if (_sobre || _anel) {
      _atraso = Timer(Duracoes.atrasoDoBalao, _portal.show);
    } else {
      _portal.hide();
    }
  }

  Widget _balaoDeFora(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: CompositedTransformFollower(
      link: _ancora,
      targetAnchor: Alignment.centerRight,
      followerAnchor: Alignment.centerLeft,
      offset: const Offset(Espacos.rodapeDoDialogo, 0),
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duracoes.resposta,
            curve: Curvas.easeOutStd,
            builder: (context, valor, filho) => Opacity(opacity: valor, child: filho),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _larguraMaximaDoBalao),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.tema.overlay,
                  borderRadius: Raios.balao,
                  border: Border.all(color: context.tema.borderDim, width: Medidas.bordaFina),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Espacos.dicaX, vertical: Espacos.dicaY),
                  child: widget.balao,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ativo = widget.aoToque != null;
    final forma = widget.selecionado ? Raios.itemDaBarra : _circulo;
    return CompositedTransformTarget(
      link: _ancora,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: _balaoDeFora,
        child: Semantics(
          container: true,
          label: widget.rotulo,
          excludeSemantics: true,
          button: ativo,
          selected: ativo ? widget.selecionado : null,
          focusable: ativo,
          focused: ativo ? _comFoco : null,
          onFocus: ativo ? _no.requestFocus : null,
          onTap: widget.aoToque,
          child: FocusableActionDetector(
            enabled: ativo,
            focusNode: _no,
            onFocusChange: (valor) => setState(() => _comFoco = valor),
            onShowFocusHighlight: (valor) {
              setState(() => _anel = valor);
              _atualizarBalao();
            },
            actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.aoToque?.call())},
            child: MouseRegion(
              cursor: ativo ? SystemMouseCursors.click : MouseCursor.defer,
              onEnter: (_) {
                setState(() => _sobre = true);
                _atualizarBalao();
              },
              onExit: (_) {
                setState(() => _sobre = false);
                _atualizarBalao();
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: widget.aoToque,
                onTapDown: (_) => _no.requestFocus(),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: forma,
                    border: _anel ? Border.all(color: context.tema.accent, width: Medidas.anelDeFoco) : null,
                  ),
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duracoes.estado,
                    curve: Curvas.easeOutStd,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _sobre && ativo ? context.tema.hover : context.tema.overlay,
                      borderRadius: forma,
                      border: context.tema.comBordaDeRepouso
                          ? Border.all(color: context.tema.borderMid, width: Medidas.bordaFina)
                          : null,
                    ),
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
