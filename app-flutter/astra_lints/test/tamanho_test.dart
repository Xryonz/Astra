import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:astra_lints/src/arquivo_grande.dart';
import 'package:astra_lints/src/build_grande.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(ArquivoGrandeTest);
    defineReflectiveTests(BuildGrandeTest);
  });
}

String _arquivoCom(int linhas) =>
    '${[for (var i = 0; i < linhas; i++) 'const a$i = 0;'].join('\n')}\n';

String _buildCom(int linhas) {
  final itens = linhas - 3;
  return 'class A {\n  Object build() =>\n      [\n${'        1,\n' * itens}      ];\n}\n';
}

@reflectiveTest
class ArquivoGrandeTest extends AnalysisRuleTest {
  @override
  void setUp() {
    rule = ArquivoGrande();
    super.setUp();
  }

  Future<void> test_arquivo_no_limite_de_400_linhas_passa() async {
    await assertNoDiagnostics(_arquivoCom(400));
  }

  Future<void> test_arquivo_com_401_linhas_e_acusado_no_primeiro_token() async {
    await assertDiagnostics(_arquivoCom(401), [lint(0, 'const'.length)]);
  }

  Future<void>
  test_arquivo_sem_quebra_de_linha_no_fim_conta_a_ultima_linha() async {
    final fonte = _arquivoCom(401).trimRight();
    await assertDiagnostics(fonte, [lint(0, 'const'.length)]);
  }

  Future<void> test_arquivo_curto_passa() async {
    await assertNoDiagnostics('const a = 0;\n');
  }
}

@reflectiveTest
class BuildGrandeTest extends AnalysisRuleTest {
  @override
  void setUp() {
    rule = BuildGrande();
    super.setUp();
  }

  Future<void> test_build_com_80_linhas_passa() async {
    await assertNoDiagnostics(_buildCom(80));
  }

  Future<void> test_build_com_81_linhas_e_acusado_no_nome() async {
    final fonte = _buildCom(81);
    await assertDiagnostics(fonte, [
      lint(fonte.indexOf('build'), 'build'.length),
    ]);
  }

  Future<void> test_metodo_que_nao_e_build_nao_conta() async {
    final fonte = _buildCom(120).replaceFirst('build', 'montar');
    await assertNoDiagnostics(fonte);
  }
}
