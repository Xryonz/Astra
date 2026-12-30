import 'package:astra_app/src/rust/api/preferencias.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const preferenciasPadrao = Preferencias(
  reduzirMovimento: false,
  altoContraste: false,
  tamanhoDaFonte: TamanhoDaFonte.padrao,
  densidade: Densidade.confortavel,
  destaque: destaqueDeFabrica,
  fundo: fundoDeFabrica,
  planoDeFundo: PlanoDeFundo.liso,
  saidaDeVoz: '',
  entradaDeVoz: '',
);

class PreferenciasDoAplicativo extends InheritedWidget {
  const PreferenciasDoAplicativo({super.key, required this.preferencias, required super.child});

  final Preferencias preferencias;

  static Preferencias of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PreferenciasDoAplicativo>()?.preferencias ?? preferenciasPadrao;

  @override
  bool updateShouldNotify(PreferenciasDoAplicativo antigo) => preferencias != antigo.preferencias;
}

extension AjustesDePreferencias on Preferencias {
  Preferencias com({
    bool? reduzirMovimento,
    bool? altoContraste,
    TamanhoDaFonte? tamanhoDaFonte,
    Densidade? densidade,
    String? destaque,
    String? fundo,
    PlanoDeFundo? planoDeFundo,
    String? saidaDeVoz,
    String? entradaDeVoz,
  }) => Preferencias(
    reduzirMovimento: reduzirMovimento ?? this.reduzirMovimento,
    altoContraste: altoContraste ?? this.altoContraste,
    tamanhoDaFonte: tamanhoDaFonte ?? this.tamanhoDaFonte,
    densidade: densidade ?? this.densidade,
    destaque: destaque ?? this.destaque,
    fundo: fundo ?? this.fundo,
    planoDeFundo: planoDeFundo ?? this.planoDeFundo,
    saidaDeVoz: saidaDeVoz ?? this.saidaDeVoz,
    entradaDeVoz: entradaDeVoz ?? this.entradaDeVoz,
  );
}

extension EscalaDoTamanhoDaFonte on TamanhoDaFonte {
  double get escala => switch (this) {
    TamanhoDaFonte.pequena => Medidas.escalaDaFontePequena,
    TamanhoDaFonte.padrao => Medidas.escalaDaFontePadrao,
    TamanhoDaFonte.grande => Medidas.escalaDaFonteGrande,
    TamanhoDaFonte.maior => Medidas.escalaDaFonteMaior,
  };
}

extension EspacoDaDensidade on Densidade {
  double get espacoEntreMensagens => switch (this) {
    Densidade.compacta => Espacos.entreMensagensCompactas,
    Densidade.confortavel => Espacos.entreMensagensConfortaveis,
    Densidade.espacosa => Espacos.entreMensagensEspacosas,
  };
}
