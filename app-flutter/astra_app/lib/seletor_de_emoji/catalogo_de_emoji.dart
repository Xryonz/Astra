import 'package:astra_app/seletor_de_emoji/dados_do_catalogo.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

typedef EntradaDeEmoji = ({String emoji, String nome});

enum CategoriaDeEmoji {
  rostos('rostos', LucideIcons.smile, emojisDeRostos),
  pessoas('pessoas', LucideIcons.hand, emojisDePessoas),
  natureza('natureza', LucideIcons.leaf, emojisDeNatureza),
  comida('comida', LucideIcons.pizza, emojisDeComida),
  atividades('atividades', LucideIcons.trophy, emojisDeAtividades),
  viagem('viagem', LucideIcons.plane, emojisDeViagem),
  objetos('objetos', LucideIcons.lightbulb, emojisDeObjetos),
  simbolos('símbolos simbolos', LucideIcons.heart, emojisDeSimbolos);

  const CategoriaDeEmoji(this.palavras, this.icone, this._dados);

  final String palavras;
  final IconData icone;
  final String _dados;

  List<EntradaDeEmoji> get entradas => _lidas[this] ??= _ler(_dados);
}

final _lidas = <CategoriaDeEmoji, List<EntradaDeEmoji>>{};

List<EntradaDeEmoji> _ler(String dados) => [
  for (final item in dados.split(';'))
    if (item.isNotEmpty)
      switch (item.indexOf(' ')) {
        -1 => (emoji: item, nome: ''),
        final corte => (emoji: item.substring(0, corte), nome: item.substring(corte + 1)),
      },
];
