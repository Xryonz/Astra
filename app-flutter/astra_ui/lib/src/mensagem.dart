import 'package:flutter/widgets.dart';

import 'superficie.dart';
import 'tokens.dart';

String inicialDoNome(String nome) => nome.trim().characters.firstOrNull?.toUpperCase() ?? '';

class EntradaDaMensagem extends StatefulWidget {
  const EntradaDaMensagem({super.key, required this.consumirEntrada, required this.child});

  final bool Function() consumirEntrada;
  final Widget child;

  @override
  State<EntradaDaMensagem> createState() => _EntradaDaMensagemState();
}

class _EntradaDaMensagemState extends State<EntradaDaMensagem> {
  late final bool _entrando;

  @override
  void initState() {
    super.initState();
    _entrando = widget.consumirEntrada();
  }

  @override
  Widget build(BuildContext context) {
    if (!_entrando || MediaQuery.disableAnimationsOf(context)) return widget.child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duracoes.entradaDaMensagem,
      curve: Curvas.easeOutStd,
      child: widget.child,
      builder: (_, avanco, filho) => Opacity(
        opacity: avanco,
        alwaysIncludeSemantics: true,
        child: Transform.translate(offset: Offset(0, (1 - avanco) * Medidas.subidaDaMensagemNova), child: filho),
      ),
    );
  }
}

class CartaoDeMensagem extends StatefulWidget {
  const CartaoDeMensagem({
    super.key,
    required this.autor,
    required this.hora,
    required this.texto,
    this.editada = false,
    this.aoAbrirMenu,
  });

  final String autor;
  final String hora;
  final String texto;
  final bool editada;
  final ValueChanged<Offset>? aoAbrirMenu;

  @override
  State<CartaoDeMensagem> createState() => _CartaoDeMensagemState();
}

class _CartaoDeMensagemState extends State<CartaoDeMensagem> {
  final _no = FocusNode();
  var _anel = false;
  var _comFoco = false;

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  void _abrirDoTeclado() {
    if (context.findRenderObject() case final RenderBox caixa) {
      widget.aoAbrirMenu?.call(caixa.localToGlobal(Offset(0, caixa.size.height)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final abrirMenu = widget.aoAbrirMenu;
    final ativo = abrirMenu != null;
    final quem = widget.hora.isEmpty ? widget.autor : '${widget.autor}, ${widget.hora}';
    return Semantics(
      label: '${widget.editada ? '$quem, editada' : quem}: ${widget.texto}',
      excludeSemantics: true,
      focused: ativo ? _comFoco : null,
      onFocus: ativo ? _no.requestFocus : null,
      onTap: ativo ? _abrirDoTeclado : null,
      child: FocusableActionDetector(
        focusNode: _no,
        enabled: ativo,
        onFocusChange: (valor) => setState(() => _comFoco = valor),
        onShowFocusHighlight: (valor) => setState(() => _anel = valor),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _abrirDoTeclado())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onSecondaryTapUp: ativo ? (toque) => abrirMenu(toque.globalPosition) : null,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: Raios.cartaoDeMensagem,
              border: _anel ? Border.all(color: Cores.accent, width: Medidas.anelDeFoco) : null,
            ),
            child: Cartao(
              raio: Raios.cartaoDeMensagem,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DecoratedBox(
                    decoration: const BoxDecoration(color: Cores.overlay, shape: BoxShape.circle),
                    child: SizedBox.square(
                      dimension: Medidas.alvoDoIcone,
                      child: Center(child: Text(inicialDoNome(widget.autor), style: Tipos.corpo)),
                    ),
                  ),
                  const SizedBox(width: Espacos.rodapeDoDialogo),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                widget.autor,
                                style: Tipos.corpo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (widget.hora.isNotEmpty) ...[
                              const SizedBox(width: Espacos.rodapeDoDialogo),
                              Text(widget.hora, style: Tipos.apoio),
                            ],
                            if (widget.editada) ...[
                              const SizedBox(width: Espacos.rodapeDoDialogo),
                              const Text('editada', style: Tipos.apoio),
                            ],
                          ],
                        ),
                        Text(widget.texto, style: Tipos.corpo),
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
