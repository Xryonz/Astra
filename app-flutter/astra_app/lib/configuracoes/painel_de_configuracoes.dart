import 'package:astra_app/configuracoes/aba_da_conta.dart';
import 'package:astra_app/configuracoes/aba_de_acessibilidade.dart';
import 'package:astra_app/configuracoes/aba_sobre.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_app/src/rust/api/preferencias.dart' show Preferencias;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

class PainelDeConfiguracoes extends StatefulWidget {
  const PainelDeConfiguracoes({
    super.key,
    required this.obterConta,
    required this.versao,
    required this.preferencias,
    required this.aoMudarReduzirMovimento,
    required this.aoFechar,
  });

  final Future<DadosDaConta> Function() obterConta;
  final String Function() versao;
  final ValueListenable<Preferencias> preferencias;
  final ValueChanged<bool> aoMudarReduzirMovimento;
  final VoidCallback aoFechar;

  @override
  State<PainelDeConfiguracoes> createState() => _PainelDeConfiguracoesState();
}

class _PainelDeConfiguracoesState extends State<PainelDeConfiguracoes> {
  late Future<DadosDaConta> _conta = widget.obterConta()..ignore();
  var _aba = 0;

  void _recarregarConta() {
    setState(() {
      _conta = widget.obterConta()..ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return PainelDeAbas(
      titulo: textos.configuracoesTitulo,
      rotuloDeFechar: textos.configuracoesFechar,
      abas: [textos.configuracoesAbaConta, textos.configuracoesAbaAcessibilidade, textos.configuracoesAbaSobre],
      selecionada: _aba,
      aoEscolher: (indice) => setState(() => _aba = indice),
      aoFechar: widget.aoFechar,
      child: switch (_aba) {
        0 => AbaDaConta(conta: _conta, tentarDeNovo: _recarregarConta),
        1 => ValueListenableBuilder<Preferencias>(
          valueListenable: widget.preferencias,
          builder: (context, preferencias, _) => AbaDeAcessibilidade(
            reduzirMovimento: preferencias.reduzirMovimento,
            aoMudarReduzirMovimento: widget.aoMudarReduzirMovimento,
          ),
        ),
        _ => AbaSobre(versao: widget.versao()),
      },
    );
  }
}
