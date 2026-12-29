import 'package:astra_app/api_do_seletor.dart' show EmojisDoSeletor;
import 'package:astra_app/configuracoes/bloco_da_foto.dart';
import 'package:astra_app/configuracoes/bloco_do_banner.dart';
import 'package:astra_app/configuracoes/campo_da_cor.dart';
import 'package:astra_app/configuracoes/campo_do_recado.dart';
import 'package:astra_app/configuracoes/controle_do_perfil.dart';
import 'package:astra_app/configuracoes/erros_do_perfil.dart';
import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AbaDoPerfil extends StatelessWidget {
  const AbaDoPerfil({super.key, required this.controle, required this.emojis});

  final ControleDoPerfil controle;
  final EmojisDoSeletor? emojis;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controle,
    builder: (context, _) => switch (controle.fase) {
      FaseDoPerfil.carregando => Text(Textos.of(context).configuracoesPerfilCarregando, style: context.tema.apoio),
      FaseDoPerfil.falhouAoCarregar => Falha(erro: controle.erroAoCarregar!, tentarDeNovo: controle.carregar),
      FaseDoPerfil.pronto => _Formulario(controle: controle, emojis: emojis),
    },
  );
}

class _Formulario extends StatelessWidget {
  const _Formulario({required this.controle, required this.emojis});

  final ControleDoPerfil controle;
  final EmojisDoSeletor? emojis;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final erro = controle.erroAoSalvar;
    String contador(int restante) =>
        restante < 0 ? textos.configuracoesPerfilExcede(-restante) : textos.configuracoesPerfilRestam(restante);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BlocoDaFoto(controle: controle),
        const SizedBox(height: Espacos.respiroDoDialogo),
        BlocoDoBanner(controle: controle),
        const SizedBox(height: Espacos.respiroDoDialogo),
        GrupoDeConfiguracao(
          children: [
            _LinhaDeCampo(
              Campo(
                rotulo: textos.configuracoesPerfilNome,
                controle: controle.nome,
                aoEnviar: controle.salvar,
                limite: limiteDoNome,
                rotuloDoContador: contador,
              ),
            ),
            _LinhaDeCampo(
              Campo(
                rotulo: textos.configuracoesPerfilPronomes,
                controle: controle.pronomes,
                aoEnviar: controle.salvar,
                limite: limiteDosPronomes,
                rotuloDoContador: contador,
              ),
            ),
            _LinhaDeCampo(
              Campo(
                rotulo: textos.configuracoesPerfilSobreMim,
                controle: controle.sobreMim,
                linhasMinimas: 4,
                linhasMaximas: 8,
                limite: limiteDoSobreMim,
                rotuloDoContador: contador,
              ),
            ),
            _LinhaDeCampo(CampoDoRecado(controle: controle, emojis: emojis, contador: contador)),
            _LinhaDeCampo(CampoDaCor(controle: controle)),
          ],
        ),
        const SizedBox(height: Espacos.respiroDoDialogo),
        Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: switch ((erro, controle.recemSalvo)) {
                  (final erro?, _) => Text(
                    mensagemDoErroDoPerfil(textos, erro),
                    style: context.tema.rotulo.copyWith(color: Cores.danger),
                  ),
                  (_, true) => Text(textos.configuracoesPerfilSalvo, style: context.tema.apoio),
                  _ => const SizedBox.shrink(),
                },
              ),
            ),
            const SizedBox(width: Espacos.rodapeDoDialogo),
            Botao(
              texto: textos.configuracoesPerfilDescartar,
              aoToque: controle.alterado && !controle.salvando ? controle.descartar : null,
              variante: VarianteDeBotao.secundario,
            ),
            const SizedBox(width: Espacos.rodapeDoDialogo),
            Botao(texto: textos.configuracoesPerfilSalvar, aoToque: controle.podeSalvar ? controle.salvar : null),
          ],
        ),
      ],
    );
  }
}

class _LinhaDeCampo extends StatelessWidget {
  const _LinhaDeCampo(this.campo);

  final Widget campo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Espacos.respiroDoDialogo, vertical: Espacos.campoY),
    child: campo,
  );
}
