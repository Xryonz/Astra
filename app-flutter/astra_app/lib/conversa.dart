import 'package:astra_app/falha.dart';
import 'package:astra_app/src/rust/api/sessao.dart' show Mensagem;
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

List<Widget> _linhas(List<Mensagem> mensagens, DateTime hoje) {
  final linhas = <Widget>[];
  DateTime? diaAnterior;
  for (final mensagem in mensagens) {
    final instante = DateTime.tryParse(mensagem.criadaEm)?.toLocal();
    if (instante != null && (diaAnterior == null || !_mesmoDia(instante, diaAnterior))) {
      linhas.add(Center(child: Text(rotuloDoDia(instante, hoje), style: Tipos.apoio)));
      diaAnterior = instante;
    }
    linhas.add(
      CartaoDeMensagem(
        autor: mensagem.autor,
        hora: instante == null ? '' : horaCurta(instante),
        texto: mensagem.conteudo,
      ),
    );
  }
  return linhas;
}

class ColunaDaConversa extends StatelessWidget {
  const ColunaDaConversa({super.key, required this.nome, required this.mensagens, required this.tentarDeNovo});

  final String nome;
  final Future<List<Mensagem>> mensagens;
  final VoidCallback tentarDeNovo;

  Widget _conteudo(AsyncSnapshot<List<Mensagem>> resultado) {
    if (resultado.connectionState != ConnectionState.done) {
      return const Text('Carregando mensagens…', style: Tipos.apoio);
    }
    if (resultado.error case final erro?) {
      return Align(
        alignment: Alignment.topLeft,
        child: Falha(erro: erro, tentarDeNovo: tentarDeNovo),
      );
    }
    final linhas = _linhas(resultado.requireData, DateTime.now());
    if (linhas.isEmpty) {
      return const Text('Esta conversa ainda não tem mensagens.', style: Tipos.apoio);
    }
    return ListView.separated(
      reverse: true,
      padding: EdgeInsets.zero,
      itemCount: linhas.length,
      itemBuilder: (context, indice) => linhas[linhas.length - 1 - indice],
      separatorBuilder: (context, indice) => const SizedBox(height: Espacos.rodapeDoDialogo),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('# $nome', style: Tipos.rotulo, maxLines: 1, overflow: TextOverflow.ellipsis),
      const SizedBox(height: Espacos.rodapeDoDialogo),
      Expanded(
        child: Cartao(
          child: FutureBuilder<List<Mensagem>>(
            future: mensagens,
            builder: (context, resultado) => _conteudo(resultado),
          ),
        ),
      ),
    ],
  );
}
