import 'package:flutter/widgets.dart';

import 'superficie.dart';
import 'tema.dart';
import 'tokens.dart';

class Campo extends StatefulWidget {
  const Campo({
    super.key,
    required this.rotulo,
    required this.controle,
    this.aoMudar,
    this.aoEnviar,
    this.senha = false,
    this.autofoco = false,
    this.linhasMinimas = 1,
    this.linhasMaximas = 1,
    this.limite,
    this.rotuloDoContador,
    this.antes,
  }) : assert((limite == null) == (rotuloDoContador == null));

  final String rotulo;
  final TextEditingController controle;
  final ValueChanged<String>? aoMudar;
  final VoidCallback? aoEnviar;
  final bool senha;
  final bool autofoco;
  final int linhasMinimas;
  final int linhasMaximas;
  final int? limite;
  final String Function(int restante)? rotuloDoContador;
  final Widget? antes;

  @override
  State<Campo> createState() => _CampoState();
}

class _CampoState extends State<Campo> {
  final _foco = FocusNode();

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (widget.limite case final limite?)
        Row(
          children: [
            Expanded(child: Text(widget.rotulo, style: context.tema.rotulo)),
            _Contador(controle: widget.controle, limite: limite, rotulo: widget.rotuloDoContador!),
          ],
        )
      else
        Text(widget.rotulo, style: context.tema.rotulo),
      const SizedBox(height: Espacos.rotuloAoCampo),
      Row(
        spacing: Espacos.rodapeDoDialogo,
        children: [
          ?widget.antes,
          Expanded(
            child: ListenableBuilder(
              listenable: _foco,
              builder: (context, _) => CartaoDeCampo(
                focado: _foco.hasFocus,
                aoToque: _foco.requestFocus,
                child: Semantics(
                  label: widget.rotulo,
                  child: EditableText(
                    controller: widget.controle,
                    focusNode: _foco,
                    style: context.tema.corpo,
                    cursorColor: context.tema.accent,
                    backgroundCursorColor: context.tema.active,
                    selectionColor: context.tema.accentDim,
                    onChanged: widget.aoMudar,
                    onSubmitted: (_) => widget.aoEnviar?.call(),
                    minLines: widget.linhasMinimas,
                    maxLines: widget.linhasMaximas,
                    obscureText: widget.senha,
                    autocorrect: !widget.senha,
                    enableSuggestions: !widget.senha,
                    autofocus: widget.autofoco,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

class _Contador extends StatelessWidget {
  const _Contador({required this.controle, required this.limite, required this.rotulo});

  final TextEditingController controle;
  final int limite;
  final String Function(int restante) rotulo;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controle,
    builder: (context, _) {
      final restante = limite - controle.text.length;
      return Visibility(
        visible: controle.text.length > limite - limite ~/ 10,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: Semantics(
          label: rotulo(restante),
          excludeSemantics: true,
          child: Text(
            '$restante',
            style: context.tema.apoio.copyWith(color: restante < 0 ? Cores.danger : context.tema.text3),
          ),
        ),
      );
    },
  );
}
