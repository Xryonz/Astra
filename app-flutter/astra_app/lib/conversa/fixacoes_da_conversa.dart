import 'dart:async';

import 'package:astra_app/api_de_fixadas.dart';
import 'package:astra_app/conversa/erros_da_conversa.dart';
import 'package:astra_app/fixadas/dialogo_das_fixadas.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class FixacoesDaConversa {
  FixacoesDaConversa({
    required this.api,
    required this.canal,
    required this.aoVivo,
    required this.aoMudar,
    required this.aoFalhar,
    required this.irPara,
  });

  final ApiDeFixadas api;
  final String canal;
  final Stream<MensagemAoVivo> aoVivo;
  final VoidCallback aoMudar;
  final ValueChanged<String> aoFalhar;
  final ValueChanged<String> irPara;
  final _estado = <String, bool>{};
  var _ativa = true;

  bool estaFixada(Mensagem mensagem) => _estado[mensagem.id] ?? mensagem.fixada;

  MarcaDaMensagem? marca(Textos textos, Mensagem mensagem) =>
      estaFixada(mensagem) ? MarcaDaMensagem(icone: LucideIcons.pin, rotulo: textos.conversaFixada) : null;

  void aoAviso(String id, {required bool fixada}) {
    _estado[id] = fixada;
    if (_ativa) aoMudar();
  }

  Future<void> alternar(Textos textos, Mensagem mensagem) async {
    final fixando = !estaFixada(mensagem);
    try {
      await (fixando ? api.fixar : api.desafixar)(canal: canal, mensagem: mensagem.id);
    } catch (erro) {
      final motivo = erro is ErroDeAcesso ? erro : ErroDeAcesso.servidor;
      if (_ativa) aoFalhar(mensagemDoErroDeFixacao(textos, motivo, fixando: fixando));
      return;
    }
    aoAviso(mensagem.id, fixada: fixando);
  }

  Future<void> abrirPainel(BuildContext context) async {
    final escolhida = await abrirFixadas(context, api: api, canal: canal, aoVivo: aoVivo);
    if (escolhida != null) irPara(escolhida.id);
  }

  Widget botao(BuildContext context) => BotaoIcone(
    pequeno: true,
    rotulo: Textos.of(context).fixadasTitulo,
    icone: const Icon(LucideIcons.pin),
    aoToque: () => unawaited(abrirPainel(context)),
  );

  void descartar() => _ativa = false;
}
