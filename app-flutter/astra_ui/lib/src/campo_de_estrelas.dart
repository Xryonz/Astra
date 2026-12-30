import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'tokens.dart';

const _estrelasDeFundo = 70;
const _estrelasCintilantes = 14;
const _meteoros = 3;
const _voltaEmSegundos = 360.0;
const _periodoDaDeriva = 90.0;
const _periodoDaCintilacao = 5.0;
const _periodoDoMeteoro = 24.0;
const _fracaoDoMeteoro = 0.12;
const _periodosDeVagueio = [18.0, 20.0, 24.0, 30.0, 36.0];
const _volta = 2 * pi;
const _microssegundosPorSegundo = 1e6;

class _EstrelaDeFundo {
  const _EstrelaDeFundo(this.x, this.y, this.raio);

  final double x;
  final double y;
  final double raio;
}

class _EstrelaCintilante {
  const _EstrelaCintilante({
    required this.x,
    required this.y,
    required this.raio,
    required this.frequencia,
    required this.fase,
    required this.velocidadeDeVagueio,
    required this.faseDoVagueioX,
    required this.faseDoVagueioY,
  });

  final double x;
  final double y;
  final double raio;
  final double frequencia;
  final double fase;
  final double velocidadeDeVagueio;
  final double faseDoVagueioX;
  final double faseDoVagueioY;
}

class _Meteoro {
  const _Meteoro(this.largada, this.defasagem, this.inclinacao);

  final double largada;
  final double defasagem;
  final double inclinacao;
}

double Function() _sorteio(int semente) {
  var s = semente;
  return () {
    s = (s * 1103515245 + 12345) & 0x7fffffff;
    return s / 0x7fffffff;
  };
}

final List<_EstrelaDeFundo> _fundo = () {
  final sorteio = _sorteio(424242);
  return [
    for (var i = 0; i < _estrelasDeFundo; i++) _EstrelaDeFundo(sorteio(), sorteio(), sorteio() > 0.5 ? 1.4 : 1.0),
  ];
}();

final List<_EstrelaCintilante> _cintilantes = () {
  final sorteio = _sorteio(99883);
  return [
    for (var i = 0; i < _estrelasCintilantes; i++) _cintilante(sorteio),
  ];
}();

_EstrelaCintilante _cintilante(double Function() sorteio) {
  final periodo =
      _periodosDeVagueio[(sorteio() * _periodosDeVagueio.length).floor().clamp(0, _periodosDeVagueio.length - 1)];
  return _EstrelaCintilante(
    x: sorteio(),
    y: sorteio(),
    raio: 1.5 + sorteio(),
    frequencia: (1 + (sorteio() * 3).floor()).toDouble(),
    fase: sorteio() * _volta,
    velocidadeDeVagueio: _volta / periodo,
    faseDoVagueioX: sorteio() * _volta,
    faseDoVagueioY: sorteio() * _volta,
  );
}

final List<_Meteoro> _chuva = () {
  final sorteio = _sorteio(13579);
  return [
    for (var i = 0; i < _meteoros; i++) _Meteoro(0.3 + sorteio() * 0.6, i / _meteoros, -(0.25 + sorteio() * 0.45)),
  ];
}();

class CampoDeEstrelas extends StatefulWidget {
  const CampoDeEstrelas({super.key, required this.cor});

  final Color cor;

  @override
  State<CampoDeEstrelas> createState() => _CampoDeEstrelasState();
}

class _CampoDeEstrelasState extends State<CampoDeEstrelas> with SingleTickerProviderStateMixin {
  final _tempo = ValueNotifier<double>(0);
  late final Ticker _relogio;
  late final AppLifecycleListener _ciclo;
  var _acumulado = 0.0;
  var _ultimoQuadro = Duration.zero;
  var _reduzir = false;
  var _emPrimeiroPlano = true;

  @override
  void initState() {
    super.initState();
    _relogio = createTicker(_aoPassarOTempo);
    _emPrimeiroPlano = switch (WidgetsBinding.instance.lifecycleState) {
      null || AppLifecycleState.resumed => true,
      _ => false,
    };
    _ciclo = AppLifecycleListener(
      onStateChange: (estado) {
        _emPrimeiroPlano = estado == AppLifecycleState.resumed;
        _sincronizar();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduzir = MediaQuery.disableAnimationsOf(context);
    _sincronizar();
  }

  @override
  void dispose() {
    _ciclo.dispose();
    _relogio.dispose();
    _tempo.dispose();
    super.dispose();
  }

  void _aoPassarOTempo(Duration decorrido) {
    if (decorrido - _ultimoQuadro < Duracoes.quadroDasEstrelas) return;
    _ultimoQuadro = decorrido;
    _tempo.value = (_acumulado + decorrido.inMicroseconds / _microssegundosPorSegundo) % _voltaEmSegundos;
  }

  void _sincronizar() {
    if (_reduzir) {
      _parar();
      _acumulado = 0;
      _tempo.value = 0;
      return;
    }
    if (_emPrimeiroPlano && !_relogio.isActive) {
      _ultimoQuadro = Duration.zero;
      _relogio.start();
    } else if (!_emPrimeiroPlano) {
      _parar();
    }
  }

  void _parar() {
    if (!_relogio.isActive) return;
    _relogio.stop();
    _acumulado = _tempo.value;
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _PintorDasEstrelas(tempo: _tempo, cor: widget.cor, comMeteoros: !_reduzir),
        ),
      ),
    ),
  );
}

class _PintorDasEstrelas extends CustomPainter {
  _PintorDasEstrelas({required this.tempo, required this.cor, required this.comMeteoros}) : super(repaint: tempo);

  final ValueNotifier<double> tempo;
  final Color cor;
  final bool comMeteoros;
  final _tinta = Paint();

  @override
  void paint(Canvas canvas, Size area) {
    final t = tempo.value;
    final deriva = t * _volta / _periodoDaDeriva;
    final desvio = Offset(sin(deriva) * Medidas.derivaDasEstrelasX, (cos(deriva) - 1) * Medidas.derivaDasEstrelasY);
    _pintarFundo(canvas, area, desvio);
    _pintarCintilantes(canvas, area, desvio, t);
    if (comMeteoros) _pintarMeteoros(canvas, area, t);
  }

  void _disco(Canvas canvas, Offset centro, double raio, double opacidade) {
    _tinta.color = cor.withValues(alpha: opacidade);
    canvas.drawCircle(centro, raio, _tinta);
  }

  void _pintarFundo(Canvas canvas, Size area, Offset desvio) {
    for (final estrela in _fundo) {
      _disco(
        canvas,
        Offset(estrela.x * area.width, estrela.y * area.height) + desvio,
        estrela.raio,
        Opacidades.estrelaDeFundo,
      );
    }
  }

  void _pintarCintilantes(Canvas canvas, Size area, Offset desvio, double t) {
    final fase = t * _volta / _periodoDaCintilacao;
    for (final estrela in _cintilantes) {
      final brilho =
          Opacidades.piscarMinimo +
          Opacidades.piscarAmplitude * ((sin(fase * estrela.frequencia + estrela.fase) + 1) / 2);
      final vagueio =
          Offset(
            sin(t * estrela.velocidadeDeVagueio + estrela.faseDoVagueioX),
            cos(t * estrela.velocidadeDeVagueio + estrela.faseDoVagueioY) * Medidas.achatamentoDoVagueio,
          ) *
          Medidas.vagueioDasEstrelas;
      final centro = Offset(estrela.x * area.width, estrela.y * area.height) + desvio + vagueio;
      _disco(canvas, centro, estrela.raio * Medidas.halo, brilho * Opacidades.halo);
      _disco(canvas, centro, estrela.raio, brilho);
    }
  }

  void _pintarMeteoros(Canvas canvas, Size area, double t) {
    final instante = (t % _periodoDoMeteoro) / _periodoDoMeteoro;
    for (final meteoro in _chuva) {
      final local = (instante + meteoro.defasagem) % 1;
      if (local >= _fracaoDoMeteoro) continue;
      final p = local / _fracaoDoMeteoro;
      final cabeca = Offset((meteoro.largada + meteoro.inclinacao * p) * area.width, (-0.1 + 1.2 * p) * area.height);
      final cauda =
          cabeca -
          Offset(meteoro.inclinacao * Medidas.caudaDoMeteoro * area.width, Medidas.caudaDoMeteoro * area.height);
      final brilho = sin(p * pi);
      _tinta
        ..color = cor.withValues(alpha: brilho * Opacidades.caudaDoMeteoro)
        ..strokeWidth = Medidas.espessuraDaCauda
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(cauda, cabeca, _tinta);
      _disco(canvas, cabeca, Medidas.cabecaDoMeteoro, brilho);
    }
  }

  @override
  bool shouldRepaint(_PintorDasEstrelas antigo) => antigo.cor != cor || antigo.comMeteoros != comMeteoros;
}
