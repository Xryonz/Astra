import 'package:astra_app/conversa/linhas_do_dia.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _linhasDoTexto = 3;

class LinhaDaFixada extends StatelessWidget {
  const LinhaDaFixada({super.key, required this.mensagem, required this.aoToque, this.autofoco = false});

  final Mensagem mensagem;
  final VoidCallback aoToque;
  final bool autofoco;

  String _quando(Textos textos) {
    final instante = DateTime.tryParse(mensagem.criadaEm)?.toLocal();
    if (instante == null) return '';
    return textos.fixadasQuando(rotuloDoDia(textos, instante, DateTime.now()), horaCurta(instante));
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final quando = _quando(textos);
    return ItemDeLista(
      aoToque: aoToque,
      autofoco: autofoco,
      child: Semantics(
        label: textos.fixadasRotuloDaLinha(mensagem.autor, quando, mensagem.conteudo),
        excludeSemantics: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AvatarDeInicial(nome: mensagem.autor, foto: mensagem.avatar),
            const SizedBox(width: Espacos.rodapeDoDialogo),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          mensagem.autor,
                          style: context.tema.corpo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: Espacos.rodapeDoDialogo),
                      Text(quando, style: context.tema.apoio),
                    ],
                  ),
                  const SizedBox(height: Espacos.respiroDoMenu),
                  Text(
                    mensagem.conteudo,
                    style: context.tema.rotulo,
                    maxLines: _linhasDoTexto,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
