import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'botao.dart';
import 'superficie.dart';
import 'tema.dart';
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
    required this.rotuloDoBotao,
    required this.rotuloDeCancelar,
    required this.rotuloDoContador,
    this.rotuloDaFaixa,
    this.autofoco = false,
    this.aoCancelar,
    this.rotuloDoAnexar,
    this.aoAnexar,
    this.seletor,
    this.pendentes,
    this.temAnexos = false,
    this.pedidoDeFoco,
  });

  final String dica;
  final TextEditingController controle;
  final VoidCallback? aoEnviar;
  final String rotuloDoBotao;
  final String rotuloDeCancelar;
  final String Function(int restante) rotuloDoContador;
  final String? rotuloDaFaixa;
  final bool autofoco;
  final VoidCallback? aoCancelar;
  final String? rotuloDoAnexar;
  final VoidCallback? aoAnexar;
  final Widget? seletor;
  final Widget? pendentes;
  final bool temAnexos;
  final Listenable? pedidoDeFoco;

  @override
  State<CaixaDeMensagem> createState() => _CaixaDeMensagemState();
}

class _CaixaDeMensagemState extends State<CaixaDeMensagem> {
  late final _foco = FocusNode(onKeyEvent: _aoTecla);

  void _pedirFoco() => _foco.requestFocus();

  @override
  void initState() {
    super.initState();
    widget.pedidoDeFoco?.addListener(_pedirFoco);
    if (widget.autofoco) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _foco.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(CaixaDeMensagem antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.pedidoDeFoco != widget.pedidoDeFoco) {
      antigo.pedidoDeFoco?.removeListener(_pedirFoco);
      widget.pedidoDeFoco?.addListener(_pedirFoco);
    }
    if ((antigo.aoCancelar == null) != (widget.aoCancelar == null)) _foco.requestFocus();
  }

  @override
  void dispose() {
    widget.pedidoDeFoco?.removeListener(_pedirFoco);
    _foco.dispose();
    super.dispose();
  }

  bool get _podeEnviar {
    final texto = widget.controle.text;
    final preenchido = texto.trim().isNotEmpty || widget.temAnexos;
    return widget.aoEnviar != null && preenchido && texto.length <= limiteDaMensagem;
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
      final cancelar = widget.aoCancelar;
      final caixa = Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (widget.rotuloDoAnexar case final rotulo?) ...[
            Botao(texto: rotulo, aoToque: widget.aoAnexar, variante: VarianteDeBotao.secundario),
            const SizedBox(width: Espacos.rodapeDoDialogo),
          ],
          if (widget.seletor case final seletor?) ...[seletor, const SizedBox(width: Espacos.rodapeDoDialogo)],
          Expanded(
            child: CartaoDeCampo(
              focado: _foco.hasFocus,
              aoToque: _foco.requestFocus,
              child: Stack(
                children: [
                  if (tamanho == 0)
                    ExcludeSemantics(
                      child: Text(
                        widget.dica,
                        style: context.tema.corpo.copyWith(color: context.tema.text3),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  Semantics(
                    label: widget.dica,
                    child: EditableText(
                      controller: widget.controle,
                      focusNode: _foco,
                      style: context.tema.corpo,
                      cursorColor: context.tema.accent,
                      backgroundCursorColor: context.tema.active,
                      selectionColor: context.tema.accentDim,
                      minLines: 1,
                      maxLines: _linhasVisiveis,
                      readOnly: widget.aoEnviar == null,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: Espacos.rodapeDoDialogo),
          _EnvioComContador(
            tamanho: tamanho,
            rotuloDoBotao: widget.rotuloDoBotao,
            rotuloDoContador: widget.rotuloDoContador,
            aoEnviar: _podeEnviar ? _enviar : null,
          ),
        ],
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FaixaDaCaixa(
            rotulo: widget.rotuloDaFaixa,
            rotuloDeCancelar: widget.rotuloDeCancelar,
            aoCancelar: cancelar,
          ),
          if (widget.pendentes case final pendentes?) ...[pendentes, const SizedBox(height: Espacos.rodapeDoDialogo)],
          caixa,
        ],
      );
    },
  );
}

class _EnvioComContador extends StatelessWidget {
  const _EnvioComContador({
    required this.tamanho,
    required this.rotuloDoBotao,
    required this.rotuloDoContador,
    required this.aoEnviar,
  });

  final int tamanho;
  final String rotuloDoBotao;
  final String Function(int restante) rotuloDoContador;
  final VoidCallback? aoEnviar;

  @override
  Widget build(BuildContext context) {
    final restante = limiteDaMensagem - tamanho;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (tamanho > _contadorAPartirDe) ...[
          Semantics(
            label: rotuloDoContador(restante),
            excludeSemantics: true,
            child: Text(
              '$restante',
              style: context.tema.apoio.copyWith(color: restante < 0 ? Cores.danger : context.tema.text3),
            ),
          ),
          const SizedBox(height: Espacos.rodapeDoDialogo),
        ],
        Botao(texto: rotuloDoBotao, aoToque: aoEnviar),
      ],
    );
  }
}

class _FaixaDaCaixa extends StatefulWidget {
  const _FaixaDaCaixa({required this.rotulo, required this.rotuloDeCancelar, required this.aoCancelar});

  final String? rotulo;
  final String rotuloDeCancelar;
  final VoidCallback? aoCancelar;

  @override
  State<_FaixaDaCaixa> createState() => _FaixaDaCaixaState();
}

class _FaixaDaCaixaState extends State<_FaixaDaCaixa> {
  late var _rotuloRetido = widget.rotulo ?? '';

  @override
  void didUpdateWidget(_FaixaDaCaixa antigo) {
    super.didUpdateWidget(antigo);
    if (widget.rotulo case final rotulo?) _rotuloRetido = rotulo;
  }

  @override
  Widget build(BuildContext context) {
    final visivel = widget.rotulo != null;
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
                  child: Text(_rotuloRetido, style: context.tema.rotulo, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              Botao(texto: widget.rotuloDeCancelar, aoToque: widget.aoCancelar, variante: VarianteDeBotao.secundario),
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
