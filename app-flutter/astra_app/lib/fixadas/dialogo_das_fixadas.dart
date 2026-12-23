import 'dart:async';

import 'package:astra_app/api_de_fixadas.dart';
import 'package:astra_app/falha.dart';
import 'package:astra_app/fixadas/linha_da_fixada.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo, TipoDeAviso;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

Future<Mensagem?> abrirFixadas(
  BuildContext context, {
  required ApiDeFixadas api,
  required String canal,
  required Stream<MensagemAoVivo> aoVivo,
}) => abrirDialogo<Mensagem>(
  context,
  titulo: Textos.of(context).fixadasTitulo,
  largura: Medidas.larguraDoDialogoMedio,
  corpo: (_, responder) => CorpoDasFixadas(
    listar: () => api.listar(canal: canal),
    mudancas: aoVivo.where((aviso) => aviso.canal == canal && aviso.tipo == TipoDeAviso.fixacao),
    aoEscolher: responder,
  ),
);

class CorpoDasFixadas extends StatefulWidget {
  const CorpoDasFixadas({super.key, required this.listar, required this.mudancas, required this.aoEscolher});

  final Future<List<Mensagem>> Function() listar;
  final Stream<MensagemAoVivo> mudancas;
  final ValueChanged<Mensagem> aoEscolher;

  @override
  State<CorpoDasFixadas> createState() => _CorpoDasFixadasState();
}

class _CorpoDasFixadasState extends State<CorpoDasFixadas> {
  late Future<List<Mensagem>> _fixadas = widget.listar();
  late final StreamSubscription<MensagemAoVivo> _assinatura;

  @override
  void initState() {
    super.initState();
    _assinatura = widget.mudancas.listen((_) => _reler());
  }

  @override
  void dispose() {
    unawaited(_assinatura.cancel());
    super.dispose();
  }

  void _reler() {
    setState(() {
      _fixadas = widget.listar();
    });
  }

  Widget _lista(List<Mensagem> fixadas) => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: Medidas.alturaMaximaDaListaDeBusca),
    child: ListView.separated(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      itemCount: fixadas.length,
      separatorBuilder: (_, _) => const SizedBox(height: Espacos.respiroDoMenu),
      itemBuilder: (_, indice) => LinhaDaFixada(
        mensagem: fixadas[indice],
        autofoco: indice == 0,
        aoToque: () => widget.aoEscolher(fixadas[indice]),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return FutureBuilder<List<Mensagem>>(
      future: _fixadas,
      builder: (context, resultado) {
        if (resultado.error case final erro?) return Falha(erro: erro, tentarDeNovo: _reler);
        return switch (resultado.data) {
          null => Semantics(
            liveRegion: true,
            child: Text(textos.fixadasCarregando, style: context.tema.apoio),
          ),
          [] => Text(textos.fixadasVazia, style: context.tema.apoio),
          final fixadas => _lista(fixadas),
        };
      },
    );
  }
}
