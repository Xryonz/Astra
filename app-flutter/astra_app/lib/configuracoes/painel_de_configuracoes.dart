import 'package:astra_app/configuracoes/aba_da_conta.dart';
import 'package:astra_app/configuracoes/aba_sobre.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class PainelDeConfiguracoes extends StatefulWidget {
  const PainelDeConfiguracoes({super.key, required this.obterConta, required this.versao, required this.aoFechar});

  final Future<DadosDaConta> Function() obterConta;
  final String Function() versao;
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
      abas: [textos.configuracoesAbaConta, textos.configuracoesAbaSobre],
      selecionada: _aba,
      aoEscolher: (indice) => setState(() => _aba = indice),
      aoFechar: widget.aoFechar,
      child: _aba == 0 ? AbaDaConta(conta: _conta, tentarDeNovo: _recarregarConta) : AbaSobre(versao: widget.versao()),
    );
  }
}
