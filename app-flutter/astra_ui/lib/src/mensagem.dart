import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import 'anexos.dart';
import 'avatar.dart';
import 'referencia.dart';
import 'superficie.dart';
import 'tema.dart';
import 'tokens.dart';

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

class MarcaDaMensagem {
  const MarcaDaMensagem({required this.icone, required this.rotulo});

  final IconData icone;
  final String rotulo;
}

class CartaoDeMensagem extends StatefulWidget {
  const CartaoDeMensagem({
    super.key,
    required this.autor,
    required this.hora,
    required this.texto,
    required this.rotuloDeEditada,
    this.foto,
    this.editada = false,
    this.marca,
    this.referencia,
    this.anexos = const [],
    this.aoAbrirMenu,
    this.destacada = false,
  });

  final String autor;
  final String hora;
  final String texto;
  final String rotuloDeEditada;
  final String? foto;
  final bool editada;
  final MarcaDaMensagem? marca;
  final ReferenciaDaMensagem? referencia;
  final List<AnexoDaMensagem> anexos;
  final ValueChanged<Offset>? aoAbrirMenu;
  final bool destacada;

  @override
  State<CartaoDeMensagem> createState() => _CartaoDeMensagemState();
}

class _CartaoDeMensagemState extends State<CartaoDeMensagem> {
  final _no = FocusNode();
  final _reproduzindo = <int>{};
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

  void _alternarAnimacao(int indice) => setState(() {
    if (!_reproduzindo.remove(indice)) _reproduzindo.add(indice);
  });

  Map<CustomSemanticsAction, VoidCallback> _acoes() => {
    if (widget.referencia case ReferenciaDaMensagem(:final aoIrParaOriginal?, :final rotuloDeIrParaOriginal?))
      CustomSemanticsAction(label: rotuloDeIrParaOriginal): aoIrParaOriginal,
    for (final (indice, anexo) in widget.anexos.indexed)
      if (anexo case ImagemDeAnexo(:final animacao?))
        CustomSemanticsAction(
          label: _reproduzindo.contains(indice) ? animacao.rotuloDeParar : animacao.rotuloDeReproduzir,
        ): () =>
            _alternarAnimacao(indice),
  };

  @override
  Widget build(BuildContext context) {
    final abrirMenu = widget.aoAbrirMenu;
    final ativo = abrirMenu != null;
    final referencia = widget.referencia;
    final quem = widget.hora.isEmpty ? widget.autor : '${widget.autor}, ${widget.hora}';
    final conteudo = [if (widget.texto.isNotEmpty) widget.texto, ...widget.anexos.map((anexo) => anexo.rotulo)];
    final avisos = [quem, ?widget.marca?.rotulo, if (widget.editada) widget.rotuloDeEditada];
    final fala = '${avisos.join(', ')}: ${conteudo.join('. ')}';
    return Semantics(
      label: referencia == null ? fala : '${referencia.rotulo}. $fala',
      excludeSemantics: true,
      customSemanticsActions: _acoes(),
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
              border: _anel ? Border.all(color: context.tema.accent, width: Medidas.anelDeFoco) : null,
            ),
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(
                end: corDaSuperficie(context.tema, NivelDeSuperficie.of(context) + (widget.destacada ? 2 : 1)),
              ),
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duracoes.estado,
              curve: Curvas.easeOutStd,
              builder: (_, fundo, filho) => Cartao(raio: Raios.cartaoDeMensagem, fundo: fundo, child: filho!),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (referencia != null) ...[
                    MiniCartaoDeReferencia(referencia: referencia),
                    const SizedBox(height: Espacos.rodapeDoDialogo),
                  ],
                  _FalaDaMensagem(
                    autor: widget.autor,
                    foto: widget.foto,
                    hora: widget.hora,
                    texto: widget.texto,
                    editada: widget.editada,
                    rotuloDeEditada: widget.rotuloDeEditada,
                    marca: widget.marca,
                    anexos: widget.anexos.isEmpty
                        ? null
                        : AnexosDaMensagem(
                            anexos: widget.anexos,
                            reproduzindo: _reproduzindo,
                            aoAlternar: _alternarAnimacao,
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

class _FalaDaMensagem extends StatelessWidget {
  const _FalaDaMensagem({
    required this.autor,
    required this.foto,
    required this.hora,
    required this.texto,
    required this.editada,
    required this.rotuloDeEditada,
    required this.marca,
    required this.anexos,
  });

  final String autor;
  final String? foto;
  final String hora;
  final String texto;
  final bool editada;
  final String rotuloDeEditada;
  final MarcaDaMensagem? marca;
  final Widget? anexos;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AvatarDeInicial(nome: autor, foto: foto),
      const SizedBox(width: Espacos.rodapeDoDialogo),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(autor, style: context.tema.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                if (hora.isNotEmpty) ...[
                  const SizedBox(width: Espacos.rodapeDoDialogo),
                  Text(hora, style: context.tema.apoio),
                ],
                if (marca != null) ...[
                  const SizedBox(width: Espacos.rodapeDoDialogo),
                  Icon(marca!.icone, size: Medidas.iconeNaMensagem, color: context.tema.text3),
                ],
                if (editada) ...[
                  const SizedBox(width: Espacos.rodapeDoDialogo),
                  Text(rotuloDeEditada, style: context.tema.apoio),
                ],
              ],
            ),
            if (texto.isNotEmpty) Text(texto, style: context.tema.corpo),
            if (anexos != null) ...[const SizedBox(height: Espacos.rodapeDoDialogo), anexos!],
          ],
        ),
      ),
    ],
  );
}
