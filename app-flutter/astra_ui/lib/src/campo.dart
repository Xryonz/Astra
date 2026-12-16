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
  });

  final String rotulo;
  final TextEditingController controle;
  final ValueChanged<String>? aoMudar;
  final VoidCallback? aoEnviar;
  final bool senha;
  final bool autofoco;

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
      Text(widget.rotulo, style: context.tema.rotulo),
      const SizedBox(height: Espacos.rotuloAoCampo),
      ListenableBuilder(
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
              obscureText: widget.senha,
              autocorrect: !widget.senha,
              enableSuggestions: !widget.senha,
              autofocus: widget.autofoco,
            ),
          ),
        ),
      ),
    ],
  );
}
