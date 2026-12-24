import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:astra_app/conversa.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/preferencias.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart';
import 'package:astra_app/src/rust/api/mensagens.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

const _saida = String.fromEnvironment('BANCADA_SAIDA');
const _tamanhos = [50, 500, 3000];
const _autores = ['Ana', 'Bruno', 'Carla', 'Davi', 'Eva', 'Fábio', 'Gil', 'Helena'];
const _trechos = [
  'ok',
  'Combinado, amanhã eu vejo isso.',
  'Subi a versão nova do cliente e a lista de canais ficou mais rápida, mas o menu de contexto ainda demora a abrir.',
  'Reunião de alinhamento às 15h.\nPauta: voz, perfil, fixadas.\nQuem não puder, avisa aqui.',
  'Li o relatório inteiro. O ponto que mais me preocupa é o tempo de resposta quando o histórico passa de mil mensagens, '
      'porque a pessoa rola, a lista constrói, e qualquer engasgo vira percepção de aplicativo pesado.',
];

class _Cena {
  _Cena(this.total) : aoVivo = StreamController<MensagemAoVivo>.broadcast(), historico = _gerar(total);

  final int total;
  final StreamController<MensagemAoVivo> aoVivo;
  final List<Mensagem> historico;
}

List<Mensagem> _gerar(int total) {
  final acaso = math.Random(42);
  final inicio = DateTime.utc(2026, 12, 1, 9);
  return [
    for (var i = 0; i < total; i++) _mensagem('m$i', inicio.add(Duration(minutes: i * 7)), acaso, i),
  ];
}

Mensagem _mensagem(String id, DateTime quando, math.Random acaso, int indice) {
  final autor = _autores[acaso.nextInt(_autores.length)];
  return Mensagem(
    id: id,
    autor: autor,
    autorId: autor,
    conteudo: _trechos[acaso.nextInt(_trechos.length)],
    criadaEm: quando.toIso8601String(),
    editada: acaso.nextInt(30) == 0,
    fixada: false,
    respondeA: indice > 8 && acaso.nextInt(8) == 0
        ? Referencia(
            id: 'm${indice - 5}',
            autor: _autores[0],
            resumo: 'Combinado, amanhã eu vejo isso.',
            anexoDoOriginal: null,
          )
        : null,
    anexos: const [],
  );
}

class _Raiz extends StatelessWidget {
  const _Raiz(this.cena);

  final ValueNotifier<_Cena> cena;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: Tema.fabrica.vazio,
    textStyle: Tema.fabrica.corpo,
    localizationsDelegates: Textos.localizationsDelegates,
    supportedLocales: Textos.supportedLocales,
    builder: (context, _) => PreferenciasDoAplicativo(
      preferencias: preferenciasPadrao,
      child: TemaDoAstra(
        tema: Tema.fabrica,
        child: ColoredBox(
          color: Tema.fabrica.vazio,
          child: Overlay.wrap(
            child: ValueListenableBuilder<_Cena>(
              valueListenable: cena,
              builder: (context, atual, _) => ColunaDaConversa(
                key: ValueKey(atual),
                canal: 'c1',
                nome: 'geral',
                mensagens: Future.value(PaginaDeMensagens(mensagens: atual.historico)),
                anteriores: (cursor) async => const PaginaDeMensagens(mensagens: []),
                aoVivo: atual.aoVivo.stream,
                tentarDeNovo: () {},
                enviar: (texto, respondeA) async => throw StateError('enviou "$texto"'),
                meuId: 'Ana',
                apagar: (mensagem) async {},
                rascunho: '',
                guardarRascunho: (_) {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

ScrollPosition? _posicaoDaLista() {
  ScrollPosition? maior;
  void visitar(Element elemento) {
    if (elemento.widget case Scrollable() when elemento is StatefulElement) {
      final posicao = (elemento.state as ScrollableState).position;
      if (posicao.axis == Axis.vertical && posicao.hasContentDimensions) {
        if (maior == null || posicao.maxScrollExtent > maior!.maxScrollExtent) maior = posicao;
      }
    }
    elemento.visitChildren(visitar);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visitar);
  return maior;
}

Future<void> _quadros(int quantidade) async {
  for (var i = 0; i < quantidade; i++) {
    SchedulerBinding.instance.scheduleFrame();
    await SchedulerBinding.instance.endOfFrame;
  }
}

Future<void> _esperar(Duration tempo) => Future<void>.delayed(tempo);

Future<double> _rolar({required double pxPorSegundo, required Duration duracao}) async {
  final vista = WidgetsBinding.instance.platformDispatcher.views.first;
  final onde = Offset(
    vista.physicalSize.width / vista.devicePixelRatio / 2,
    vista.physicalSize.height / vista.devicePixelRatio / 2,
  );
  final antes = _posicaoDaLista()?.pixels ?? 0;
  final relogio = Stopwatch()..start();
  var anterior = Duration.zero;
  while (relogio.elapsed < duracao) {
    final agora = relogio.elapsed;
    final passo = pxPorSegundo * (agora - anterior).inMicroseconds / Duration.microsecondsPerSecond;
    anterior = agora;
    GestureBinding.instance.handlePointerEvent(
      PointerScrollEvent(
        timeStamp: Duration(microseconds: developer.Timeline.now),
        kind: PointerDeviceKind.mouse,
        device: 1,
        position: onde,
        scrollDelta: Offset(0, passo),
      ),
    );
    await _quadros(1);
  }
  return ((_posicaoDaLista()?.pixels ?? 0) - antes).abs();
}

class _FaseDeRolagem {
  const _FaseDeRolagem(this.nome, this.pxPorSegundo, this.duracao);

  final String nome;
  final double pxPorSegundo;
  final Duration duracao;
}

const _fasesDeRolagem = [
  _FaseDeRolagem('subindo_rapido', -2400, Duration(seconds: 20)),
  _FaseDeRolagem('descendo_rapido', 2400, Duration(seconds: 10)),
  _FaseDeRolagem('subindo_devagar', -600, Duration(seconds: 10)),
];

class _Janela {
  _Janela(this.nome) : inicio = developer.Timeline.now;

  final String nome;
  final int inicio;
}

List<double> _ms(Iterable<ui.FrameTiming> quadros, Duration Function(ui.FrameTiming) campo) =>
    [for (final quadro in quadros) campo(quadro).inMicroseconds / 1000]..sort();

double _p(List<double> ordenados, double fracao) =>
    ordenados.isEmpty ? double.nan : ordenados[((ordenados.length - 1) * fracao).round()];

List<double> _intervalos(List<ui.FrameTiming> quadros) {
  final inicios = [for (final quadro in quadros) quadro.timestampInMicroseconds(ui.FramePhase.vsyncStart)]..sort();
  return [for (var i = 1; i < inicios.length; i++) (inicios[i] - inicios[i - 1]) / 1000]..sort();
}

String _resumo(
  int total,
  _Janela janela,
  List<ui.FrameTiming> todos,
  int fim,
  double deslocamento, {
  bool continuo = false,
}) {
  final quadros = [
    for (final quadro in todos)
      if (quadro.timestampInMicroseconds(ui.FramePhase.buildStart) >= janela.inicio &&
          quadro.timestampInMicroseconds(ui.FramePhase.buildStart) <= fim)
        quadro,
  ];
  final construcao = _ms(quadros, (quadro) => quadro.buildDuration);
  final rasterizacao = _ms(quadros, (quadro) => quadro.rasterDuration);
  final totais = _ms(quadros, (quadro) => quadro.totalSpan);
  String f(double valor) => valor.toStringAsFixed(2);
  final intervalos = continuo ? _intervalos(quadros) : const <double>[];
  final ritmo = continuo
      ? ' intervalos>25ms=${intervalos.where((valor) => valor > 25).length} maior_intervalo=${f(_p(intervalos, 1))}'
      : '';
  return 'N=$total cena=${janela.nome} quadros=${quadros.length} '
      'build p50=${f(_p(construcao, 0.5))} p90=${f(_p(construcao, 0.9))} p99=${f(_p(construcao, 0.99))} max=${f(_p(construcao, 1))} '
      'raster p50=${f(_p(rasterizacao, 0.5))} p99=${f(_p(rasterizacao, 0.99))} '
      'total p99=${f(_p(totais, 0.99))} '
      'build>8.3ms=${construcao.where((valor) => valor > 8.3).length} build>16.7ms=${construcao.where((valor) => valor > 16.7).length} '
      'deslocamento=${deslocamento.round()}px rss=${(ProcessInfo.currentRss / 1048576).round()}MiB$ritmo';
}

void _gravar(String linha) {
  if (_saida.isEmpty) return;
  File(_saida).writeAsStringSync('$linha\n', mode: FileMode.append);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt');
  final amostras = <ui.FrameTiming>[];
  SchedulerBinding.instance.addTimingsCallback(amostras.addAll);
  final cena = ValueNotifier<_Cena>(_Cena(_tamanhos.first));
  runApp(_Raiz(cena));
  await _esperar(const Duration(seconds: 2));
  for (final total in _tamanhos) {
    final montagem = _Janela('montagem');
    cena.value = _Cena(total);
    await _esperar(const Duration(seconds: 2));
    await _fechar(total, montagem, amostras, 0);

    for (final fase in _fasesDeRolagem) {
      final janela = _Janela(fase.nome);
      final percorrido = await _rolar(pxPorSegundo: fase.pxPorSegundo, duracao: fase.duracao);
      await _fechar(total, janela, amostras, percorrido, continuo: true);
    }

    cena.value = _Cena(total);
    await _esperar(const Duration(seconds: 2));
    final chegada = _Janela('chegada');
    final atual = cena.value;
    for (var i = 0; i < 30; i++) {
      final quando = DateTime.utc(2027, 1, 1).add(Duration(minutes: i));
      atual.aoVivo.add(
        MensagemAoVivo(
          canal: 'c1',
          tipo: TipoDeAviso.nova,
          mensagem: _mensagem('nova$i', quando, math.Random(i), 100 + i),
        ),
      );
      await _esperar(const Duration(milliseconds: 100));
    }
    await _fechar(total, chegada, amostras, 0);
  }
  _gravar('fim');
  exit(0);
}

Future<void> _fechar(
  int total,
  _Janela janela,
  List<ui.FrameTiming> amostras,
  double deslocamento, {
  bool continuo = false,
}) async {
  final fim = developer.Timeline.now;
  await _esperar(const Duration(milliseconds: 1500));
  _gravar(_resumo(total, janela, amostras, fim, deslocamento, continuo: continuo));
}
