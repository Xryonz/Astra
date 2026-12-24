import 'dart:async';

import 'package:astra_app/api_do_seletor.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/seletor_de_emoji/busca_de_emoji.dart';
import 'package:astra_app/seletor_de_emoji/catalogo_de_emoji.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<void> abrirEmojis(
  BuildContext context, {
  required EmojisDoSeletor emojis,
  required ValueChanged<String> aoEscolher,
}) => abrirDialogo<void>(
  context,
  titulo: Textos.of(context).emojiTitulo,
  largura: Medidas.larguraDoDialogoMedio,
  corpo: (_, _) => CorpoDeEmojis(emojis: emojis, aoEscolher: aoEscolher),
);

Future<String?> escolherUmEmoji(BuildContext context, {required EmojisDoSeletor emojis}) => abrirDialogo<String>(
  context,
  titulo: Textos.of(context).emojiTitulo,
  largura: Medidas.larguraDoDialogoMedio,
  corpo: (_, responder) => CorpoDeEmojis(emojis: emojis, aoEscolher: responder),
);

extension RotuloDaCategoriaDeEmoji on Textos {
  String rotuloDaCategoria(CategoriaDeEmoji categoria) => switch (categoria) {
    CategoriaDeEmoji.rostos => emojiCategoriaRostos,
    CategoriaDeEmoji.pessoas => emojiCategoriaPessoas,
    CategoriaDeEmoji.natureza => emojiCategoriaNatureza,
    CategoriaDeEmoji.comida => emojiCategoriaComida,
    CategoriaDeEmoji.atividades => emojiCategoriaAtividades,
    CategoriaDeEmoji.viagem => emojiCategoriaViagem,
    CategoriaDeEmoji.objetos => emojiCategoriaObjetos,
    CategoriaDeEmoji.simbolos => emojiCategoriaSimbolos,
  };
}

class CorpoDeEmojis extends StatefulWidget {
  const CorpoDeEmojis({super.key, required this.emojis, required this.aoEscolher});

  final EmojisDoSeletor emojis;
  final ValueChanged<String> aoEscolher;

  @override
  State<CorpoDeEmojis> createState() => _CorpoDeEmojisState();
}

class _CorpoDeEmojisState extends State<CorpoDeEmojis> {
  final _texto = TextEditingController();
  late final _recentes = widget.emojis.recentes();
  late CategoriaDeEmoji? _categoria = _recentes.isEmpty ? CategoriaDeEmoji.rostos : null;
  var _termo = '';

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  void _escolher(String emoji) {
    widget.aoEscolher(emoji);
    unawaited(widget.emojis.registrar(emoji).catchError((_) {}));
  }

  List<String> get _visiveis => _termo.trim().isNotEmpty
      ? buscarEmojis(_termo)
      : switch (_categoria) {
          final categoria? => [for (final (:emoji, nome: _) in categoria.entradas) emoji],
          null => _recentes,
        };

  Widget _grade(BuildContext context, Textos textos) {
    final emojis = _visiveis;
    if (emojis.isEmpty) {
      return Semantics(
        liveRegion: true,
        child: Text(textos.emojiNadaCom(_termo.trim()), style: context.tema.apoio),
      );
    }
    return LayoutBuilder(
      builder: (contexto, caixa) => GridView.builder(
        padding: EdgeInsets.zero,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: caixa.maxWidth ~/ Medidas.alvoDoIcone,
        ),
        itemCount: emojis.length,
        itemBuilder: (_, indice) {
          final emoji = emojis[indice];
          return Center(
            child: BotaoIcone(
              rotulo: emoji,
              icone: Text(emoji, style: contexto.tema.corpo.copyWith(fontSize: Medidas.tamanhoDoEmoji)),
              aoToque: () => _escolher(emoji),
            ),
          );
        },
      ),
    );
  }

  Widget _abas(Textos textos) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      if (_recentes.isNotEmpty)
        BotaoIcone(
          rotulo: textos.emojiCategoriaRecentes,
          icone: const Icon(LucideIcons.clock),
          marcado: _categoria == null,
          aoToque: () => setState(() => _categoria = null),
        ),
      for (final categoria in CategoriaDeEmoji.values)
        BotaoIcone(
          rotulo: textos.rotuloDaCategoria(categoria),
          icone: Icon(categoria.icone),
          marcado: _categoria == categoria,
          aoToque: () => setState(() => _categoria = categoria),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Campo(
          rotulo: textos.emojiRotuloDoCampo,
          controle: _texto,
          aoMudar: (termo) => setState(() => _termo = termo),
          autofoco: true,
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        SizedBox(height: Medidas.alturaDaGradeDoSeletor, child: _grade(context, textos)),
        if (_termo.trim().isEmpty) ...[const SizedBox(height: Espacos.rodapeDoDialogo), _abas(textos)],
      ],
    );
  }
}
