import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

const _limiteDeLinhas = 80;

class BuildGrande extends AnalysisRule {
  static const LintCode code = LintCode(
    'build_grande',
    'Método build com mais de $_limiteDeLinhas linhas.',
    correctionMessage: 'Extraia a parte com regra própria para um widget, sem ajudante só para encurtar.',
  );

  BuildGrande()
    : super(
        name: 'build_grande',
        description: 'O método build passa do limite de linhas.',
      );

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    if (!context.isInLibDir) return;
    registry.addMethodDeclaration(this, _Visitor(this));
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final AnalysisRule rule;

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.name.lexeme != 'build') return;
    final lugar = node.thisOrAncestorOfType<CompilationUnit>()!.lineInfo;
    final primeira = lugar
        .getLocation(node.firstTokenAfterCommentAndMetadata.offset)
        .lineNumber;
    final ultima = lugar.getLocation(node.end).lineNumber;
    if (ultima - primeira + 1 > _limiteDeLinhas) rule.reportAtToken(node.name);
  }
}
