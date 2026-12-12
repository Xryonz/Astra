import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:astra_lints/src/texto_solto.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(TextoSoltoTest);
  });
}

const _tipos = '''
class Widget {
  const Widget();
}
class Text extends Widget {
  const Text(String dados, {Object? style});
}
class SelectableText extends Widget {
  const SelectableText(String dados);
}
class Botao extends Widget {
  const Botao({String? texto, String? rotuloDeConfirmar, int? largura});
}
class Semantics extends Widget {
  const Semantics({String? label});
}
class Outro extends Widget {
  const Outro({String? nome});
}
void pedir({String? titulo, int? quantidade}) {}
String lerTexto() => 'x';
''';

@reflectiveTest
class TextoSoltoTest extends AnalysisRuleTest {
  @override
  void setUp() {
    rule = TextoSolto();
    super.setUp();
  }

  Future<void> test_texto_em_text_e_acusado() async {
    const fonte = "${_tipos}const x = Text('Entrar');\n";
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf("'Entrar'"), "'Entrar'".length),
    ]);
  }

  Future<void> test_texto_em_selectable_text_e_acusado() async {
    const fonte = "${_tipos}const x = SelectableText('Olá, mundo');\n";
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf("'Olá"), "'Olá, mundo'".length),
    ]);
  }

  Future<void> test_texto_nomeado_em_widget_e_acusado() async {
    const fonte = "${_tipos}const x = Botao(texto: 'Salvar');\n";
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf("'Salvar'"), "'Salvar'".length),
    ]);
  }

  Future<void> test_rotulo_de_qualquer_tipo_e_acusado() async {
    const fonte = "${_tipos}const x = Botao(rotuloDeConfirmar: 'Apagar');\n";
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf("'Apagar'"), "'Apagar'".length),
    ]);
  }

  Future<void> test_label_de_semantica_e_acusado() async {
    const fonte = "${_tipos}const x = Semantics(label: 'Sair da conta');\n";
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf("'Sair"), "'Sair da conta'".length),
    ]);
  }

  Future<void> test_chamada_de_funcao_com_titulo_e_acusada() async {
    const fonte = "${_tipos}void f() => pedir(titulo: 'Apagar mensagem');\n";
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf("'Apagar"), "'Apagar mensagem'".length),
    ]);
  }

  Future<void> test_texto_numa_condicional_e_acusado_nos_dois_ramos() async {
    const fonte =
        "${_tipos}Widget f(bool b) => Text(b ? 'Salvar' : 'Enviar');\n";
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf("b ? 'Salvar'"), "b ? 'Salvar' : 'Enviar'".length),
    ]);
  }

  Future<void> test_interpolacao_com_palavra_e_acusada() async {
    const fonte =
        "${_tipos}Widget f(String n) => Text('Conectado como \$n');\n";
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf("'Conectado"), "'Conectado como \$n'".length),
    ]);
  }

  Future<void>
  test_palavra_dentro_de_uma_condicional_da_interpolacao_e_acusada() async {
    const fonte =
        "${_tipos}Widget f(bool b) => Text('\${b ? 'voz' : 'texto'}');\n";
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf("'\${b"), "'\${b ? 'voz' : 'texto'}'".length),
    ]);
  }

  Future<void> test_concatenacao_com_palavra_e_acusada() async {
    const fonte = "${_tipos}Widget f(String n) => Text('Olá ' + n);\n";
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf("'Olá"), "'Olá ' + n".length),
    ]);
  }

  Future<void> test_texto_vindo_de_variavel_passa() async {
    await assertNoDiagnostics('${_tipos}Widget f(String t) => Text(t);\n');
  }

  Future<void> test_texto_vindo_de_chamada_passa() async {
    await assertNoDiagnostics('${_tipos}Widget f() => Text(lerTexto());\n');
  }

  Future<void> test_so_simbolos_e_numeros_passam() async {
    await assertNoDiagnostics(
      "${_tipos}Widget f(int n) => Text('# \$n · ←');\n",
    );
  }

  Future<void> test_letra_isolada_passa() async {
    await assertNoDiagnostics("${_tipos}const x = Text('x');\n");
  }

  Future<void> test_argumento_com_outro_nome_passa() async {
    await assertNoDiagnostics("${_tipos}const x = Outro(nome: 'Astra');\n");
  }

  Future<void> test_numero_em_argumento_de_texto_passa() async {
    await assertNoDiagnostics('${_tipos}void f() => pedir(quantidade: 3);\n');
  }
}
