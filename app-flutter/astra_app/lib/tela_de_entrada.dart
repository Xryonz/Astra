import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/sessao.dart' show ErroDeAcesso;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

const _larguraDoFormulario = 320.0;

String mensagemDoErro(Textos textos, ErroDeAcesso erro) => switch (erro) {
  ErroDeAcesso.dadosInvalidos => textos.entradaErroDadosInvalidos,
  ErroDeAcesso.credenciais => textos.entradaErroCredenciais,
  ErroDeAcesso.muitasTentativas => textos.entradaErroMuitasTentativas,
  ErroDeAcesso.semConexao => textos.entradaErroSemConexao,
  ErroDeAcesso.servidor => textos.entradaErroServidor,
  ErroDeAcesso.recusado => textos.sussurrosRecusado,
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
  ErroDeAcesso? _erro;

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
      if (mounted) setState(() => _erro = erro);
    } on Exception {
      if (mounted) setState(() => _erro = ErroDeAcesso.servidor);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Center(
      child: SizedBox(
        width: _larguraDoFormulario,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Campo(
              rotulo: textos.entradaEmail,
              controle: _email,
              autofoco: true,
              aoMudar: (_) => setState(() {}),
              aoEnviar: () => FocusScope.of(context).nextFocus(),
            ),
            const SizedBox(height: Espacos.respiroDoDialogo),
            Campo(
              rotulo: textos.entradaSenha,
              controle: _senha,
              senha: true,
              aoMudar: (_) => setState(() {}),
              aoEnviar: _enviar,
            ),
            if (_erro case final erro?) ...[
              const SizedBox(height: Espacos.rodapeDoDialogo),
              Semantics(
                liveRegion: true,
                child: Text(mensagemDoErro(textos, erro), style: context.tema.rotulo.copyWith(color: Cores.danger)),
              ),
            ],
            const SizedBox(height: Espacos.respiroDoDialogo),
            Botao(
              texto: _enviando ? textos.entradaEntrando : textos.entradaEntrar,
              aoToque: _podeEnviar ? _enviar : null,
            ),
          ],
        ),
      ),
    );
  }
}
