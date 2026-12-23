import 'package:flutter/widgets.dart';

import 'tema.dart';
import 'tokens.dart';

enum VarianteDeBotao { principal, secundario, perigo }

Duration _duracaoDeResposta(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duracoes.resposta;

class _Alvo extends StatefulWidget {
  const _Alvo({
    required this.rotulo,
    required this.aoToque,
    required this.forma,
    required this.construir,
    this.autofoco = false,
  });

  final String rotulo;
  final VoidCallback? aoToque;
  final BorderRadius forma;
  final Widget Function(BuildContext contexto, bool sobre) construir;
  final bool autofoco;

  @override
  State<_Alvo> createState() => _AlvoState();
}

class _AlvoState extends State<_Alvo> {
  final _no = FocusNode();
  var _sobre = false;
  var _apertado = false;
  var _foco = false;
  var _comFoco = false;

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ativo = widget.aoToque != null;
    return Semantics(
      container: true,
      button: true,
      enabled: ativo,
      focusable: ativo,
      focused: ativo ? _comFoco : null,
      label: widget.rotulo,
      excludeSemantics: true,
      onTap: widget.aoToque,
      onFocus: ativo ? _no.requestFocus : null,
      child: FocusableActionDetector(
        focusNode: _no,
        autofocus: widget.autofoco,
        onFocusChange: (valor) => setState(() => _comFoco = valor),
        enabled: ativo,
        mouseCursor: ativo ? SystemMouseCursors.click : MouseCursor.defer,
        onShowHoverHighlight: (valor) => setState(() => _sobre = valor),
        onShowFocusHighlight: (valor) => setState(() => _foco = valor),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.aoToque?.call())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.aoToque,
          onTapDown: ativo
              ? (_) {
                  _no.requestFocus();
                  setState(() => _apertado = true);
                }
              : null,
          onTapUp: (_) => setState(() => _apertado = false),
          onTapCancel: () => setState(() => _apertado = false),
          child: AnimatedScale(
            scale: _apertado ? Medidas.escalaDoAperto : 1,
            duration: _duracaoDeResposta(context),
            curve: Curvas.easeOutStd,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: widget.forma,
                border: _foco ? Border.all(color: context.tema.accent, width: Medidas.anelDeFoco) : null,
              ),
              child: widget.construir(context, _sobre && ativo),
            ),
          ),
        ),
      ),
    );
  }
}

class Botao extends StatelessWidget {
  const Botao({
    super.key,
    required this.texto,
    required this.aoToque,
    this.variante = VarianteDeBotao.principal,
    this.autofoco = false,
  });

  final String texto;
  final VoidCallback? aoToque;
  final VarianteDeBotao variante;
  final bool autofoco;

  @override
  Widget build(BuildContext context) => _Alvo(
    rotulo: texto,
    aoToque: aoToque,
    forma: Raios.botao,
    autofoco: autofoco,
    construir: (contexto, sobre) {
      final (fundo, cor) = switch (variante) {
        VarianteDeBotao.principal => (sobre ? context.tema.active : context.tema.hover, context.tema.text1),
        VarianteDeBotao.secundario => (
          sobre ? context.tema.hover : Cores.transparente,
          sobre ? context.tema.text1 : context.tema.text2,
        ),
        VarianteDeBotao.perigo => (sobre ? Cores.perigoFracoSobre : Cores.perigoFraco, Cores.danger),
      };
      return AnimatedContainer(
        duration: _duracaoDeResposta(contexto),
        curve: Curvas.easeOutStd,
        height: Medidas.alturaDoBotao,
        padding: const EdgeInsets.symmetric(horizontal: Espacos.botaoX),
        decoration: BoxDecoration(color: fundo, borderRadius: Raios.botao),
        child: Center(
          widthFactor: 1,
          child: Text(texto, style: context.tema.corpo.copyWith(color: aoToque == null ? context.tema.text3 : cor)),
        ),
      );
    },
  );
}

class BotaoIcone extends StatelessWidget {
  const BotaoIcone({
    super.key,
    required this.rotulo,
    required this.icone,
    required this.aoToque,
    this.marcado = false,
    this.perigo = false,
    this.pequeno = false,
  }) : assert(!(marcado && perigo));

  final String rotulo;
  final Widget icone;
  final VoidCallback? aoToque;
  final bool marcado;
  final bool perigo;
  final bool pequeno;

  @override
  Widget build(BuildContext context) => _Alvo(
    rotulo: rotulo,
    aoToque: aoToque,
    forma: Raios.botao,
    construir: (contexto, sobre) {
      final (fundo, cor) = switch ((marcado, perigo)) {
        _ when aoToque == null => (Cores.transparente, context.tema.text3),
        (true, _) => (context.tema.text1, context.tema.vazio),
        (_, true) => (sobre ? Cores.perigoFracoSobre : Cores.perigoFraco, Cores.danger),
        _ => (sobre ? context.tema.hover : Cores.transparente, sobre ? context.tema.text1 : context.tema.text2),
      };
      return AnimatedContainer(
        duration: _duracaoDeResposta(contexto),
        curve: Curvas.easeOutStd,
        width: pequeno ? Medidas.alvoMinimo : Medidas.alvoDoIcone,
        height: pequeno ? Medidas.alvoMinimo : Medidas.alvoDoIcone,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: fundo, borderRadius: Raios.botao),
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: cor),
          duration: _duracaoDeResposta(contexto),
          curve: Curvas.easeOutStd,
          builder: (_, atual, filho) => IconTheme(
            data: IconThemeData(color: atual, size: pequeno ? Medidas.iconeDoBotaoPequeno : Medidas.icone),
            child: filho!,
          ),
          child: icone,
        ),
      );
    },
  );
}

class CelulaDeImagem extends StatelessWidget {
  const CelulaDeImagem({
    super.key,
    required this.rotulo,
    required this.aoToque,
    required this.child,
    this.autofoco = false,
  });

  final String rotulo;
  final VoidCallback aoToque;
  final Widget child;
  final bool autofoco;

  @override
  Widget build(BuildContext context) => _Alvo(
    rotulo: rotulo,
    aoToque: aoToque,
    forma: Raios.padrao,
    autofoco: autofoco,
    construir: (contexto, sobre) => ClipRRect(
      borderRadius: Raios.padrao,
      child: ColoredBox(
        color: contexto.tema.overlay,
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (sobre) ColoredBox(color: contexto.tema.camadaSobre),
          ],
        ),
      ),
    ),
  );
}

class BotaoDeVoltar extends StatelessWidget {
  const BotaoDeVoltar({
    super.key,
    required this.destino,
    required this.rotulo,
    required this.aoToque,
    this.autofoco = false,
  });

  final String destino;
  final String rotulo;
  final VoidCallback aoToque;
  final bool autofoco;

  @override
  Widget build(BuildContext context) => _Alvo(
    rotulo: rotulo,
    aoToque: aoToque,
    forma: Raios.padrao,
    autofoco: autofoco,
    construir: (contexto, sobre) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Medidas.alvoMinimo),
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        child: AnimatedDefaultTextStyle(
          duration: _duracaoDeResposta(contexto),
          curve: Curvas.easeOutStd,
          style: context.tema.rotulo.copyWith(color: sobre ? context.tema.text1 : context.tema.text2),
          child: Text('← $destino'),
        ),
      ),
    ),
  );
}
