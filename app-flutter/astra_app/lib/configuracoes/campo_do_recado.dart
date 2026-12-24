import 'dart:async';

import 'package:astra_app/api_do_seletor.dart' show EmojisDoSeletor;
import 'package:astra_app/configuracoes/controle_do_perfil.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/seletor_de_emoji/dialogo_de_emoji.dart' show escolherUmEmoji;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class CampoDoRecado extends StatelessWidget {
  const CampoDoRecado({super.key, required this.controle, required this.emojis, required this.contador});

  final ControleDoPerfil controle;
  final EmojisDoSeletor? emojis;
  final String Function(int restante) contador;

  Future<void> _escolher(BuildContext context, EmojisDoSeletor emojis) async {
    final emoji = await escolherUmEmoji(context, emojis: emojis);
    if (emoji != null) controle.escolherEmojiDoRecado(emoji);
  }

  Widget? _botoes(BuildContext context, Textos textos) {
    final seletor = emojis;
    if (seletor == null) return null;
    final emoji = controle.emojiDoRecado;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Espacos.rodapeDoDialogo,
      children: [
        BotaoIcone(
          rotulo: textos.configuracoesPerfilEscolherEmojiDoRecado,
          icone: emoji == null
              ? const Icon(LucideIcons.smilePlus)
              : Text(emoji, style: context.tema.corpo.copyWith(fontSize: Medidas.tamanhoDoEmoji)),
          aoToque: () => unawaited(_escolher(context, seletor)),
        ),
        if (emoji != null)
          BotaoIcone(
            rotulo: textos.configuracoesPerfilTirarEmojiDoRecado,
            icone: const Icon(LucideIcons.x),
            aoToque: () => controle.escolherEmojiDoRecado(null),
            pequeno: true,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Campo(
      rotulo: textos.configuracoesPerfilRecado,
      controle: controle.recado,
      aoEnviar: controle.salvar,
      limite: limiteDoRecado,
      rotuloDoContador: contador,
      antes: _botoes(context, textos),
    );
  }
}
