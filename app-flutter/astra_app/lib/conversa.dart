import 'dart:async';

import 'package:astra_app/falha.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show MensagemAoVivo;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso, Mensagem;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _larguraDaFalha = 320.0;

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

String mensagemDoErroDeEnvio(ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.dadosInvalidos => 'A mensagem está vazia ou passa de 4000 caracteres. Ajuste o texto e tente de novo.',
  ErroDeAcesso.credenciais => 'A sessão terminou. Entre de novo para enviar mensagens.',
  ErroDeAcesso.muitasTentativas => 'Muitas mensagens seguidas. Aguarde alguns segundos e tente de novo.',
  ErroDeAcesso.semConexao || ErroDeAcesso.servidor => mensagemDoErro(erro),
};

List<Mensagem> _comNovas(List<Mensagem> carregadas, List<Mensagem> novas) {
  final ids = {for (final mensagem in carregadas) mensagem.id};
  final restantes = novas.where((mensagem) => !ids.contains(mensagem.id)).toList()
    ..sort((a, b) => a.criadaEm.compareTo(b.criadaEm));
  return [...carregadas, ...restantes];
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

class ColunaDaConversa extends StatefulWidget {
  const ColunaDaConversa({
    super.key,
    required this.canal,
    required this.nome,
    required this.mensagens,
    required this.aoVivo,
    required this.tentarDeNovo,
    required this.enviar,
  });

  final String canal;
  final String nome;
  final Future<List<Mensagem>> mensagens;
  final Stream<MensagemAoVivo> aoVivo;
  final VoidCallback tentarDeNovo;
  final Future<Mensagem> Function(String texto) enviar;

  @override
  State<ColunaDaConversa> createState() => _ColunaDaConversaState();
}

class _ColunaDaConversaState extends State<ColunaDaConversa> {
  final _texto = TextEditingController();
  final _rolagem = ScrollController();
  late final StreamSubscription<MensagemAoVivo> _assinatura;
  var _novas = <Mensagem>[];
  var _enviando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _assinatura = widget.aoVivo
        .where((aviso) => aviso.canal == widget.canal)
        .listen((aviso) => _receber(aviso.mensagem));
  }

  @override
  void dispose() {
    unawaited(_assinatura.cancel());
    _texto.dispose();
    _rolagem.dispose();
    super.dispose();
  }

  void _receber(Mensagem mensagem) {
    if (_novas.any((existente) => existente.id == mensagem.id)) return;
    setState(() => _novas = [..._novas, mensagem]);
  }

  Future<void> _enviar() async {
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final enviada = await widget.enviar(_texto.text);
      if (!mounted) return;
      _texto.clear();
      _receber(enviada);
      if (_rolagem.hasClients) _rolagem.jumpTo(0);
    } catch (erro) {
      if (mounted) setState(() => _erro = mensagemDoErroDeEnvio(erro is ErroDeAcesso ? erro : ErroDeAcesso.servidor));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Widget _conteudo(AsyncSnapshot<List<Mensagem>> resultado) {
    if (resultado.connectionState != ConnectionState.done) {
      return const Text('Carregando mensagens…', style: Tipos.apoio);
    }
    if (resultado.error case final erro?) {
      return Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _larguraDaFalha),
          child: Falha(erro: erro, tentarDeNovo: widget.tentarDeNovo),
        ),
      );
    }
    final linhas = _linhas(_comNovas(resultado.requireData, _novas), DateTime.now());
    if (linhas.isEmpty) {
      return const Text('Esta conversa ainda não tem mensagens.', style: Tipos.apoio);
    }
    return ListView.separated(
      controller: _rolagem,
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
      Text('# ${widget.nome}', style: Tipos.rotulo, maxLines: 1, overflow: TextOverflow.ellipsis),
      const SizedBox(height: Espacos.rodapeDoDialogo),
      Expanded(
        child: Cartao(
          child: FutureBuilder<List<Mensagem>>(
            future: widget.mensagens,
            builder: (context, resultado) => _conteudo(resultado),
          ),
        ),
      ),
      const SizedBox(height: Espacos.rodapeDoDialogo),
      if (_erro case final erro?) ...[
        Semantics(
          liveRegion: true,
          child: Text(erro, style: Tipos.rotulo.copyWith(color: Cores.danger)),
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
      ],
      CaixaDeMensagem(dica: 'Escreva em #${widget.nome}…', controle: _texto, aoEnviar: _enviando ? null : _enviar),
    ],
  );
}
