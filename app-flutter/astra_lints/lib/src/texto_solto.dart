import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

const _widgetsDeTexto = {'Text', 'SelectableText'};

const _argumentosDeTexto = {
  'dica',
  'hintText',
  'label',
  'labelText',
  'semanticLabel',
  'texto',
  'title',
  'titulo',
  'tooltip',
};

final _letras = RegExp(r'\p{L}{2,}', unicode: true);

class TextoSolto extends AnalysisRule {
  static const LintCode code = LintCode(
    'texto_solto',
    'Texto visível escrito no código.',
    correctionMessage: 'Ponha o texto em lib/l10n/textos_pt.arb e leia pelo Textos.of(context).',
  );

  TextoSolto()
    : super(name: 'texto_solto', description: 'Todo texto visível sai do ARB.');

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    if (!context.isInLibDir) return;
    final visitor = _Visitor(this);
    registry.addInstanceCreationExpression(this, visitor);
    registry.addMethodInvocation(this, visitor);
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final AnalysisRule rule;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final tipo = node.constructorName.type.name.lexeme;
    final argumentos = node.argumentList.arguments;
    if (_widgetsDeTexto.contains(tipo)) {
      final primeiro = argumentos.firstOrNull;
      if (primeiro != null && primeiro is! NamedArgument) {
        _conferir(primeiro.argumentExpression);
      }
    }
    _conferirNomeados(argumentos);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    _conferirNomeados(node.argumentList.arguments);
  }

  void _conferirNomeados(NodeList<Argument> argumentos) {
    for (final argumento in argumentos.whereType<NamedArgument>()) {
      final nome = argumento.name.lexeme;
      if (_argumentosDeTexto.contains(nome) || nome.startsWith('rotulo')) {
        _conferir(argumento.argumentExpression);
      }
    }
  }

  void _conferir(Expression valor) {
    if (_temTexto(valor)) rule.reportAtNode(valor);
  }

  bool _temTexto(Expression valor) => switch (valor) {
    SimpleStringLiteral(:final value) => _letras.hasMatch(value),
    StringInterpolation(:final elements) => elements.any(
      (elemento) => switch (elemento) {
        InterpolationString(:final value) => _letras.hasMatch(value),
        InterpolationExpression(:final expression) => _temTexto(expression),
      },
    ),
    AdjacentStrings(:final strings) => strings.any(_temTexto),
    ConditionalExpression(:final thenExpression, :final elseExpression) =>
      _temTexto(thenExpression) || _temTexto(elseExpression),
    ParenthesizedExpression(:final expression) => _temTexto(expression),
    BinaryExpression(
      :final leftOperand,
      :final operator,
      :final rightOperand,
    ) =>
      operator.type == TokenType.PLUS &&
          (_temTexto(leftOperand) || _temTexto(rightOperand)),
    _ => false,
  };
}
