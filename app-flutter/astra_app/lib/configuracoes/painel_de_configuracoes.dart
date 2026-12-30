import 'package:astra_app/api_do_seletor.dart' show EmojisDoSeletor;
import 'package:astra_app/configuracoes/aba_da_conta.dart';
import 'package:astra_app/configuracoes/aba_de_acessibilidade.dart';
import 'package:astra_app/configuracoes/aba_de_aparencia.dart';
import 'package:astra_app/configuracoes/aba_de_voz.dart';
import 'package:astra_app/configuracoes/aba_do_perfil.dart';
import 'package:astra_app/configuracoes/aba_sobre.dart';
import 'package:astra_app/configuracoes/controle_do_perfil.dart';
import 'package:astra_app/edicao_do_perfil.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_app/src/rust/api/preferencias.dart' show Preferencias;
import 'package:astra_app/src/rust/api/voz.dart' show AparelhosDeVoz;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

class PainelDeConfiguracoes extends StatefulWidget {
  const PainelDeConfiguracoes({
    super.key,
    required this.obterConta,
    required this.edicaoDoPerfil,
    required this.emojis,
    required this.aoSalvarPerfil,
    required this.versao,
    required this.preferencias,
    required this.aoMudarPreferencias,
    required this.listarAparelhos,
    required this.aoFechar,
  });

  final Future<DadosDaConta> Function() obterConta;
  final EdicaoDoPerfil edicaoDoPerfil;
  final EmojisDoSeletor? emojis;
  final VoidCallback aoSalvarPerfil;
  final String Function() versao;
  final ValueListenable<Preferencias> preferencias;
  final ValueChanged<Preferencias> aoMudarPreferencias;
  final Future<AparelhosDeVoz> Function() listarAparelhos;
  final VoidCallback aoFechar;

  @override
  State<PainelDeConfiguracoes> createState() => _PainelDeConfiguracoesState();
}

class _PainelDeConfiguracoesState extends State<PainelDeConfiguracoes> {
  late Future<DadosDaConta> _conta = widget.obterConta()..ignore();
  late Future<AparelhosDeVoz> _aparelhos = widget.listarAparelhos()..ignore();
  late final ControleDoPerfil _perfil;
  var _aba = 0;

  @override
  void initState() {
    super.initState();
    _perfil = ControleDoPerfil(edicao: widget.edicaoDoPerfil, aoSalvar: widget.aoSalvarPerfil);
  }

  @override
  void dispose() {
    _perfil.dispose();
    super.dispose();
  }

  void _recarregarConta() {
    setState(() {
      _conta = widget.obterConta()..ignore();
    });
  }

  void _procurarAparelhos() {
    setState(() {
      _aparelhos = widget.listarAparelhos()..ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return PainelDeAbas(
      titulo: textos.configuracoesTitulo,
      rotuloDeFechar: textos.configuracoesFechar,
      abas: [
        textos.configuracoesAbaPerfil,
        textos.configuracoesAbaConta,
        textos.configuracoesAbaAparencia,
        textos.configuracoesAbaAcessibilidade,
        textos.configuracoesAbaVoz,
        textos.configuracoesAbaSobre,
      ],
      selecionada: _aba,
      aoEscolher: (indice) => setState(() => _aba = indice),
      aoFechar: widget.aoFechar,
      child: switch (_aba) {
        0 => AbaDoPerfil(controle: _perfil, emojis: widget.emojis),
        1 => AbaDaConta(conta: _conta, tentarDeNovo: _recarregarConta),
        2 => ValueListenableBuilder<Preferencias>(
          valueListenable: widget.preferencias,
          builder: (context, preferencias, _) =>
              AbaDeAparencia(preferencias: preferencias, aoMudar: widget.aoMudarPreferencias),
        ),
        3 => ValueListenableBuilder<Preferencias>(
          valueListenable: widget.preferencias,
          builder: (context, preferencias, _) =>
              AbaDeAcessibilidade(preferencias: preferencias, aoMudar: widget.aoMudarPreferencias),
        ),
        4 => ValueListenableBuilder<Preferencias>(
          valueListenable: widget.preferencias,
          builder: (context, preferencias, _) => AbaDeVoz(
            aparelhos: _aparelhos,
            tentarDeNovo: _procurarAparelhos,
            preferencias: preferencias,
            aoMudar: widget.aoMudarPreferencias,
          ),
        ),
        _ => AbaSobre(versao: widget.versao()),
      },
    );
  }
}
