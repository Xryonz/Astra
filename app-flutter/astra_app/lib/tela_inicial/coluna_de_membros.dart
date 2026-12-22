import 'dart:async';

import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/perfil.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show PresencaAoVivo, TipoDePresenca;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros, Membro;
import 'package:astra_app/src/rust/api/perfil.dart' show PerfilDaPessoa;
import 'package:astra_app/src/rust/api/perfil_ao_vivo.dart' show PerfilAoVivo;
import 'package:astra_app/tela_inicial/coluna.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

typedef AplicarPresenca = List<GrupoDeMembros> Function({
  required List<GrupoDeMembros> grupos,
  required String pessoa,
  required bool online,
});

typedef AplicarPerfilNosMembros = List<GrupoDeMembros> Function({
  required List<GrupoDeMembros> grupos,
  required PerfilAoVivo perfil,
});

class ColunaDeMembros extends StatefulWidget {
  const ColunaDeMembros({
    super.key,
    required this.carregar,
    required this.carregarPerfil,
    required this.presencas,
    required this.aplicarPresenca,
    required this.perfis,
    required this.aplicarPerfil,
    required this.meuId,
    required this.aoSussurrar,
  });

  final Future<List<GrupoDeMembros>> Function() carregar;
  final Future<PerfilDaPessoa> Function(String pessoa) carregarPerfil;
  final Stream<PresencaAoVivo> presencas;
  final AplicarPresenca aplicarPresenca;
  final Stream<PerfilAoVivo> perfis;
  final AplicarPerfilNosMembros aplicarPerfil;
  final String meuId;
  final Future<void> Function(String pessoa) aoSussurrar;

  @override
  State<ColunaDeMembros> createState() => _ColunaDeMembrosState();
}

class _ColunaDeMembrosState extends State<ColunaDeMembros> {
  List<GrupoDeMembros>? _grupos;
  Object? _erro;
  var _leitura = 0;
  var _lendo = false;
  final _chegadas = <PresencaAoVivo>[];
  final _perfisChegados = <PerfilAoVivo>[];
  late final StreamSubscription<PresencaAoVivo> _assinatura;
  late final StreamSubscription<PerfilAoVivo> _assinaturaDosPerfis;
  Membro? _aberto;
  String? _voltouDe;

  @override
  void initState() {
    super.initState();
    _assinatura = widget.presencas.listen(_aoAviso);
    _assinaturaDosPerfis = widget.perfis.listen(_aoPerfil);
    _ler();
  }

  @override
  void dispose() {
    unawaited(_assinatura.cancel());
    unawaited(_assinaturaDosPerfis.cancel());
    super.dispose();
  }

  void _abrir(Membro membro) {
    setState(() => _aberto = membro);
  }

  void _fechar() {
    setState(() {
      _voltouDe = _aberto?.id;
      _aberto = null;
    });
  }

  KeyEventResult _aoTeclar(FocusNode no, KeyEvent evento) {
    if (evento is! KeyDownEvent || evento.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    _fechar();
    return KeyEventResult.handled;
  }

  List<GrupoDeMembros> _aplicar(List<GrupoDeMembros> grupos, PresencaAoVivo aviso) =>
      widget.aplicarPresenca(grupos: grupos, pessoa: aviso.pessoa, online: aviso.online);

  List<GrupoDeMembros> _aplicarPerfil(List<GrupoDeMembros> grupos, PerfilAoVivo perfil) =>
      widget.aplicarPerfil(grupos: grupos, perfil: perfil);

  void _ler() {
    final leitura = ++_leitura;
    _lendo = true;
    _erro = null;
    _chegadas.clear();
    _perfisChegados.clear();
    unawaited(
      widget.carregar().then(
        (grupos) {
          if (!mounted || leitura != _leitura) return;
          setState(() {
            _grupos = _perfisChegados.fold<List<GrupoDeMembros>>(
              _chegadas.fold<List<GrupoDeMembros>>(grupos, _aplicar),
              _aplicarPerfil,
            );
            _lendo = false;
          });
        },
        onError: (Object erro) {
          if (!mounted || leitura != _leitura) return;
          setState(() {
            _erro = _grupos == null ? erro : null;
            _lendo = false;
          });
        },
      ),
    );
  }

  void _aoAviso(PresencaAoVivo aviso) {
    switch (aviso.tipo) {
      case TipoDePresenca.reconectou:
        setState(_ler);
      case TipoDePresenca.mudou:
        if (_lendo) _chegadas.add(aviso);
        final grupos = _grupos;
        if (grupos != null) setState(() => _grupos = _aplicar(grupos, aviso));
    }
  }

  void _aoPerfil(PerfilAoVivo perfil) {
    if (_lendo) _perfisChegados.add(perfil);
    final grupos = _grupos;
    if (grupos != null) setState(() => _grupos = _aplicarPerfil(grupos, perfil));
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    if (_erro case final erro?) {
      return Falha(erro: erro, tentarDeNovo: () => setState(_ler));
    }
    final grupos = _grupos;
    if (grupos == null) return Text(textos.membrosCarregando, style: context.tema.apoio);
    if (_aberto case final aberto?) {
      return Focus(
        canRequestFocus: false,
        onKeyEvent: _aoTeclar,
        child: Coluna(
          titulo: textos.membrosTitulo,
          aoVoltar: _fechar,
          filhos: [
            PerfilDoMembro(
              membro: aberto,
              carregar: () => widget.carregarPerfil(aberto.id),
              aoSussurrar: aberto.id == widget.meuId ? null : () => widget.aoSussurrar(aberto.id),
            ),
          ],
        ),
      );
    }
    return Coluna(
      titulo: textos.membrosTitulo,
      filhos: [
        for (final (posicao, grupo) in grupos.indexed) ...[
          if (posicao > 0) const SizedBox(height: Espacos.respiroDoDialogo),
          if (grupos.length > 1) ...[
            Text('${grupo.titulo} · ${grupo.membros.length}', style: context.tema.apoio),
            const SizedBox(height: Espacos.respiroDoMenu),
          ],
          for (final (indice, membro) in grupo.membros.indexed) ...[
            if (indice > 0) const SizedBox(height: Espacos.rodapeDoDialogo),
            _LinhaDeMembro(membro, aoAbrir: () => _abrir(membro), autofoco: membro.id == _voltouDe),
          ],
        ],
      ],
    );
  }
}

class _LinhaDeMembro extends StatelessWidget {
  const _LinhaDeMembro(this.membro, {required this.aoAbrir, required this.autofoco});

  final Membro membro;
  final VoidCallback aoAbrir;
  final bool autofoco;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return ItemDeLista(
      compacto: true,
      autofoco: autofoco,
      aoToque: aoAbrir,
      child: Semantics(
        label: membro.online ? textos.membrosRotuloOnline(membro.nome) : textos.membrosRotuloOffline(membro.nome),
        excludeSemantics: true,
        child: Row(
          children: [
            Opacity(
              opacity: membro.online ? 1 : Medidas.opacidadeDoOffline,
              child: AvatarDeInicial(nome: membro.nome, foto: membro.avatar),
            ),
            const SizedBox(width: Espacos.rodapeDoDialogo),
            Expanded(
              child: Text(
                membro.nome,
                style: membro.online ? context.tema.corpo : context.tema.corpo.copyWith(color: context.tema.text3),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
