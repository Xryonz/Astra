import 'package:astra_app/conversa/falha_no_canto.dart';
import 'package:astra_app/conversa/historico_da_conversa.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

Widget? topoDoHistorico(BuildContext context, HistoricoDaConversa historico, VoidCallback tentarDeNovo) =>
    switch (historico.erro) {
      final erro? => FalhaNoCanto(
        erro: erro,
        tentarDeNovo: () {
          historico.esquecerOErro();
          tentarDeNovo();
        },
      ),
      _ when historico.carregando => Text(Textos.of(context).conversaCarregandoAnteriores, style: context.tema.apoio),
      _ => null,
    };
