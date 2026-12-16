import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AbaDaConta extends StatelessWidget {
  const AbaDaConta({super.key, required this.conta, required this.tentarDeNovo});

  final Future<DadosDaConta> conta;
  final VoidCallback tentarDeNovo;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return FutureBuilder<DadosDaConta>(
      future: conta,
      builder: (context, resultado) {
        if (resultado.error case final erro?) return Falha(erro: erro, tentarDeNovo: tentarDeNovo);
        final dados = resultado.data;
        if (dados == null) return Text(textos.configuracoesContaCarregando, style: context.tema.apoio);
        final desde = DateTime.tryParse(dados.criadoEm)?.toLocal();
        return GrupoDeConfiguracao(
          children: [
            LinhaDeConfiguracao(rotulo: textos.configuracoesContaUsuario, valor: '@${dados.usuario}'),
            LinhaDeConfiguracao(rotulo: textos.configuracoesContaEmail, valor: dados.email),
            LinhaDeConfiguracao(
              rotulo: textos.configuracoesContaVerificacao,
              valor: dados.emailVerificado ? textos.configuracoesContaConferido : textos.configuracoesContaNaoConferido,
            ),
            if (desde != null)
              LinhaDeConfiguracao(
                rotulo: textos.configuracoesContaDesde,
                valor: textos.configuracoesContaDesdeData(desde),
              ),
          ],
        );
      },
    );
  }
}
