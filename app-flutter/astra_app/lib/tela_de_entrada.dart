import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _larguraDoFormulario = 320.0;

String mensagemDoErro(ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.dadosInvalidos => 'O e-mail informado não é válido. Confira e tente de novo.',
  ErroDeAcesso.credenciais => 'E-mail ou senha incorretos. Confira os dados e tente de novo.',
  ErroDeAcesso.muitasTentativas => 'Muitas tentativas seguidas. Aguarde 15 minutos e tente de novo.',
  ErroDeAcesso.semConexao => 'Não foi possível alcançar o servidor. Confira a conexão e tente de novo.',
  ErroDeAcesso.servidor => 'O servidor não respondeu como esperado. Tente de novo em instantes.',
};

class TelaDeEntrada extends StatefulWidget {
  const TelaDeEntrada({super.key, required this.entrar});

  final Future<void> Function({required String email, required String senha}) entrar;

  @override
  State<TelaDeEntrada> createState() => _TelaDeEntradaState();
}

class _TelaDeEntradaState extends State<TelaDeEntrada> {
  final _email = TextEditingController();
  final _senha = TextEditingController();
  var _enviando = false;
  String? _erro;

  bool get _podeEnviar => !_enviando && _email.text.trim().isNotEmpty && _senha.text.isNotEmpty;

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (!_podeEnviar) return;
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await widget.entrar(email: _email.text.trim(), senha: _senha.text);
    } on ErroDeAcesso catch (erro) {
      if (mounted) setState(() => _erro = mensagemDoErro(erro));
    } on Exception {
      if (mounted) setState(() => _erro = mensagemDoErro(ErroDeAcesso.servidor));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: _larguraDoFormulario,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Campo(
            rotulo: 'E-mail',
            controle: _email,
            autofoco: true,
            aoMudar: (_) => setState(() {}),
            aoEnviar: () => FocusScope.of(context).nextFocus(),
          ),
          const SizedBox(height: Espacos.respiroDoDialogo),
          Campo(rotulo: 'Senha', controle: _senha, senha: true, aoMudar: (_) => setState(() {}), aoEnviar: _enviar),
          if (_erro case final erro?) ...[
            const SizedBox(height: Espacos.rodapeDoDialogo),
            Semantics(
              liveRegion: true,
              child: Text(erro, style: Tipos.rotulo.copyWith(color: Cores.danger)),
            ),
          ],
          const SizedBox(height: Espacos.respiroDoDialogo),
          Botao(texto: _enviando ? 'Entrando…' : 'Entrar', aoToque: _podeEnviar ? _enviar : null),
        ],
      ),
    ),
  );
}
