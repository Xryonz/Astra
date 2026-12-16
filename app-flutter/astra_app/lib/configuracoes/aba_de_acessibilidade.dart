import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/preferencias.dart';
import 'package:astra_app/src/rust/api/preferencias.dart' show Densidade, Preferencias, TamanhoDaFonte;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AbaDeAcessibilidade extends StatelessWidget {
  const AbaDeAcessibilidade({super.key, required this.preferencias, required this.aoMudar});

  final Preferencias preferencias;
  final ValueChanged<Preferencias> aoMudar;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return GrupoDeConfiguracao(
      children: [
        LinhaDeOpcoes<TamanhoDaFonte>(
          rotulo: textos.configuracoesAcessibilidadeFonte,
          descricao: textos.configuracoesAcessibilidadeFonteDescricao,
          opcoes: [
            (valor: TamanhoDaFonte.pequena, rotulo: textos.configuracoesFontePequena),
            (valor: TamanhoDaFonte.padrao, rotulo: textos.configuracoesFontePadrao),
            (valor: TamanhoDaFonte.grande, rotulo: textos.configuracoesFonteGrande),
            (valor: TamanhoDaFonte.maior, rotulo: textos.configuracoesFonteMaior),
          ],
          escolhida: preferencias.tamanhoDaFonte,
          aoEscolher: (valor) => aoMudar(preferencias.com(tamanhoDaFonte: valor)),
        ),
        LinhaDeOpcoes<Densidade>(
          rotulo: textos.configuracoesAcessibilidadeDensidade,
          descricao: textos.configuracoesAcessibilidadeDensidadeDescricao,
          opcoes: [
            (valor: Densidade.compacta, rotulo: textos.configuracoesDensidadeCompacta),
            (valor: Densidade.confortavel, rotulo: textos.configuracoesDensidadeConfortavel),
            (valor: Densidade.espacosa, rotulo: textos.configuracoesDensidadeEspacosa),
          ],
          escolhida: preferencias.densidade,
          aoEscolher: (valor) => aoMudar(preferencias.com(densidade: valor)),
        ),
        LinhaDeChave(
          rotulo: textos.configuracoesAcessibilidadeAltoContraste,
          descricao: textos.configuracoesAcessibilidadeAltoContrasteDescricao,
          ligada: preferencias.altoContraste,
          aoMudar: (valor) => aoMudar(preferencias.com(altoContraste: valor)),
        ),
        LinhaDeChave(
          rotulo: textos.configuracoesAcessibilidadeReduzirMovimento,
          descricao: textos.configuracoesAcessibilidadeReduzirMovimentoDescricao,
          ligada: preferencias.reduzirMovimento,
          aoMudar: (valor) => aoMudar(preferencias.com(reduzirMovimento: valor)),
        ),
      ],
    );
  }
}
