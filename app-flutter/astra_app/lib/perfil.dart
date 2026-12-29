import 'package:astra_app/banner_do_perfil.dart' show posicaoCentral, zoomSemAmpliar;
import 'package:astra_app/cor_do_perfil.dart';
import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/membros.dart' show Membro;
import 'package:astra_app/src/rust/api/perfil.dart' show EstadoDePresenca, PerfilDaPessoa;
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_app/tela_de_entrada.dart' show mensagemDoErro;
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
  const PerfilDoMembro({super.key, required this.membro, required this.carregar, this.aoSussurrar});

  final Membro membro;
  final Future<PerfilDaPessoa> Function() carregar;
  final Future<void> Function()? aoSussurrar;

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
        return Text(Textos.of(context).perfilCarregando, style: context.tema.apoio);
      }
      if (resultado.error case final erro?) {
        return Falha(erro: erro, tentarDeNovo: _tentarDeNovo);
      }
      return _Corpo(perfil: resultado.requireData, cargos: widget.membro.cargos, aoSussurrar: widget.aoSussurrar);
    },
  );
}

class _Corpo extends StatelessWidget {
  const _Corpo({required this.perfil, required this.cargos, required this.aoSussurrar});

  final PerfilDaPessoa perfil;
  final List<String> cargos;
  final Future<void> Function()? aoSussurrar;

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
        FaixaDoPerfil(
          cor: corDoPerfil(perfil.cor),
          imagem: perfil.banner?.url,
          escala: perfil.banner?.escala ?? zoomSemAmpliar,
          posicaoY: perfil.banner?.posicaoY ?? posicaoCentral,
          avatar: AvatarDeInicial(nome: perfil.nome, grande: true, foto: perfil.avatar, animada: true),
        ),
        const SizedBox(height: Espacos.rodapeDoDialogo),
        Row(
          children: [
            Flexible(
              child: Text(
                perfil.nome,
                style: context.tema.tituloDoDialogo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: Espacos.rodapeDoDialogo),
            SinalDePresenca(presenca: _presenca(perfil.estado), rotulo: _rotuloDaPresenca(textos, perfil.estado)),
          ],
        ),
        const SizedBox(height: Espacos.respiroDoMenu),
        Text(['@${perfil.usuario}', ?perfil.pronomes].join(' · '), style: context.tema.apoio),
        if (vinculos != null) ...[
          const SizedBox(height: Espacos.respiroDoMenu),
          Text(vinculos, style: context.tema.apoio),
        ],
        const SizedBox(height: Espacos.respiroDoDialogo),
        if (recado != null) ...[
          Text(recado, style: context.tema.rotulo),
          const SizedBox(height: Espacos.rodapeDoDialogo),
        ],
        if (bio != null) ...[
          SizedBox(
            width: double.infinity,
            child: Cartao(
              child: Text(bio, style: context.tema.rotulo, maxLines: _linhasDaBio, overflow: TextOverflow.ellipsis),
            ),
          ),
          const SizedBox(height: Espacos.rodapeDoDialogo),
        ],
        if (cargos.isNotEmpty) ...[
          Text(textos.perfilCargos, style: context.tema.apoio),
          const SizedBox(height: Espacos.respiroDoMenu),
          Wrap(
            spacing: Espacos.rodapeDoDialogo,
            runSpacing: Espacos.rodapeDoDialogo,
            children: [for (final cargo in cargos) Etiqueta(texto: cargo)],
          ),
          const SizedBox(height: Espacos.rodapeDoDialogo),
        ],
        if (desde != null) Text(desde, style: context.tema.apoio),
        if (aoSussurrar case final sussurrar?) ...[
          const SizedBox(height: Espacos.respiroDoDialogo),
          _BotaoDeSussurrar(sussurrar: sussurrar),
        ],
      ],
    );
  }
}

class _BotaoDeSussurrar extends StatefulWidget {
  const _BotaoDeSussurrar({required this.sussurrar});

  final Future<void> Function() sussurrar;

  @override
  State<_BotaoDeSussurrar> createState() => _BotaoDeSussurrarState();
}

class _BotaoDeSussurrarState extends State<_BotaoDeSussurrar> {
  var _abrindo = false;
  String? _erro;

  Future<void> _abrir() async {
    final textos = Textos.of(context);
    setState(() {
      _abrindo = true;
      _erro = null;
    });
    try {
      await widget.sussurrar();
    } catch (erro) {
      if (mounted) {
        setState(() => _erro = mensagemDoErro(textos, erro is ErroDeAcesso ? erro : ErroDeAcesso.servidor));
      }
    } finally {
      if (mounted) setState(() => _abrindo = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Botao(texto: Textos.of(context).perfilSussurrar, aoToque: _abrindo ? null : _abrir),
      if (_erro case final erro?) ...[
        const SizedBox(height: Espacos.rodapeDoDialogo),
        Semantics(
          container: true,
          liveRegion: true,
          child: Text(erro, style: context.tema.rotulo.copyWith(color: Cores.danger)),
        ),
      ],
    ],
  );
}
