import 'package:astra_app/falha.dart';
import 'package:astra_app/src/rust/api/membros.dart' show Membro;
import 'package:astra_app/src/rust/api/sessao.dart' show EstadoDePresenca, PerfilDaPessoa;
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
const _linhasDaBio = 3;

Presenca _presenca(EstadoDePresenca estado) => switch (estado) {
  EstadoDePresenca.online => Presenca.online,
  EstadoDePresenca.ausente => Presenca.ausente,
  EstadoDePresenca.naoPerturbe => Presenca.naoPerturbe,
  EstadoDePresenca.offline => Presenca.offline,
};

String? _desde(String criadoEm) {
  final data = DateTime.tryParse(criadoEm)?.toLocal();
  return data == null ? null : '${_meses[data.month - 1]} de ${data.year}';
}

String? _vinculos(PerfilDaPessoa perfil) {
  final amigos = perfil.amigosEmComum;
  final constelacoes = perfil.constelacoesEmComum;
  final partes = [
    if (amigos > 0) amigos == 1 ? '1 amigo em comum' : '$amigos amigos em comum',
    if (constelacoes > 0) constelacoes == 1 ? '1 constelação em comum' : '$constelacoes constelações em comum',
  ];
  return partes.isEmpty ? null : partes.join(' · ');
}

String? _recado(PerfilDaPessoa perfil) {
  final partes = [?perfil.emojiDoRecado, ?perfil.recado];
  return partes.isEmpty ? null : partes.join(' ');
}

class PerfilDoMembro extends StatefulWidget {
  const PerfilDoMembro({super.key, required this.membro, required this.carregar});

  final Membro membro;
  final Future<PerfilDaPessoa> Function() carregar;

  @override
  State<PerfilDoMembro> createState() => _PerfilDoMembroState();
}

class _PerfilDoMembroState extends State<PerfilDoMembro> {
  late Future<PerfilDaPessoa> _perfil = widget.carregar()..ignore();

  void _tentarDeNovo() {
    setState(() {
      _perfil = widget.carregar()..ignore();
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<PerfilDaPessoa>(
    future: _perfil,
    builder: (context, resultado) {
      if (resultado.connectionState != ConnectionState.done) {
        return const Text('Carregando perfil…', style: Tipos.apoio);
      }
      if (resultado.error case final erro?) {
        return Falha(erro: erro, tentarDeNovo: _tentarDeNovo);
      }
      return _Corpo(perfil: resultado.requireData, cargos: widget.membro.cargos);
    },
  );
}

class _Corpo extends StatelessWidget {
  const _Corpo({required this.perfil, required this.cargos});

  final PerfilDaPessoa perfil;
  final List<String> cargos;

  @override
  Widget build(BuildContext context) {
    final vinculos = _vinculos(perfil);
    final recado = _recado(perfil);
    final bio = perfil.bio;
    final desde = _desde(perfil.criadoEm);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AvatarDeInicial(nome: perfil.nome, grande: true),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        Row(
          children: [
            Flexible(
              child: Text(perfil.nome, style: Tipos.tituloDoDialogo, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(width: Espacos.rodapeDoDialogo),
            SinalDePresenca(presenca: _presenca(perfil.estado)),
          ],
        ),
        const SizedBox(height: Espacos.respiroDoMenu),
        Text(['@${perfil.usuario}', ?perfil.pronomes].join(' · '), style: Tipos.apoio),
        if (vinculos != null) ...[
          const SizedBox(height: Espacos.respiroDoMenu),
          Text(vinculos, style: Tipos.apoio),
        ],
        const SizedBox(height: Espacos.respiroDoDialogo),
        if (recado != null) ...[
          Text(recado, style: Tipos.rotulo),
          const SizedBox(height: Espacos.rodapeDoDialogo),
        ],
        if (bio != null) ...[
          SizedBox(
            width: double.infinity,
            child: Cartao(
              child: Text(bio, style: Tipos.rotulo, maxLines: _linhasDaBio, overflow: TextOverflow.ellipsis),
            ),
          ),
          const SizedBox(height: Espacos.rodapeDoDialogo),
        ],
        if (cargos.isNotEmpty) ...[
          const Text('Cargos', style: Tipos.apoio),
          const SizedBox(height: Espacos.respiroDoMenu),
          Wrap(
            spacing: Espacos.rodapeDoDialogo,
            runSpacing: Espacos.rodapeDoDialogo,
            children: [for (final cargo in cargos) Etiqueta(texto: cargo)],
          ),
          const SizedBox(height: Espacos.rodapeDoDialogo),
        ],
        if (desde != null) Text('nas estrelas desde $desde', style: Tipos.apoio),
      ],
    );
  }
}
