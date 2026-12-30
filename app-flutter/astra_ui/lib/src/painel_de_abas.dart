import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'item.dart';
import 'superficie.dart';
import 'tema.dart';
import 'tokens.dart';

class PainelDeAbas extends StatefulWidget {
  const PainelDeAbas({
    super.key,
    required this.titulo,
    required this.rotuloDeFechar,
    required this.abas,
    required this.selecionada,
    required this.aoEscolher,
    required this.aoFechar,
    required this.child,
  });

  final String titulo;
  final String rotuloDeFechar;
  final List<String> abas;
  final int selecionada;
  final ValueChanged<int> aoEscolher;
  final VoidCallback aoFechar;
  final Widget child;

  @override
  State<PainelDeAbas> createState() => _PainelDeAbasState();
}

class _PainelDeAbasState extends State<PainelDeAbas> {
  var _saindo = false;

  void _fechar() {
    if (MediaQuery.disableAnimationsOf(context)) {
      widget.aoFechar();
    } else {
      setState(() => _saindo = true);
    }
  }

  KeyEventResult _aoTecla(FocusNode no, KeyEvent evento) {
    if (evento.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    if (evento is KeyDownEvent) _fechar();
    return KeyEventResult.handled;
  }

  Widget _abas() => SizedBox(
    width: Medidas.larguraDasAbas,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(Espacos.rodapeDoDialogo),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Espacos.rodapeDoDialogo),
            child: Text(widget.titulo, style: context.tema.tituloDoDialogo),
          ),
          for (final (indice, rotulo) in widget.abas.indexed) ...[
            const SizedBox(height: Espacos.respiroDoMenu),
            ItemDeLista(
              autofoco: indice == widget.selecionada,
              selecionado: indice == widget.selecionada,
              aoToque: () => widget.aoEscolher(indice),
              child: Text(rotulo, style: context.tema.corpo),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _pagina() => Expanded(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(Espacos.respiroDoDialogo),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Medidas.larguraDoConteudoDeConfiguracao),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.abas[widget.selecionada], style: context.tema.tituloDoDialogo),
              const SizedBox(height: Espacos.respiroDoDialogo),
              widget.child,
            ],
          ),
        ),
      ),
    ),
  );

  Widget _painel() => DecoratedBox(
    decoration: const BoxDecoration(borderRadius: Raios.painelDeDialogo, boxShadow: Sombras.dialogo),
    child: Cartao(
      raio: Raios.painelDeDialogo,
      comBorda: true,
      respiro: EdgeInsets.zero,
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_abas(), _pagina()]),
    ),
  );

  Widget _conteudo(double avanco) {
    final double escala = _saindo
        ? 1
        : Medidas.escalaDaEntradaDoDialogo + (1 - Medidas.escalaDaEntradaDoDialogo) * avanco;
    return Opacity(
      opacity: avanco,
      child: Stack(
        children: [
          ModalBarrier(color: context.tema.veu, semanticsLabel: widget.rotuloDeFechar, onDismiss: _fechar),
          Padding(
            padding: const EdgeInsets.all(Espacos.margemDaJanela),
            child: Align(
              alignment: Alignment.center,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: Medidas.larguraMaximaDoPainelDeAbas,
                  maxHeight: Medidas.alturaMaximaDoPainelDeAbas,
                ),
                child: SizedBox.expand(
                  child: Transform.scale(
                    scale: escala,
                    child: Semantics(
                      scopesRoute: true,
                      namesRoute: true,
                      explicitChildNodes: true,
                      label: widget.titulo,
                      child: _painel(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FocusScope(
    autofocus: true,
    onKeyEvent: _aoTecla,
    child: ExcludeSemantics(
      excluding: _saindo,
      child: MediaQuery.disableAnimationsOf(context)
          ? _conteudo(1)
          : TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: _saindo ? 0 : 1),
              duration: _saindo ? Duracoes.saidaDoDialogo : Duracoes.entradaDoDialogo,
              curve: Curvas.easeOutStd,
              onEnd: _saindo ? widget.aoFechar : null,
              builder: (_, avanco, _) => _conteudo(avanco),
            ),
    ),
  );
}
