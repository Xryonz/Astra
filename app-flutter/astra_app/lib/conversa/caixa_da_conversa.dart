import 'package:astra_app/conversa/anexos_a_enviar.dart';
import 'package:astra_app/conversa/anexos_da_mensagem.dart' show tamanhoDoArquivo;
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class CaixaDaConversa extends StatelessWidget {
  const CaixaDaConversa({
    super.key,
    required this.nome,
    required this.sussurro,
    required this.controle,
    required this.editando,
    required this.respondendo,
    required this.enviando,
    required this.aoEnviar,
    required this.aoCancelar,
    required this.aoAnexar,
    required this.anexos,
    this.aoAbrirSeletor,
  });

  final String nome;
  final bool sussurro;
  final TextEditingController controle;
  final Mensagem? editando;
  final Mensagem? respondendo;
  final bool enviando;
  final VoidCallback aoEnviar;
  final VoidCallback? aoCancelar;
  final VoidCallback aoAnexar;
  final AnexosAEnviar? anexos;
  final VoidCallback? aoAbrirSeletor;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final anexosDaCaixa = editando == null ? anexos : null;
    return ListenableBuilder(
      listenable: Listenable.merge([?anexosDaCaixa]),
      builder: (context, _) => CaixaDeMensagem(
        dica: sussurro ? textos.conversaDicaSussurro(nome) : textos.conversaDica(nome),
        rotuloDoBotao: editando == null ? textos.conversaEnviar : textos.conversaSalvar,
        rotuloDaFaixa: switch ((editando, respondendo)) {
          (Mensagem(), _) => textos.conversaEditando,
          (_, final Mensagem alvo) => textos.conversaRespondendoA(alvo.autor),
          _ => null,
        },
        rotuloDeCancelar: textos.conversaCancelar,
        rotuloDoContador: (restante) =>
            restante < 0 ? textos.conversaExcede(-restante) : textos.conversaRestam(restante),
        controle: controle,
        aoEnviar: enviando ? null : aoEnviar,
        autofoco: true,
        aoCancelar: aoCancelar,
        rotuloDoAnexar: anexosDaCaixa == null ? null : textos.conversaAnexar,
        aoAnexar: enviando ? null : aoAnexar,
        seletor: editando == null && aoAbrirSeletor != null
            ? BotaoIcone(
                rotulo: textos.seletorAbrir,
                icone: const Icon(LucideIcons.sticker),
                aoToque: enviando ? null : aoAbrirSeletor,
              )
            : null,
        pendentes: switch (anexosDaCaixa) {
          AnexosAEnviar(vazio: false) && final pendentes => AnexosPendentes(
            anexos: [
              for (final (indice, arquivo) in pendentes.arquivos.indexed)
                AnexoPendente(
                  nome: arquivo.nome,
                  detalhe: pendentes.enviando
                      ? textos.conversaAnexoEnviando(pendentes.porcentagem(indice))
                      : tamanhoDoArquivo(textos, arquivo.tamanho),
                ),
            ],
            rotuloDeRemover: textos.conversaRemoverAnexo,
            aoRemover: enviando ? null : pendentes.remover,
          ),
          _ => null,
        },
        temAnexos: anexosDaCaixa != null && !anexosDaCaixa.vazio,
      ),
    );
  }
}
