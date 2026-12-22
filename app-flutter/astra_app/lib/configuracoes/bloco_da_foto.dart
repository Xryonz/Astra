import 'package:astra_app/configuracoes/controle_do_perfil.dart';
import 'package:astra_app/configuracoes/dialogo_da_foto.dart';
import 'package:astra_app/configuracoes/erros_da_foto.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class BlocoDaFoto extends StatelessWidget {
  const BlocoDaFoto({super.key, required this.controle});

  final ControleDoPerfil controle;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final erro = controle.erroDaFoto;
    return GrupoDeConfiguracao(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Espacos.respiroDoDialogo, vertical: Espacos.campoY),
          child: Row(
            children: [
              AvatarDeInicial(nome: controle.nome.text, grande: true, foto: controle.avatar, animada: true),
              const SizedBox(width: Espacos.respiroDoDialogo),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(textos.configuracoesPerfilFoto, style: context.tema.corpo),
                    const SizedBox(height: Espacos.rotuloAoCampo),
                    Wrap(
                      spacing: Espacos.rodapeDoDialogo,
                      runSpacing: Espacos.rodapeDoDialogo,
                      children: [
                        Botao(
                          texto: textos.configuracoesPerfilTrocarFoto,
                          aoToque: controle.fotoOcupada
                              ? null
                              : () => controle.trocarFoto(
                                  rotuloDoFiltro: textos.configuracoesPerfilFiltroDeImagens,
                                  pedirRecorte: (previa) => pedirRecorteDaFoto(context, previa),
                                ),
                        ),
                        if (controle.avatar != null)
                          Botao(
                            texto: textos.configuracoesPerfilRemoverFoto,
                            aoToque: controle.fotoOcupada ? null : controle.removerFoto,
                            variante: VarianteDeBotao.secundario,
                          ),
                      ],
                    ),
                    Semantics(
                      liveRegion: true,
                      child: switch ((erro, controle.fotoOcupada)) {
                        (final erro?, _) => Padding(
                          padding: const EdgeInsets.only(top: Espacos.rodapeDoDialogo),
                          child: Text(
                            mensagemDoErroDaFoto(textos, erro),
                            style: context.tema.rotulo.copyWith(color: Cores.danger),
                          ),
                        ),
                        (_, true) => Padding(
                          padding: const EdgeInsets.only(top: Espacos.rodapeDoDialogo),
                          child: Text(textos.configuracoesPerfilFotoOcupada, style: context.tema.apoio),
                        ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
