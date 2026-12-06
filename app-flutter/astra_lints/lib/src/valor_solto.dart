import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

const _tiposComMedida = {
  'Border',
  'BorderRadius',
  'BorderSide',
  'Color',
  'Duration',
  'EdgeInsets',
  'Offset',
  'Radius',
  'Size',
  'SizedBox',
  'TextStyle',
};

class ValorSolto extends AnalysisRule {
  static const LintCode code = LintCode(
    'valor_solto',
    'Número solto numa medida, cor ou duração.',
    correctionMessage: 'Use um token (Cores, Raios, Espacos, Medidas, Duracoes, Tipos) ou pergunte ao dono.',
  );

  ValorSolto()
    : super(
        name: 'valor_solto',
        description: 'Medida, cor e duração saem dos tokens do DESIGN.md.',
      );

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    if (!context.isInLibDir ||
        context.definingUnit.file.path.endsWith('tokens.dart')) {
      return;
    }
    registry.addInstanceCreationExpression(this, _Visitor(this));
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final AnalysisRule rule;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (!_tiposComMedida.contains(node.constructorName.type.name.lexeme)) {
      return;
    }
    for (final argumento in node.argumentList.arguments) {
      final valor = argumento.argumentExpression;
      if (_ehNumeroSolto(valor)) rule.reportAtNode(valor);
    }
  }

  bool _ehNumeroSolto(Expression valor) => switch (valor) {
    IntegerLiteral(:final value) => value != 0,
    DoubleLiteral(:final value) => value != 0,
    _ => false,
  };
}
