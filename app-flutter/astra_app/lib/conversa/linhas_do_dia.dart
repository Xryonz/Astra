import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

final _instantes = Expando<DateTime>();

DateTime? instanteDaMensagem(Mensagem mensagem) =>
    _instantes[mensagem] ??= DateTime.tryParse(mensagem.criadaEm)?.toLocal();

String _dois(int valor) => valor.toString().padLeft(2, '0');

bool _mesmoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String horaCurta(DateTime instante) => '${_dois(instante.hour)}:${_dois(instante.minute)}';

String rotuloDoDia(Textos textos, DateTime dia, DateTime hoje) {
  if (_mesmoDia(dia, hoje)) return textos.conversaHoje;
  if (_mesmoDia(dia, DateTime(hoje.year, hoje.month, hoje.day - 1))) return textos.conversaOntem;
  return dia.year == hoje.year ? textos.conversaDia(dia) : textos.conversaDiaComAno(dia);
}

List<Mensagem> porHora(List<Mensagem> mensagens) =>
    mensagens.toList()..sort((a, b) => a.criadaEm.compareTo(b.criadaEm));

({List<Widget> linhas, DateTime? dia}) linhasPorDia(
  Textos textos,
  List<Mensagem> mensagens,
  DateTime hoje,
  Widget Function(Mensagem mensagem, String hora) cartao, [
  DateTime? diaInicial,
]) {
  final linhas = <Widget>[];
  DateTime? diaAnterior = diaInicial;
  for (final mensagem in mensagens) {
    final instante = instanteDaMensagem(mensagem);
    if (instante != null && (diaAnterior == null || !_mesmoDia(instante, diaAnterior))) {
      linhas.add(Center(child: _RotuloDoDia(rotuloDoDia(textos, instante, hoje))));
      diaAnterior = instante;
    }
    linhas.add(cartao(mensagem, instante == null ? '' : horaCurta(instante)));
  }
  return (linhas: linhas, dia: diaAnterior);
}

class _RotuloDoDia extends StatelessWidget {
  const _RotuloDoDia(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Text(texto, style: context.tema.apoio);
}
