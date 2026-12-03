part of 'expression.dart';

enum MathConstant {
  pi('π'),
  e('e');

  const MathConstant(this.label);
  final String label;
}

enum UnaryOp { negate, percent }

enum BinaryOp {
  add('+'),
  sub('−'),
  mul('×'),
  div('÷'),
  fraction('/'),
  pow('^');

  const BinaryOp(this.label);
  final String label;
}

enum MathFunction {
  sqrt('sqrt', 1),
  ln('ln', 1),
  log10('lg', 1),
  exp('exp', 1),
  sin('sin', 1),
  cos('cos', 1),
  tan('tan', 1),
  rad('rad', 1),
  abs('abs', 1),
  nthRoot('nthRoot', 2),
  min('min', 2),
  max('max', 2),
  round('round', 2);

  const MathFunction(this.label, this.arity);
  final String label;
  final int arity;
}

sealed class ExprNode {
  const ExprNode();

  /// Bounded structural decoding. Editor drafts may contain placeholders.
  factory ExprNode.fromJson(Object? json) =>
      _decodeNode(json, _TreeBudget(), 1);

  Map<String, Object?> toJson();
}

final class NumberLiteralNode extends ExprNode {
  const NumberLiteralNode(this.raw);
  final String raw;

  @override
  Map<String, Object?> toJson() => {'type': 'number', 'raw': raw};
}

final class VariableRefNode extends ExprNode {
  const VariableRefNode(this.varId);
  final String varId;

  @override
  Map<String, Object?> toJson() => {'type': 'variable', 'varId': varId};
}

final class ConstantNode extends ExprNode {
  const ConstantNode(this.constant);
  final MathConstant constant;

  @override
  Map<String, Object?> toJson() => {
    'type': 'constant',
    'constant': constant.name,
  };
}

final class UnaryNode extends ExprNode {
  const UnaryNode(this.op, this.operand);
  final UnaryOp op;
  final ExprNode operand;

  @override
  Map<String, Object?> toJson() => {
    'type': 'unary',
    'op': op.name,
    'operand': operand.toJson(),
  };
}

final class BinaryNode extends ExprNode {
  const BinaryNode(this.op, this.left, this.right);
  final BinaryOp op;
  final ExprNode left;
  final ExprNode right;

  @override
  Map<String, Object?> toJson() => {
    'type': 'binary',
    'op': op.name,
    'left': left.toJson(),
    'right': right.toJson(),
  };
}

final class GroupNode extends ExprNode {
  const GroupNode(this.inner);
  final ExprNode inner;

  @override
  Map<String, Object?> toJson() => {'type': 'group', 'inner': inner.toJson()};
}

final class FunctionCallNode extends ExprNode {
  FunctionCallNode(this.fn, List<ExprNode> args)
    : args = List.unmodifiable(args);
  final MathFunction fn;
  final List<ExprNode> args;

  @override
  Map<String, Object?> toJson() => {
    'type': 'function',
    'fn': fn.name,
    'args': args.map((arg) => arg.toJson()).toList(),
  };
}

final class PlaceholderNode extends ExprNode {
  const PlaceholderNode();

  @override
  Map<String, Object?> toJson() => {'type': 'placeholder'};
}

final class _TreeBudget {
  int _count = 0;

  static void checkDepth(int depth) {
    if (depth > 32) throw const ExpressionException(ExpressionError.tooDeep);
  }

  void visit(int depth) {
    checkDepth(depth);
    if (++_count > 256) {
      throw const ExpressionException(ExpressionError.tooManyNodes);
    }
  }
}

Never _invalidNode() =>
    throw const ExpressionException(ExpressionError.invalidStructure);

E _enumValue<E extends Enum>(List<E> values, Object? name) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return _invalidNode();
}

ExprNode _decodeNode(Object? json, _TreeBudget budget, int depth) {
  budget.visit(depth);
  ExprNode child(Object? value) => _decodeNode(value, budget, depth + 1);
  return switch (json) {
    {'type': 'number', 'raw': final String raw} => NumberLiteralNode(raw),
    {'type': 'variable', 'varId': final String id} => VariableRefNode(id),
    {'type': 'constant', 'constant': final constant} => ConstantNode(
      _enumValue(MathConstant.values, constant),
    ),
    {'type': 'unary', 'op': final op, 'operand': final operand} => UnaryNode(
      _enumValue(UnaryOp.values, op),
      child(operand),
    ),
    {
      'type': 'binary',
      'op': final op,
      'left': final left,
      'right': final right,
    } =>
      BinaryNode(_enumValue(BinaryOp.values, op), child(left), child(right)),
    {'type': 'group', 'inner': final inner} => GroupNode(child(inner)),
    {'type': 'function', 'fn': final fn, 'args': final List<Object?> args} =>
      _decodeFunction(_enumValue(MathFunction.values, fn), args, child),
    {'type': 'placeholder'} => const PlaceholderNode(),
    _ => _invalidNode(),
  };
}

FunctionCallNode _decodeFunction(
  MathFunction fn,
  List<Object?> args,
  ExprNode Function(Object?) child,
) {
  if (args.length != fn.arity) _invalidNode();
  return FunctionCallNode(fn, args.map(child).toList());
}

/// Validates a complete expression and optionally checks its declared variables.
void validateExpression(ExprNode expression, {Set<String>? variableIds}) {
  final budget = _TreeBudget();
  void visit(ExprNode node, int depth) {
    budget.visit(depth);
    final next = depth + 1;
    switch (node) {
      case NumberLiteralNode(:final raw):
        _decimalMatch(raw);
      case VariableRefNode(:final varId):
        if (varId.trim().isEmpty || variableIds?.contains(varId) == false) {
          throw ExpressionException(ExpressionError.unknownVariable, varId);
        }
      case ConstantNode():
        break;
      case UnaryNode(:final operand):
        visit(operand, next);
      case BinaryNode(:final left, :final right):
        visit(left, next);
        visit(right, next);
      case GroupNode(:final inner):
        visit(inner, next);
      case FunctionCallNode(:final args, :final fn):
        if (args.length != fn.arity) _invalidNode();
        for (final arg in args) {
          visit(arg, next);
        }
      case PlaceholderNode():
        throw const ExpressionException(ExpressionError.placeholder);
    }
  }

  visit(expression, 1);
}
