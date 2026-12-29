import 'package:flutter/widgets.dart';

class PrimeiroQuadro extends StatefulWidget {
  const PrimeiroQuadro({
    super.key,
    required this.fonte,
    required this.ajuste,
    required this.falha,
    this.carregando = const SizedBox.shrink(),
    this.alinhamento = Alignment.center,
  });

  final ImageProvider fonte;
  final BoxFit ajuste;
  final Alignment alinhamento;
  final Widget falha;
  final Widget carregando;

  @override
  State<PrimeiroQuadro> createState() => _PrimeiroQuadroState();
}

class _PrimeiroQuadroState extends State<PrimeiroQuadro> {
  ImageStream? _fluxo;
  ImageInfo? _quadro;
  var _falhou = false;
  var _ouvindo = false;
  late final _ouvinte = ImageStreamListener(
    _receber,
    onError: (_, _) {
      if (mounted) setState(() => _falhou = true);
    },
  );

  void _parar() {
    if (!_ouvindo) return;
    _ouvindo = false;
    _fluxo?.removeListener(_ouvinte);
  }

  void _receber(ImageInfo informacao, bool _) {
    final copia = informacao.clone();
    _parar();
    if (!mounted) {
      copia.dispose();
      return;
    }
    setState(() {
      _quadro?.dispose();
      _quadro = copia;
    });
  }

  void _resolver() {
    _parar();
    _quadro?.dispose();
    _quadro = null;
    _falhou = false;
    final fluxo = widget.fonte.resolve(createLocalImageConfiguration(context));
    _fluxo = fluxo;
    _ouvindo = true;
    fluxo.addListener(_ouvinte);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_fluxo == null) _resolver();
  }

  @override
  void didUpdateWidget(PrimeiroQuadro antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.fonte != widget.fonte) _resolver();
  }

  @override
  void dispose() {
    _parar();
    _quadro?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_falhou) return widget.falha;
    final quadro = _quadro;
    if (quadro == null) return widget.carregando;
    return RawImage(image: quadro.image, scale: quadro.scale, fit: widget.ajuste, alignment: widget.alinhamento);
  }
}
