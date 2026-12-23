import 'dart:async';

import 'package:astra_app/api_do_seletor.dart' show EmojisDoSeletor;
import 'package:astra_app/conversa/anexos_a_enviar.dart';
import 'package:astra_app/conversa/anexos_da_mensagem.dart' show tamanhoDoArquivo;
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/seletor_de_emoji/dialogo_de_emoji.dart' show abrirEmojis;
import 'package:astra_app/seletor_de_emoji/inserir_no_cursor.dart';
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class CaixaDaConversa extends StatefulWidget {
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
    this.emojis,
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
  final EmojisDoSeletor? emojis;

  @override
  State<CaixaDaConversa> createState() => _CaixaDaConversaState();
}

class _CaixaDaConversaState extends State<CaixaDaConversa> {
  final _pedidoDeFoco = ValueNotifier(0);

  @override
  void dispose() {
    _pedidoDeFoco.dispose();
    super.dispose();
  }

  Future<void> _abrirEmojis(EmojisDoSeletor emojis) async {
    await abrirEmojis(context, emojis: emojis, aoEscolher: widget.controle.inserir);
    if (mounted) _pedidoDeFoco.value++;
  }

  Widget? _botoesDoSeletor(Textos textos) {
    final emojis = widget.emojis;
    final botoes = [
      if (emojis != null)
        BotaoIcone(
          rotulo: textos.emojiAbrir,
          icone: const Icon(LucideIcons.smile),
          aoToque: widget.enviando ? null : () => unawaited(_abrirEmojis(emojis)),
        ),
      if (widget.editando == null && widget.aoAbrirSeletor != null)
        BotaoIcone(
          rotulo: textos.seletorAbrir,
          icone: const Icon(LucideIcons.sticker),
          aoToque: widget.enviando ? null : widget.aoAbrirSeletor,
        ),
    ];
    return botoes.isEmpty
        ? null
        : Row(mainAxisSize: MainAxisSize.min, spacing: Espacos.rodapeDoDialogo, children: botoes);
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final anexosDaCaixa = widget.editando == null ? widget.anexos : null;
    return ListenableBuilder(
      listenable: Listenable.merge([?anexosDaCaixa]),
      builder: (context, _) => CaixaDeMensagem(
        dica: widget.sussurro ? textos.conversaDicaSussurro(widget.nome) : textos.conversaDica(widget.nome),
        rotuloDoBotao: widget.editando == null ? textos.conversaEnviar : textos.conversaSalvar,
        rotuloDaFaixa: switch ((widget.editando, widget.respondendo)) {
          (Mensagem(), _) => textos.conversaEditando,
          (_, final Mensagem alvo) => textos.conversaRespondendoA(alvo.autor),
          _ => null,
        },
        rotuloDeCancelar: textos.conversaCancelar,
        rotuloDoContador: (restante) =>
            restante < 0 ? textos.conversaExcede(-restante) : textos.conversaRestam(restante),
        controle: widget.controle,
        aoEnviar: widget.enviando ? null : widget.aoEnviar,
        autofoco: true,
        aoCancelar: widget.aoCancelar,
        rotuloDoAnexar: anexosDaCaixa == null ? null : textos.conversaAnexar,
        aoAnexar: widget.enviando ? null : widget.aoAnexar,
        seletor: _botoesDoSeletor(textos),
        pedidoDeFoco: _pedidoDeFoco,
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
            aoRemover: widget.enviando ? null : pendentes.remover,
          ),
          _ => null,
        },
        temAnexos: anexosDaCaixa != null && !anexosDaCaixa.vazio,
      ),
    );
  }
}
