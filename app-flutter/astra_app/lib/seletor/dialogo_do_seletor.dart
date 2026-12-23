import 'package:astra_app/api_do_seletor.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/seletor/aba_de_figurinhas.dart';
import 'package:astra_app/seletor/aba_de_gifs.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

enum AbaDoSeletor { gif, figurinhas }

Future<EnvioEscolhido?> abrirSeletor(BuildContext context, {required EnvioDoSeletor envio}) =>
    abrirDialogo<EnvioEscolhido>(
      context,
      titulo: Textos.of(context).seletorTitulo,
      largura: Medidas.larguraDoDialogoMedio,
      corpo: (_, responder) => CorpoDoSeletor(envio: envio, aoEscolher: responder),
    );

class CorpoDoSeletor extends StatefulWidget {
  const CorpoDoSeletor({super.key, required this.envio, required this.aoEscolher});

  final EnvioDoSeletor envio;
  final ValueChanged<EnvioEscolhido> aoEscolher;

  @override
  State<CorpoDoSeletor> createState() => _CorpoDoSeletorState();
}

class _CorpoDoSeletorState extends State<CorpoDoSeletor> {
  late final _gifs = widget.envio.gifsDisponiveis().then((disponivel) => disponivel, onError: (_) => false);
  AbaDoSeletor? _escolhida;

  Widget _abas(Textos textos, List<AbaDoSeletor> abas, AbaDoSeletor atual) => Segmentos<AbaDoSeletor>(
    escolhida: atual,
    aoEscolher: (aba) => setState(() => _escolhida = aba),
    opcoes: [
      for (final aba in abas)
        (
          valor: aba,
          rotulo: switch (aba) {
            AbaDoSeletor.gif => textos.seletorAbaGif,
            AbaDoSeletor.figurinhas => textos.seletorAbaFigurinhas,
          },
        ),
    ],
  );

  Widget _conteudo(Textos textos, bool comGifs) {
    final figurinhas = widget.envio.figurinhas;
    final abas = [if (comGifs) AbaDoSeletor.gif, if (figurinhas != null) AbaDoSeletor.figurinhas];
    if (abas.isEmpty) return Text(textos.seletorIndisponivel, style: context.tema.apoio);
    final atual = _escolhida ?? abas.first;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (abas.length > 1) ...[
          Align(alignment: Alignment.centerLeft, child: _abas(textos, abas, atual)),
          const SizedBox(height: Espacos.rodapeDoDialogo),
        ],
        if (comGifs)
          Visibility(
            visible: atual == AbaDoSeletor.gif,
            maintainState: true,
            child: AbaDeGifs(
              listar: widget.envio.listarGifs,
              aoEscolher: (gif) => widget.aoEscolher((respondeA) => widget.envio.enviarGif(gif, respondeA)),
            ),
          ),
        if (figurinhas != null)
          Visibility(
            visible: atual == AbaDoSeletor.figurinhas,
            maintainState: true,
            child: AbaDeFigurinhas(
              listar: figurinhas.listar,
              autofoco: !comGifs,
              aoEscolher: (figurinha) => widget.aoEscolher((respondeA) => figurinhas.enviar(figurinha, respondeA)),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return FutureBuilder<bool>(
      future: _gifs,
      builder: (context, resultado) => resultado.hasData
          ? _conteudo(textos, resultado.requireData)
          : Text(textos.seletorCarregando, style: context.tema.apoio),
    );
  }
}
