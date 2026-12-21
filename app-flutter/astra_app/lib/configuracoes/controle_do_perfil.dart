import 'package:astra_app/edicao_do_perfil.dart';
import 'package:astra_app/src/rust/api/edicao_do_perfil.dart' show PerfilEditavel;
import 'package:flutter/widgets.dart';

const limiteDoNome = 64;
const limiteDosPronomes = 32;
const limiteDoSobreMim = 300;

enum FaseDoPerfil { carregando, pronto, falhouAoCarregar }

PerfilEditavel _aparado(PerfilEditavel perfil) =>
    PerfilEditavel(nome: perfil.nome.trim(), pronomes: perfil.pronomes.trim(), sobreMim: perfil.sobreMim.trim());

class ControleDoPerfil extends ChangeNotifier {
  ControleDoPerfil({required this.edicao, required this.aoSalvar}) {
    for (final campo in [nome, pronomes, sobreMim]) {
      campo.addListener(_aoEditar);
    }
    carregar();
  }

  final EdicaoDoPerfil edicao;
  final VoidCallback aoSalvar;
  final nome = TextEditingController();
  final pronomes = TextEditingController();
  final sobreMim = TextEditingController();

  var fase = FaseDoPerfil.carregando;
  Object? erroAoCarregar;
  Object? erroAoSalvar;
  var salvando = false;
  var recemSalvo = false;
  PerfilEditavel? _salvo;
  var _encerrado = false;

  PerfilEditavel get _rascunho => PerfilEditavel(nome: nome.text, pronomes: pronomes.text, sobreMim: sobreMim.text);

  bool get alterado => _salvo != null && _aparado(_rascunho) != _salvo;

  bool get valido =>
      nome.text.trim().isNotEmpty &&
      nome.text.trim().length <= limiteDoNome &&
      pronomes.text.trim().length <= limiteDosPronomes &&
      sobreMim.text.trim().length <= limiteDoSobreMim;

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
  }

  Future<void> carregar() async {
    fase = FaseDoPerfil.carregando;
    erroAoCarregar = null;
    notifyListeners();
    try {
      final perfil = _aparado(await edicao.obter());
      if (_encerrado) return;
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

  void descartar() {
    final salvo = _salvo;
    if (salvo == null || salvando) return;
    _mostrar(salvo);
  }

  @override
  void dispose() {
    _encerrado = true;
    nome.dispose();
    pronomes.dispose();
    sobreMim.dispose();
    super.dispose();
  }
}
