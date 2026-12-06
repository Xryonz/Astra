import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

class SemComentario extends AnalysisRule {
  static const LintCode code = LintCode(
    'sem_comentario',
    'Comentário no fonte.',
    correctionMessage: 'Apague o comentário: o porquê vai na mensagem de commit e o que o código faz sai do nome.',
  );

  SemComentario()
    : super(
        name: 'sem_comentario',
        description: 'O fonte do Astra não leva comentário.',
      );

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    registry.addCompilationUnit(this, _Visitor(this));
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final AnalysisRule rule;

  @override
  void visitCompilationUnit(CompilationUnit node) {
    Token token = node.beginToken;
    while (true) {
      for (
        Token? comentario = token.precedingComments;
        comentario != null;
        comentario = comentario.next
      ) {
        rule.reportAtToken(comentario);
      }
      if (token.isEof) return;
      token = token.next!;
    }
  }
}
