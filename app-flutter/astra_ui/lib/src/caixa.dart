import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'botao.dart';
import 'superficie.dart';
import 'tokens.dart';

const limiteDaMensagem = 4000;
const _contadorAPartirDe = 3600;
const _linhasVisiveis = 8;

class CaixaDeMensagem extends StatefulWidget {
  const CaixaDeMensagem({
    super.key,
    required this.dica,
    required this.controle,
    required this.aoEnviar,
    this.autofoco = false,
    this.aoCancelar,
  });

  final String dica;
  final TextEditingController controle;
  final VoidCallback? aoEnviar;
  final bool autofoco;
  final VoidCallback? aoCancelar;

  @override
  State<CaixaDeMensagem> createState() => _CaixaDeMensagemState();
}

class _CaixaDeMensagemState extends State<CaixaDeMensagem> {
  late final _foco = FocusNode(onKeyEvent: _aoTecla);

  @override
  void initState() {
    super.initState();
    if (widget.autofoco) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _foco.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(CaixaDeMensagem antigo) {
    super.didUpdateWidget(antigo);
    if ((antigo.aoCancelar == null) != (widget.aoCancelar == null)) _foco.requestFocus();
  }

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  bool get _podeEnviar {
    final texto = widget.controle.text;
    return widget.aoEnviar != null && texto.trim().isNotEmpty && texto.length <= limiteDaMensagem;
  }

  void _enviar() {
    if (!_podeEnviar) return;
    widget.aoEnviar!();
    _foco.requestFocus();
  }

  KeyEventResult _aoTecla(FocusNode no, KeyEvent evento) {
    if (evento.logicalKey == LogicalKeyboardKey.escape && widget.aoCancelar != null) {
      if (evento is KeyDownEvent) widget.aoCancelar!();
      return KeyEventResult.handled;
    }
    final enter = evento.logicalKey == LogicalKeyboardKey.enter || evento.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!enter || HardwareKeyboard.instance.isShiftPressed || !widget.controle.value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (evento is KeyDownEvent) _enviar();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.controle, _foco]),
    builder: (context, _) {
      final tamanho = widget.controle.text.length;
      final restante = limiteDaMensagem - tamanho;
      final cancelar = widget.aoCancelar;
      final caixa = Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duracoes.resposta,
              curve: Curvas.easeOutStd,
              foregroundDecoration: BoxDecoration(
                borderRadius: Raios.campoDeMensagem,
                border: Border.all(
                  color: _foco.hasFocus ? Cores.accent : Cores.anelApagado,
                  width: Medidas.anelDeFoco,
                ),
              ),
              child: Cartao(
                raio: Raios.campoDeMensagem,
                respiro: const EdgeInsets.symmetric(horizontal: Espacos.campoX, vertical: Espacos.campoY),
                child: Stack(
                  children: [
                    if (tamanho == 0)
                      ExcludeSemantics(
                        child: Text(
                          widget.dica,
                          style: Tipos.corpo.copyWith(color: Cores.text3),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    Semantics(
                      label: widget.dica,
                      child: EditableText(
                        controller: widget.controle,
                        focusNode: _foco,
                        style: Tipos.corpo,
                        cursorColor: Cores.accent,
                        backgroundCursorColor: Cores.active,
                        selectionColor: Cores.accentDim,
                        minLines: 1,
                        maxLines: _linhasVisiveis,
                        readOnly: widget.aoEnviar == null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: Espacos.rodapeDoDialogo),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (tamanho > _contadorAPartirDe) ...[
                Semantics(
                  label: restante < 0 ? 'Excede o limite em ${-restante} caracteres' : 'Restam $restante caracteres',
                  excludeSemantics: true,
                  child: Text(
                    '$restante',
                    style: Tipos.apoio.copyWith(color: restante < 0 ? Cores.danger : Cores.text3),
                  ),
                ),
                const SizedBox(height: Espacos.rodapeDoDialogo),
              ],
              Botao(texto: cancelar == null ? 'Enviar' : 'Salvar', aoToque: _podeEnviar ? _enviar : null),
            ],
          ),
        ],
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FaixaDeEdicao(aoCancelar: cancelar),
          caixa,
        ],
      );
    },
  );
}

class _FaixaDeEdicao extends StatelessWidget {
  const _FaixaDeEdicao({required this.aoCancelar});

  final VoidCallback? aoCancelar;

  @override
  Widget build(BuildContext context) {
    final visivel = aoCancelar != null;
    final faixa = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Cartao(
          raio: Raios.faixaDeEdicao,
          respiro: const EdgeInsets.fromLTRB(
            Espacos.cartaoX,
            Espacos.respiroDoMenu,
            Espacos.respiroDoMenu,
            Espacos.respiroDoMenu,
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: const Text('Editando mensagem', style: Tipos.rotulo),
                ),
              ),
              Botao(texto: 'Cancelar', aoToque: aoCancelar, variante: VarianteDeBotao.secundario),
            ],
          ),
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
      ],
    );
    if (MediaQuery.disableAnimationsOf(context)) return visivel ? faixa : const SizedBox.shrink();
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: visivel ? 1 : 0),
      duration: visivel ? Duracoes.entradaDaFaixa : Duracoes.saidaDaFaixa,
      curve: Curvas.easeOutStd,
      child: faixa,
      builder: (_, avanco, filho) => avanco == 0
          ? const SizedBox.shrink()
          : ExcludeSemantics(
              excluding: !visivel,
              child: ClipRect(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  heightFactor: avanco,
                  child: Opacity(opacity: avanco, child: filho),
                ),
              ),
            ),
    );
  }
}
