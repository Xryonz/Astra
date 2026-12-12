import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _meses = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

String _dois(int valor) => valor.toString().padLeft(2, '0');

bool _mesmoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String horaCurta(DateTime instante) => '${_dois(instante.hour)}:${_dois(instante.minute)}';

String rotuloDoDia(DateTime dia, DateTime hoje) {
  if (_mesmoDia(dia, hoje)) return 'hoje';
  if (_mesmoDia(dia, DateTime(hoje.year, hoje.month, hoje.day - 1))) return 'ontem';
  final dataSemAno = '${dia.day} de ${_meses[dia.month - 1]}';
  return dia.year == hoje.year ? dataSemAno : '$dataSemAno de ${dia.year}';
}

List<Mensagem> porHora(List<Mensagem> mensagens) =>
    mensagens.toList()..sort((a, b) => a.criadaEm.compareTo(b.criadaEm));

({List<Widget> linhas, DateTime? dia}) linhasPorDia(
  List<Mensagem> mensagens,
  DateTime hoje,
  Widget Function(Mensagem mensagem, String hora) cartao, [
  DateTime? diaInicial,
]) {
  final linhas = <Widget>[];
  DateTime? diaAnterior = diaInicial;
  for (final mensagem in mensagens) {
    final instante = DateTime.tryParse(mensagem.criadaEm)?.toLocal();
    if (instante != null && (diaAnterior == null || !_mesmoDia(instante, diaAnterior))) {
      linhas.add(Center(child: Text(rotuloDoDia(instante, hoje), style: Tipos.apoio)));
      diaAnterior = instante;
    }
    linhas.add(cartao(mensagem, instante == null ? '' : horaCurta(instante)));
  }
  return (linhas: linhas, dia: diaAnterior);
}
