import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

const _coresDoTema = {
  'vazio',
  'base',
  'raised',
  'overlay',
  'hover',
  'active',
  'accent',
  'accentDim',
  'anelApagado',
  'borderDim',
  'borderMid',
  'text1',
  'text2',
  'text3',
  'veu',
  'camadaSobre',
};

const _estilosDoTema = {
  'corpo',
  'rotulo',
  'apoio',
  'inicialGrande',
  'tituloDoDialogo',
};

class CorFixa extends AnalysisRule {
  static const LintCode code = LintCode(
    'cor_fixa',
    'Cor ou estilo do tema lido direto do token.',
    correctionMessage: 'Leia pelo tema do contexto (context.tema) para o alto contraste valer.',
  );

  CorFixa()
    : super(
        name: 'cor_fixa',
        description: 'Cores e estilos variáveis saem do Tema, não dos tokens.',
      );

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    final caminho = context.definingUnit.file.path;
    if (!context.isInLibDir ||
        caminho.endsWith('tokens.dart') ||
        caminho.endsWith('tema.dart')) {
      return;
    }
    registry.addPrefixedIdentifier(this, _Visitor(this));
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final AnalysisRule rule;

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    final nome = node.identifier.name;
    final fixa = switch (node.prefix.name) {
      'Cores' => _coresDoTema.contains(nome),
      'Tipos' => _estilosDoTema.contains(nome),
      _ => false,
    };
    if (fixa) rule.reportAtNode(node);
  }
}
