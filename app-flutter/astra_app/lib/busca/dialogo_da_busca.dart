import 'package:astra_app/api_de_busca.dart';
import 'package:astra_app/busca/controle_da_busca.dart';
import 'package:astra_app/busca/linha_do_achado.dart';
import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/busca.dart' show ResultadoDeBusca;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

Future<ResultadoDeBusca?> abrirBusca(BuildContext context, {required ApiDeBusca api}) => abrirDialogo<ResultadoDeBusca>(
  context,
  titulo: Textos.of(context).buscaTitulo,
  largura: Medidas.larguraDoDialogoMedio,
  corpo: (_, responder) => CorpoDaBusca(buscar: api.buscar, aoEscolher: responder),
);

class CorpoDaBusca extends StatefulWidget {
  const CorpoDaBusca({super.key, required this.buscar, required this.aoEscolher});

  final Future<List<ResultadoDeBusca>> Function({required String termo}) buscar;
  final ValueChanged<ResultadoDeBusca> aoEscolher;

  @override
  State<CorpoDaBusca> createState() => _CorpoDaBuscaState();
}

class _CorpoDaBuscaState extends State<CorpoDaBusca> {
  late final _controle = ControleDaBusca(widget.buscar)..addListener(_aoMudar);
  final _texto = TextEditingController();
  var _marcado = 0;

  @override
  void dispose() {
    _controle.dispose();
    _texto.dispose();
    super.dispose();
  }

  void _aoMudar() => setState(() => _marcado = 0);

  KeyEventResult _aoTecla(FocusNode no, KeyEvent evento) {
    final passo = switch (evento.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    if (passo == 0) return KeyEventResult.ignored;
    final ultimo = _controle.achados.length - 1;
    if (evento is! KeyUpEvent && ultimo >= 0) setState(() => _marcado = (_marcado + passo).clamp(0, ultimo));
    return KeyEventResult.handled;
  }

  void _escolherMarcado() {
    if (_controle.etapa == EtapaDaBusca.achados) widget.aoEscolher(_controle.achados[_marcado]);
  }

  Widget _estado(Textos textos) => switch (_controle.etapa) {
    EtapaDaBusca.ociosa => Text(textos.buscaOciosa, style: context.tema.apoio),
    EtapaDaBusca.longa => Text(textos.buscaLonga(termoMaximoDaBusca), style: context.tema.apoio),
    EtapaDaBusca.buscando => Text(textos.buscaBuscando, style: context.tema.apoio),
    EtapaDaBusca.achados => Text(textos.buscaAchados(_controle.achados.length), style: context.tema.apoio),
    EtapaDaBusca.vazia => Text(textos.buscaVazia(_controle.termo), style: context.tema.apoio),
    EtapaDaBusca.falha => Falha(erro: _controle.erro!, tentarDeNovo: () => _controle.mudar(_texto.text)),
  };

  Widget _lista() => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: Medidas.alturaMaximaDaListaDeBusca),
    child: ListView.separated(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      itemCount: _controle.achados.length,
      separatorBuilder: (_, _) => const SizedBox(height: Espacos.respiroDoMenu),
      itemBuilder: (_, indice) => LinhaDoAchado(
        achado: _controle.achados[indice],
        termo: _controle.termo,
        marcada: indice == _marcado,
        aoToque: () => widget.aoEscolher(_controle.achados[indice]),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    String contador(int restante) =>
        restante < 0 ? textos.configuracoesPerfilExcede(-restante) : textos.configuracoesPerfilRestam(restante);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Focus(
          onKeyEvent: _aoTecla,
          child: Campo(
            rotulo: textos.buscaRotuloDoCampo,
            controle: _texto,
            aoMudar: _controle.mudar,
            aoEnviar: _escolherMarcado,
            autofoco: true,
            limite: termoMaximoDaBusca,
            rotuloDoContador: contador,
          ),
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        Semantics(liveRegion: true, child: _estado(textos)),
        if (_controle.achados.isNotEmpty) ...[
          const SizedBox(height: Espacos.rodapeDoDialogo),
          Flexible(child: _lista()),
        ],
      ],
    );
  }
}
