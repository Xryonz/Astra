import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

const _limiteDeLinhas = 400;

class ArquivoGrande extends AnalysisRule {
  static const LintCode code = LintCode(
    'arquivo_grande',
    'Arquivo com mais de $_limiteDeLinhas linhas.',
    correctionMessage: 'Divida por responsabilidade, um widget público por arquivo, sem ajudante só para encurtar.',
  );

  ArquivoGrande()
    : super(
        name: 'arquivo_grande',
        description: 'Arquivo Dart em lib passa do limite de linhas.',
      );

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    if (!context.isInLibDir) return;
    registry.addCompilationUnit(this, _Visitor(this));
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final AnalysisRule rule;

  @override
  void visitCompilationUnit(CompilationUnit node) {
    final fim = node.lineInfo.getLocation(node.end);
    final linhas = fim.columnNumber == 1 ? fim.lineNumber - 1 : fim.lineNumber;
    if (linhas > _limiteDeLinhas) rule.reportAtToken(node.beginToken);
  }
}
