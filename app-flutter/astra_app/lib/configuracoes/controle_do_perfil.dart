import 'package:astra_app/banner_do_perfil.dart';
import 'package:astra_app/cor_do_perfil.dart';
import 'package:astra_app/edicao_do_perfil.dart';
import 'package:astra_app/foto_do_perfil.dart' show PreviaDaFoto;
import 'package:astra_app/src/rust/api/banner_do_perfil.dart' show BannerDoPerfil;
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show PerfilEditavel;
import 'package:astra_app/src/rust/api/foto_de_perfil.dart' show RecorteNaVista;
import 'package:flutter/widgets.dart';

const limiteDoNome = 64;
const limiteDosPronomes = 32;
const limiteDoSobreMim = 300;
const limiteDoRecado = 100;

enum FaseDoPerfil { carregando, pronto, falhouAoCarregar }

String? _ouNulo(String? texto) {
  final aparado = texto?.trim();
  return aparado == null || aparado.isEmpty ? null : aparado;
}

PerfilEditavel _aparado(PerfilEditavel perfil) => PerfilEditavel(
  nome: perfil.nome.trim(),
  pronomes: perfil.pronomes.trim(),
  sobreMim: perfil.sobreMim.trim(),
  recado: _ouNulo(perfil.recado),
  emojiDoRecado: _ouNulo(perfil.emojiDoRecado),
  cor: hexDoPerfil(perfil.cor) ?? _ouNulo(perfil.cor),
);

class ControleDoPerfil extends ChangeNotifier {
  ControleDoPerfil({required this.edicao, required this.aoSalvar}) {
    for (final campo in [nome, pronomes, sobreMim, recado, cor]) {
      campo.addListener(_aoEditar);
    }
    carregar();
  }

  final EdicaoDoPerfil edicao;
  final VoidCallback aoSalvar;
  final nome = TextEditingController();
  final pronomes = TextEditingController();
  final sobreMim = TextEditingController();
  final recado = TextEditingController();
  final cor = TextEditingController();

  var fase = FaseDoPerfil.carregando;
  Object? erroAoCarregar;
  Object? erroAoSalvar;
  var salvando = false;
  var recemSalvo = false;
  String? avatar;
  String? emojiDoRecado;
  var fotoOcupada = false;
  Object? erroDaFoto;
  BannerDoPerfil? banner;
  var bannerOcupado = false;
  Object? erroDoBanner;
  PerfilEditavel? _salvo;
  var _encerrado = false;

  PerfilEditavel get _rascunho => PerfilEditavel(
    nome: nome.text,
    pronomes: pronomes.text,
    sobreMim: sobreMim.text,
    recado: recado.text,
    emojiDoRecado: emojiDoRecado,
    cor: cor.text,
  );

  bool get alterado => _salvo != null && _aparado(_rascunho) != _salvo;

  bool get valido =>
      nome.text.trim().isNotEmpty &&
      nome.text.trim().length <= limiteDoNome &&
      pronomes.text.trim().length <= limiteDosPronomes &&
      sobreMim.text.trim().length <= limiteDoSobreMim &&
      recado.text.trim().length <= limiteDoRecado &&
      (cor.text.trim().isEmpty || corDoPerfil(cor.text) != null);

  bool get podeSalvar => fase == FaseDoPerfil.pronto && alterado && valido && !salvando;

  void _aoEditar() {
    if (recemSalvo && alterado) recemSalvo = false;
    erroAoSalvar = null;
    notifyListeners();
  }

  void _mostrar(PerfilEditavel perfil) {
    nome.text = perfil.nome;
    pronomes.text = perfil.pronomes;
    sobreMim.text = perfil.sobreMim;
    recado.text = perfil.recado ?? '';
    cor.text = perfil.cor ?? '';
    emojiDoRecado = perfil.emojiDoRecado;
  }

  void escolherEmojiDoRecado(String? emoji) {
    emojiDoRecado = emoji;
    _aoEditar();
  }

  Future<void> carregar() async {
    fase = FaseDoPerfil.carregando;
    erroAoCarregar = null;
    notifyListeners();
    try {
      final lido = await edicao.obter();
      final perfil = _aparado(lido);
      if (_encerrado) return;
      avatar = lido.avatar;
      banner = lido.banner;
      _salvo = perfil;
      _mostrar(perfil);
      fase = FaseDoPerfil.pronto;
    } on Object catch (erro) {
      if (_encerrado) return;
      erroAoCarregar = erro;
      fase = FaseDoPerfil.falhouAoCarregar;
    }
    notifyListeners();
  }

  Future<void> salvar() async {
    final original = _salvo;
    if (original == null || !podeSalvar) return;
    salvando = true;
    erroAoSalvar = null;
    notifyListeners();
    try {
      final guardado = _aparado(await edicao.salvar(original: original, novo: _rascunho));
      if (_encerrado) return;
      _salvo = guardado;
      recemSalvo = !alterado;
      aoSalvar();
    } on Object catch (erro) {
      if (_encerrado) return;
      erroAoSalvar = erro;
    }
    salvando = false;
    notifyListeners();
  }

  Future<void> trocarFoto({
    required String rotuloDoFiltro,
    required Future<RecorteNaVista?> Function(PreviaDaFoto previa) pedirRecorte,
  }) => _mexerNaFoto(() async {
    final foto = edicao.foto;
    final caminho = await foto.escolher(rotuloDoFiltro);
    if (caminho == null) return;
    await foto.conferir(caminho: caminho);
    final previa = await foto.previa(caminho);
    try {
      final vista = await pedirRecorte(previa);
      if (vista == null || _encerrado) return;
      avatar = await foto.enviar(caminho: caminho, vista: vista);
    } finally {
      previa.liberar();
    }
  });

  Future<void> removerFoto() => _mexerNaFoto(() async {
    await edicao.foto.remover();
    avatar = null;
  });

  Future<void> _mexerNaFoto(Future<void> Function() passo) async {
    if (fotoOcupada) return;
    fotoOcupada = true;
    erroDaFoto = null;
    notifyListeners();
    try {
      await passo();
    } on Object catch (erro) {
      if (!_encerrado) erroDaFoto = erro;
    }
    if (_encerrado) return;
    fotoOcupada = false;
    notifyListeners();
  }

  Future<void> trocarBanner({
    required String rotuloDoFiltro,
    required Future<AjusteDoBanner?> Function(PreviaDaFoto previa, AjusteDoBanner inicial) pedirAjuste,
  }) => _mexerNoBanner(() async {
    final foto = edicao.foto;
    final caminho = await foto.escolher(rotuloDoFiltro);
    if (caminho == null) return;
    await foto.conferir(caminho: caminho);
    final previa = await foto.previa(caminho);
    try {
      final ajuste = await pedirAjuste(previa, ajusteQueCobre(previa.tamanho));
      if (ajuste == null || _encerrado) return;
      banner = await edicao.banner.enviar(caminho: caminho, escala: ajuste.escala, posicaoY: ajuste.posicaoY);
    } finally {
      previa.liberar();
    }
  });

  Future<void> ajustarBanner({required Future<AjusteDoBanner?> Function(BannerDoPerfil atual) pedirAjuste}) =>
      _mexerNoBanner(() async {
        final atual = banner;
        if (atual == null) return;
        final ajuste = await pedirAjuste(atual);
        if (ajuste == null || _encerrado) return;
        if (ajuste == (escala: atual.escala, posicaoY: atual.posicaoY)) return;
        banner = await edicao.banner.ajustar(escala: ajuste.escala, posicaoY: ajuste.posicaoY);
      });

  Future<void> removerBanner() => _mexerNoBanner(() async {
    await edicao.banner.remover();
    banner = null;
  });

  Future<void> _mexerNoBanner(Future<void> Function() passo) async {
    if (bannerOcupado) return;
    bannerOcupado = true;
    erroDoBanner = null;
    notifyListeners();
    try {
      await passo();
    } on Object catch (erro) {
      if (!_encerrado) erroDoBanner = erro;
    }
    if (_encerrado) return;
    bannerOcupado = false;
    notifyListeners();
  }

  void descartar() {
    final salvo = _salvo;
    if (salvo == null || salvando) return;
    _mostrar(salvo);
    notifyListeners();
  }

  @override
  void dispose() {
    _encerrado = true;
    nome.dispose();
    pronomes.dispose();
    sobreMim.dispose();
    recado.dispose();
    cor.dispose();
    super.dispose();
  }
}
