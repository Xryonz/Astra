import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/membros.dart' show Membro;
import 'package:astra_app/src/rust/api/perfil.dart' show EstadoDePresenca, PerfilDaPessoa;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _linhasDaBio = 3;

Presenca _presenca(EstadoDePresenca estado) => switch (estado) {
  EstadoDePresenca.online => Presenca.online,
  EstadoDePresenca.ausente => Presenca.ausente,
  EstadoDePresenca.naoPerturbe => Presenca.naoPerturbe,
  EstadoDePresenca.offline => Presenca.offline,
};

String _rotuloDaPresenca(Textos textos, EstadoDePresenca estado) => switch (estado) {
  EstadoDePresenca.online => textos.presencaOnline,
  EstadoDePresenca.ausente => textos.presencaAusente,
  EstadoDePresenca.naoPerturbe => textos.presencaNaoPerturbe,
  EstadoDePresenca.offline => textos.presencaOffline,
};

String? _desde(Textos textos, String criadoEm) {
  final data = DateTime.tryParse(criadoEm)?.toLocal();
  return data == null ? null : textos.perfilDesde(data);
}

String? _vinculos(Textos textos, PerfilDaPessoa perfil) {
  final amigos = perfil.amigosEmComum;
  final constelacoes = perfil.constelacoesEmComum;
  final partes = [
    if (amigos > 0) textos.perfilAmigosEmComum(amigos),
    if (constelacoes > 0) textos.perfilConstelacoesEmComum(constelacoes),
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
        return Text(Textos.of(context).perfilCarregando, style: Tipos.apoio);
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
    final textos = Textos.of(context);
    final vinculos = _vinculos(textos, perfil);
    final recado = _recado(perfil);
    final bio = perfil.bio;
    final desde = _desde(textos, perfil.criadoEm);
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
            SinalDePresenca(presenca: _presenca(perfil.estado), rotulo: _rotuloDaPresenca(textos, perfil.estado)),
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
          Text(textos.perfilCargos, style: Tipos.apoio),
          const SizedBox(height: Espacos.respiroDoMenu),
          Wrap(
            spacing: Espacos.rodapeDoDialogo,
            runSpacing: Espacos.rodapeDoDialogo,
            children: [for (final cargo in cargos) Etiqueta(texto: cargo)],
          ),
          const SizedBox(height: Espacos.rodapeDoDialogo),
        ],
        if (desde != null) Text(desde, style: Tipos.apoio),
      ],
    );
  }
}
