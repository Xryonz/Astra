import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/preferencias.dart';
import 'package:astra_app/src/rust/api/preferencias.dart' show Preferencias;
import 'package:astra_app/src/rust/api/voz.dart' show AparelhosDeVoz, FalhaDosAparelhos;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AbaDeVoz extends StatelessWidget {
  const AbaDeVoz({
    super.key,
    required this.aparelhos,
    required this.tentarDeNovo,
    required this.preferencias,
    required this.aoMudar,
  });

  final Future<AparelhosDeVoz> aparelhos;
  final VoidCallback tentarDeNovo;
  final Preferencias preferencias;
  final ValueChanged<Preferencias> aoMudar;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return FutureBuilder<AparelhosDeVoz>(
      future: aparelhos,
      builder: (context, resultado) {
        if (resultado.error case final erro?) return _SemAparelhos(erro: erro, tentarDeNovo: tentarDeNovo);
        final lidos = resultado.data;
        if (lidos == null) return Text(textos.configuracoesVozProcurando, style: context.tema.apoio);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Espacos.respiroDoDialogo,
          children: [
            ListaDeEscolha<String>(
              rotulo: textos.configuracoesVozSaida,
              descricao: textos.configuracoesVozSaidaDescricao,
              opcoes: _opcoes(textos, lidos.saidas, preferencias.saidaDeVoz),
              escolhida: preferencias.saidaDeVoz,
              aoEscolher: (nome) => aoMudar(preferencias.com(saidaDeVoz: nome)),
            ),
            ListaDeEscolha<String>(
              rotulo: textos.configuracoesVozEntrada,
              descricao: textos.configuracoesVozEntradaDescricao,
              opcoes: _opcoes(textos, lidos.entradas, preferencias.entradaDeVoz),
              escolhida: preferencias.entradaDeVoz,
              aoEscolher: (nome) => aoMudar(preferencias.com(entradaDeVoz: nome)),
            ),
          ],
        );
      },
    );
  }

  List<({String valor, String rotulo})> _opcoes(Textos textos, List<String> nomes, String escolhido) {
    final indisponivel = escolhido.isNotEmpty && nomes.where((nome) => nome == escolhido).length != 1;
    return [
      (valor: '', rotulo: textos.configuracoesVozPadrao),
      for (final nome in nomes.toSet())
        if (!indisponivel || nome != escolhido) (valor: nome, rotulo: nome),
      if (indisponivel) (valor: escolhido, rotulo: textos.configuracoesVozIndisponivel(escolhido)),
    ];
  }
}

class _SemAparelhos extends StatelessWidget {
  const _SemAparelhos({required this.erro, required this.tentarDeNovo});

  final Object erro;
  final VoidCallback tentarDeNovo;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Espacos.rodapeDoDialogo,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            erro == FalhaDosAparelhos.semMotor ? textos.configuracoesVozSemMotor : textos.configuracoesVozNaoListou,
            style: context.tema.rotulo.copyWith(color: Cores.danger),
          ),
        ),
        Botao(texto: textos.falhaTentarDeNovo, aoToque: tentarDeNovo, variante: VarianteDeBotao.secundario),
      ],
    );
  }
}
