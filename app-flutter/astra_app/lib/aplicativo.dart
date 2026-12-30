import 'dart:async';

import 'package:astra_app/ao_vivo.dart';
import 'package:astra_app/api_de_anexos.dart';
import 'package:astra_app/api_de_sussurros.dart';
import 'package:astra_app/api_do_seletor.dart';
import 'package:astra_app/edicao_do_perfil.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/preferencias.dart';
import 'package:astra_app/src/rust/api/constelacoes.dart' as nucleo;
import 'package:astra_app/src/rust/api/constelacoes.dart' show Constelacao;
import 'package:astra_app/src/rust/api/conta.dart' as nucleo;
import 'package:astra_app/src/rust/api/conta.dart' show DadosDaConta;
import 'package:astra_app/src/rust/api/inicio.dart' as nucleo;
import 'package:astra_app/src/rust/api/membros.dart' as nucleo;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros;
import 'package:astra_app/src/rust/api/mensagens.dart' as nucleo;
import 'package:astra_app/src/rust/api/mensagens.dart' show Mensagem, PaginaDeMensagens;
import 'package:astra_app/src/rust/api/perfil.dart' as nucleo;
import 'package:astra_app/src/rust/api/perfil.dart' show PerfilDaPessoa;
import 'package:astra_app/src/rust/api/preferencias.dart' as nucleo;
import 'package:astra_app/src/rust/api/preferencias.dart' show PlanoDeFundo, Preferencias;
import 'package:astra_app/src/rust/api/sessao.dart' as nucleo;
import 'package:astra_app/src/rust/api/sessao.dart' show Usuario;
import 'package:astra_app/src/rust/api/tema_da_conta.dart' as nucleo;
import 'package:astra_app/tela_de_entrada.dart';
import 'package:astra_app/tela_inicial.dart';
import 'package:astra_app/voz.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

sealed class Acesso {
  const Acesso();
}

final class Restaurando extends Acesso {
  const Restaurando();
}

final class Fora extends Acesso {
  const Fora();
}

final class Dentro extends Acesso {
  const Dentro(this.usuario);

  final Usuario usuario;
}

class Aplicativo extends StatefulWidget {
  const Aplicativo({
    super.key,
    this.restaurar = nucleo.restaurar,
    this.entrar = nucleo.entrar,
    this.sair = nucleo.sair,
    this.usuarioAtual = nucleo.usuarioAtual,
    this.sessaoEncerrada = nucleo.sessaoEncerrada,
    this.listarConstelacoes = nucleo.listarConstelacoes,
    this.listarMembros = nucleo.listarMembros,
    this.obterPerfil = nucleo.obterPerfil,
    this.aplicarPresenca = nucleo.aplicarPresenca,
    this.listarMensagens = nucleo.listarMensagens,
    this.enviarMensagem = nucleo.enviarMensagem,
    this.editarMensagem = nucleo.editarMensagem,
    this.apagarMensagem = nucleo.apagarMensagem,
    this.aoVivo = const AoVivo(),
    this.voz = const Voz(),
    this.sussurros = const ApiDeSussurros(),
    this.anexos = const ApiDeAnexos(),
    this.seletor = const ApiDoSeletor(),
    this.obterConta = nucleo.obterConta,
    this.edicaoDoPerfil = const EdicaoDoPerfil(),
    this.versao = nucleo.versaoDoAplicativo,
    this.carregarPreferencias = nucleo.carregarPreferencias,
    this.definirPreferencias = nucleo.definirPreferencias,
    this.adotarTemaDaConta = nucleo.adotarTemaDaConta,
    this.enviarTemaParaAConta = nucleo.enviarTemaParaAConta,
  });

  final Future<Usuario?> Function() restaurar;
  final Future<void> Function({required String email, required String senha}) entrar;
  final Future<void> Function() sair;
  final Usuario? Function() usuarioAtual;
  final Stream<void> Function() sessaoEncerrada;
  final Future<List<Constelacao>> Function() listarConstelacoes;
  final Future<List<GrupoDeMembros>> Function({required String constelacao}) listarMembros;
  final Future<PerfilDaPessoa> Function({required String pessoa}) obterPerfil;
  final AplicarPresenca aplicarPresenca;
  final Future<PaginaDeMensagens> Function({required String canal, String? antes}) listarMensagens;
  final Future<Mensagem> Function({required String canal, required String conteudo, String? respondeA}) enviarMensagem;
  final Future<String> Function({required String canal, required String mensagem, required String conteudo})
  editarMensagem;
  final Future<void> Function({required String canal, required String mensagem}) apagarMensagem;
  final AoVivo aoVivo;
  final Voz voz;
  final ApiDeSussurros sussurros;
  final ApiDeAnexos anexos;
  final ApiDoSeletor seletor;
  final Future<DadosDaConta> Function() obterConta;
  final EdicaoDoPerfil edicaoDoPerfil;
  final String Function() versao;
  final Preferencias Function() carregarPreferencias;
  final Future<void> Function({required Preferencias novas}) definirPreferencias;
  final Future<bool> Function() adotarTemaDaConta;
  final Future<void> Function({required String destaque, required String fundo}) enviarTemaParaAConta;

  @override
  State<Aplicativo> createState() => _AplicativoState();
}

class _AplicativoState extends State<Aplicativo> {
  static const _chaveDoConteudo = ValueKey<String>('conteudo');

  final _acesso = ValueNotifier<Acesso>(const Restaurando());
  late final ValueNotifier<Preferencias> _preferencias;
  late final StreamSubscription<void> _encerramentos;
  var _gravacoes = Future<void>.value();
  var _envios = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _preferencias = ValueNotifier(widget.carregarPreferencias());
    _encerramentos = widget.sessaoEncerrada().listen((_) => _sincronizar());
    _restaurar();
  }

  @override
  void dispose() {
    unawaited(_encerramentos.cancel());
    _acesso.dispose();
    _preferencias.dispose();
    super.dispose();
  }

  Future<void> _restaurar() async {
    await widget.restaurar();
    _sincronizar();
  }

  Future<void> _entrar({required String email, required String senha}) async {
    await widget.entrar(email: email, senha: senha);
    _sincronizar();
  }

  Future<void> _sair() async {
    await widget.sair();
    _sincronizar();
  }

  void _mudarPreferencias(Preferencias novas) {
    final antigas = _preferencias.value;
    _preferencias.value = novas;
    if (novas.destaque != antigas.destaque || novas.fundo != antigas.fundo) _enviarTema(novas);
    _gravacoes = _gravacoes.then((_) async {
      try {
        await widget.definirPreferencias(novas: novas);
      } on Object {
        if (mounted) _preferencias.value = widget.carregarPreferencias();
      }
    });
  }

  void _enviarTema(Preferencias novas) {
    if (_acesso.value is! Dentro) return;
    _envios = _envios.then((_) async {
      try {
        await widget.enviarTemaParaAConta(destaque: novas.destaque, fundo: novas.fundo);
      } on Object {
        return;
      }
    });
  }

  Future<void> _adotarTema() async {
    try {
      if (await widget.adotarTemaDaConta() && mounted) _preferencias.value = widget.carregarPreferencias();
    } on Object {
      return;
    }
  }

  void _sincronizar() {
    if (!mounted) return;
    final antes = _acesso.value;
    _acesso.value = switch (widget.usuarioAtual()) {
      final usuario? => Dentro(usuario),
      null => const Fora(),
    };
    if (antes is! Dentro && _acesso.value is Dentro) unawaited(_adotarTema());
  }

  @override
  Widget build(BuildContext context) => WidgetsApp(
    onGenerateTitle: (context) => Textos.of(context).aplicativoTitulo,
    localizationsDelegates: Textos.localizationsDelegates,
    supportedLocales: Textos.supportedLocales,
    color: Tema.fabrica.vazio,
    textStyle: Tema.fabrica.corpo,
    builder: (context, _) => ValueListenableBuilder<Preferencias>(
      valueListenable: _preferencias,
      builder: (context, preferencias, filho) {
        final tema = Tema.derivar(
          destaque: preferencias.destaque,
          fundo: preferencias.fundo,
          altoContraste: preferencias.altoContraste,
        );
        final estrelas = preferencias.planoDeFundo == PlanoDeFundo.estrelas;
        return PreferenciasDoAplicativo(
          preferencias: preferencias,
          child: TemaDoAstra(
            tema: tema,
            child: ColoredBox(
              color: tema.vazio,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations: MediaQuery.disableAnimationsOf(context) || preferencias.reduzirMovimento,
                ),
                child: FundoDaJanela(
                  desenhado: estrelas,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (estrelas) CampoDeEstrelas(cor: tema.accent),
                      KeyedSubtree(key: _chaveDoConteudo, child: filho!),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: ValueListenableBuilder<Acesso>(
        valueListenable: _acesso,
        builder: (context, acesso, _) => switch (acesso) {
          Restaurando() => Center(child: Text(Textos.of(context).aplicativoConectando, style: context.tema.apoio)),
          Fora() => TelaDeEntrada(entrar: _entrar),
          Dentro(:final usuario) => TelaInicial(
            usuario: usuario,
            sair: _sair,
            listarConstelacoes: widget.listarConstelacoes,
            listarMembros: widget.listarMembros,
            obterPerfil: widget.obterPerfil,
            aplicarPresenca: widget.aplicarPresenca,
            listarMensagens: widget.listarMensagens,
            enviarMensagem: widget.enviarMensagem,
            editarMensagem: widget.editarMensagem,
            apagarMensagem: widget.apagarMensagem,
            aoVivo: widget.aoVivo,
            voz: widget.voz,
            sussurros: widget.sussurros,
            obterConta: widget.obterConta,
            edicaoDoPerfil: widget.edicaoDoPerfil,
            aoSalvarPerfil: _sincronizar,
            versao: widget.versao,
            preferencias: _preferencias,
            aoMudarPreferencias: _mudarPreferencias,
            anexos: widget.anexos,
            seletor: widget.seletor,
          ),
        },
      ),
    ),
  );
}
