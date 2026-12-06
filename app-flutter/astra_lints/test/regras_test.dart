import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:astra_lints/src/sem_comentario.dart';
import 'package:astra_lints/src/valor_solto.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(SemComentarioTest);
    defineReflectiveTests(ValorSoltoTest);
    defineReflectiveTests(ValorSoltoEmTokensTest);
  });
}

const _tipos = '''
class EdgeInsets {
  const EdgeInsets.all(double valor);
  const EdgeInsets.symmetric({double horizontal = 0, double vertical = 0});
}
class SizedBox {
  const SizedBox({double? width, double? height});
}
class Color {
  const Color(int valor);
}
class Outro {
  const Outro(int valor);
}
''';

@reflectiveTest
class SemComentarioTest extends AnalysisRuleTest {
  @override
  void setUp() {
    rule = SemComentario();
    super.setUp();
  }

  Future<void> test_comentario_de_linha_no_fim_da_linha() async {
    const fonte = 'int a = 1; // explica\n';
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf('//'), '// explica'.length),
    ]);
  }

  Future<void> test_comentario_no_topo_do_arquivo() async {
    const fonte = '// topo\nint a = 1;\n';
    await assertDiagnostics(fonte, [lint(0, '// topo'.length)]);
  }

  Future<void> test_comentario_de_documentacao() async {
    const fonte = '/// doc\nclass A {}\n';
    await assertDiagnostics(fonte, [lint(0, '/// doc'.length)]);
  }

  Future<void> test_comentario_de_bloco_no_meio() async {
    const fonte = 'int a = /* x */ 1;\n';
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf('/*'), '/* x */'.length),
    ]);
  }

  Future<void> test_comentario_depois_do_ultimo_codigo() async {
    const fonte = 'int a = 1;\n// fim\n';
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf('//'), '// fim'.length),
    ]);
  }

  Future<void> test_varios_comentarios_sao_todos_acusados() async {
    const fonte = '// um\n// dois\nint a = 1;\n';
    await assertDiagnostics(fonte, [
      lint(0, '// um'.length),
      lint(fonte.indexOf('// dois'), '// dois'.length),
    ]);
  }

  Future<void> test_barras_dentro_de_texto_nao_sao_comentario() async {
    await assertNoDiagnostics("var a = 'https://astra.app';\n");
  }

  Future<void> test_codigo_sem_comentario_passa() async {
    await assertNoDiagnostics('int soma(int a, int b) => a + b;\n');
  }
}

@reflectiveTest
class ValorSoltoTest extends AnalysisRuleTest {
  @override
  void setUp() {
    rule = ValorSolto();
    super.setUp();
  }

  Future<void> test_numero_direto_em_medida() async {
    const fonte = '${_tipos}const x = EdgeInsets.all(8);\n';
    await assertDiagnostics(fonte, [lint(fonte.indexOf('8'), 1)]);
  }

  Future<void> test_numero_nomeado_em_medida_e_zero_liberado() async {
    const fonte = '${_tipos}const x = SizedBox(width: 10, height: 0);\n';
    await assertDiagnostics(fonte, [lint(fonte.indexOf('10'), 2)]);
  }

  Future<void> test_numero_decimal_em_medida() async {
    const fonte = '${_tipos}const x = EdgeInsets.all(8.5);\n';
    await assertDiagnostics(fonte, [lint(fonte.indexOf('8.5'), 3)]);
  }

  Future<void> test_zero_decimal_liberado() async {
    await assertNoDiagnostics('${_tipos}const x = EdgeInsets.all(0.0);\n');
  }

  Future<void> test_cor_em_hexadecimal() async {
    const fonte = '${_tipos}const x = Color(0xFF000000);\n';
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf('0xFF'), '0xFF000000'.length),
    ]);
  }

  Future<void> test_valor_vindo_de_constante_passa() async {
    await assertNoDiagnostics(
      '${_tipos}const gap = 8.0;\nconst x = EdgeInsets.all(gap);\n',
    );
  }

  Future<void> test_tipo_fora_da_lista_passa() async {
    await assertNoDiagnostics('${_tipos}const x = Outro(5);\n');
  }
}

@reflectiveTest
class ValorSoltoEmTokensTest extends AnalysisRuleTest {
  @override
  String get testFileName => 'tokens.dart';

  @override
  void setUp() {
    rule = ValorSolto();
    super.setUp();
  }

  Future<void> test_o_arquivo_de_tokens_pode_ter_numero() async {
    await assertNoDiagnostics('${_tipos}const x = EdgeInsets.all(8);\n');
  }
}
