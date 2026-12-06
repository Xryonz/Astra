import 'package:flutter/widgets.dart';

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
      Text(widget.rotulo, style: Tipos.rotulo),
      const SizedBox(height: Espacos.rotuloAoCampo),
      ListenableBuilder(
        listenable: _foco,
        builder: (context, filho) => DecoratedBox(
          decoration: BoxDecoration(
            color: Cores.base,
            borderRadius: Raios.padrao,
            border: Border.all(
              color: _foco.hasFocus ? Cores.accent : Cores.borderDim,
              width: Medidas.bordaFina,
            ),
          ),
          child: filho,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Espacos.campoX, vertical: Espacos.campoY),
          child: Semantics(
            label: widget.rotulo,
            child: EditableText(
              controller: widget.controle,
              focusNode: _foco,
              style: Tipos.corpo,
              cursorColor: Cores.accent,
              backgroundCursorColor: Cores.active,
              selectionColor: Cores.accentDim,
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
