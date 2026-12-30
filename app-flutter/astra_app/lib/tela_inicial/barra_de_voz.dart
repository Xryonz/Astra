import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/voz.dart' show EstadoDaVoz, FaseDaVoz, MotivoDaFalhaDaVoz;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

typedef SituacaoDaChamada = ({FaseDaVoz fase, String canal, MotivoDaFalhaDaVoz? motivo, bool mudo, bool surdo});

SituacaoDaChamada? situacaoDaChamada(EstadoDaVoz estado) {
  final canal = estado.canal;
  if (estado.fase == FaseDaVoz.fora || canal == null) return null;
  return (fase: estado.fase, canal: canal, motivo: estado.motivo, mudo: estado.mudo, surdo: estado.surdo);
}

class BarraDeVoz extends StatelessWidget {
  const BarraDeVoz({
    super.key,
    required this.sala,
    required this.situacao,
    required this.aoSilenciar,
    required this.aoEnsurdecer,
    required this.aoSair,
  });

  final String sala;
  final SituacaoDaChamada situacao;
  final VoidCallback aoSilenciar;
  final VoidCallback aoEnsurdecer;
  final VoidCallback aoSair;

  String _estado(Textos textos) => switch (situacao.fase) {
    FaseDaVoz.entrando => textos.vozEntrando,
    FaseDaVoz.voltando => textos.vozReconectando,
    FaseDaVoz.falhou => _falha(textos),
    FaseDaVoz.naSala || FaseDaVoz.fora => textos.vozConectado,
  };

  String _falha(Textos textos) => switch (situacao.motivo) {
    MotivoDaFalhaDaVoz.semMotor => textos.vozFalhaSemMotor,
    MotivoDaFalhaDaVoz.semCredencial => textos.vozFalhaSemCredencial,
    MotivoDaFalhaDaVoz.semResposta => textos.vozFalhaSemResposta,
    MotivoDaFalhaDaVoz.encerrada => textos.vozFalhaEncerrada,
    MotivoDaFalhaDaVoz.naoVoltou => textos.vozFalhaNaoVoltou,
    MotivoDaFalhaDaVoz.naoEntrou || null => textos.vozFalhaNaoEntrou,
  };

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final falhou = situacao.fase == FaseDaVoz.falhou;
    return Cartao(
      sobreOFundo: true,
      raio: Raios.colunaDeCanais,
      comBorda: context.tema.comBordaDeRepouso,
      respiro: const EdgeInsets.symmetric(horizontal: Espacos.cartaoX, vertical: Espacos.cartaoYCompacto),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(sala, style: context.tema.corpo, maxLines: 1, overflow: TextOverflow.ellipsis),
                Semantics(
                  liveRegion: true,
                  child: Text(_estado(textos), style: context.tema.apoio),
                ),
              ],
            ),
          ),
          const SizedBox(width: Espacos.rodapeDoDialogo),
          BotaoIcone(
            rotulo: situacao.mudo ? textos.vozReativarMicrofone : textos.vozSilenciarMicrofone,
            icone: Icon(situacao.mudo ? LucideIcons.micOff : LucideIcons.mic),
            aoToque: falhou ? null : aoSilenciar,
            marcado: situacao.mudo && !falhou,
          ),
          const SizedBox(width: Espacos.respiroDoMenu),
          BotaoIcone(
            rotulo: situacao.surdo ? textos.vozVoltarAOuvir : textos.vozEnsurdecer,
            icone: Icon(situacao.surdo ? LucideIcons.headphoneOff : LucideIcons.headphones),
            aoToque: falhou ? null : aoEnsurdecer,
            marcado: situacao.surdo && !falhou,
          ),
          const SizedBox(width: Espacos.respiroDoMenu),
          BotaoIcone(
            rotulo: textos.vozSairDaChamada,
            icone: const Icon(LucideIcons.phoneOff),
            aoToque: aoSair,
            perigo: true,
          ),
        ],
      ),
    );
  }
}
