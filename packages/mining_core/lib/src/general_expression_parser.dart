part of 'expression.dart';

/// Parses a calculator expression using the shared AST and structural limits.
/// With [autoCloseParens], only missing closing parentheses at EOF are allowed.
ExprNode parseGeneralExpression(String input, {bool autoCloseParens = false}) =>
    _GeneralParser(input, autoCloseParens).parse();

/// Recovers keypad tokens from a saved expression display string.
List<String> tokenizeGeneralExpression(String input) {
  final tokens = <String>[];
  for (final token in _lexGeneralExpression(input)) {
    if (token.text == '(' && _generalFunctions.containsKey(tokens.lastOrNull)) {
      tokens[tokens.length - 1] += '(';
    } else if (token.isNumber && !token.text.contains(_exponentMarker)) {
      tokens.addAll(token.text.split(''));
    } else {
      tokens.add(token.text);
    }
  }
  return tokens;
}

const _generalFunctions = {
  'sqrt': MathFunction.sqrt,
  '√': MathFunction.sqrt,
  'ln': MathFunction.ln,
  'lg': MathFunction.log10,
  'exp': MathFunction.exp,
  'sin': MathFunction.sin,
  'cos': MathFunction.cos,
  'tan': MathFunction.tan,
  'rad': MathFunction.rad,
  'abs': MathFunction.abs,
};

final _generalTokenPattern = RegExp(
  r'(\s+)|((?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)|'
  r'sqrt|sin|cos|tan|rad|exp|abs|ln|lg|Ans|pi|[πe√()+−*×/÷^%\-]',
);
final _exponentMarker = RegExp('[eE]');

typedef _GeneralToken = ({String text, bool isNumber});

Iterable<_GeneralToken> _lexGeneralExpression(String input) sync* {
  var offset = 0;
  while (offset < input.length) {
    final match = _generalTokenPattern.matchAsPrefix(input, offset);
    if (match == null) _syntax('算式在第 ${offset + 1} 个字符处包含无效输入。');
    offset = match.end;
    if (match[1] != null) continue;
    yield (text: match[0]!, isNumber: match[2] != null);
  }
}

Never _syntax(String message) =>
    throw ExpressionException(ExpressionError.invalidSyntax, message);

typedef _ParsedNode = ({ExprNode node, int depth});

final class _GeneralParser {
  _GeneralParser(String input, this.autoCloseParens)
    : _tokens = _lexGeneralExpression(input).iterator {
    _advance();
  }

  final bool autoCloseParens;
  final Iterator<_GeneralToken> _tokens;
  final _budget = _TreeBudget();
  _GeneralToken? _next;
  bool _lastWasNumber = false;

  String? get _text => _next?.text;

  void _advance() {
    _lastWasNumber = _next?.isNumber ?? false;
    _next = _tokens.moveNext() ? _tokens.current : null;
  }

  ExprNode parse() {
    if (_next == null) _syntax('请输入算式。');
    final result = _sum(1);
    if (_next != null) _syntax('算式中有多余的「$_text」。');
    return result.node;
  }

  _ParsedNode _node(ExprNode node, [int depth = 1]) {
    _budget.visit(depth);
    return (node: node, depth: depth);
  }

  _ParsedNode _binaryNode(BinaryOp op, _ParsedNode left, _ParsedNode right) =>
      _node(
        BinaryNode(op, left.node, right.node),
        math.max(left.depth, right.depth) + 1,
      );

  _ParsedNode _sum(int nesting) {
    var left = _product(nesting);
    while (_text == '+' || _text == '-' || _text == '−') {
      final op = _text == '+' ? BinaryOp.add : BinaryOp.sub;
      _advance();
      left = _binaryNode(op, left, _product(nesting));
    }
    return left;
  }

  _ParsedNode _product(int nesting) {
    var left = _signed(nesting);
    while (true) {
      final explicit = switch (_text) {
        '*' || '×' => BinaryOp.mul,
        '/' || '÷' => BinaryOp.div,
        _ => null,
      };
      if (explicit != null) {
        _advance();
      } else if (!_startsImplicitFactor) {
        break;
      }
      left = _binaryNode(explicit ?? BinaryOp.mul, left, _signed(nesting));
    }
    return left;
  }

  bool get _startsImplicitFactor =>
      (_next?.isNumber == true && !_lastWasNumber) ||
      switch (_text) {
        '(' || 'π' || 'pi' || 'e' || 'Ans' => true,
        _ => _generalFunctions.containsKey(_text),
      };

  _ParsedNode _signed(int nesting) {
    _TreeBudget.checkDepth(nesting);
    if (_text == '+' || _text == '-' || _text == '−') {
      final negate = _text != '+';
      _advance();
      final operand = _signed(nesting + 1);
      return negate
          ? _node(UnaryNode(UnaryOp.negate, operand.node), operand.depth + 1)
          : operand;
    }
    final base = _postfix(nesting);
    if (_text != '^') return base;
    _advance();
    return _binaryNode(BinaryOp.pow, base, _signed(nesting + 1));
  }

  _ParsedNode _postfix(int nesting) {
    var operand = _primary(nesting);
    while (_text == '%') {
      _advance();
      operand = _node(
        UnaryNode(UnaryOp.percent, operand.node),
        operand.depth + 1,
      );
    }
    return operand;
  }

  _ParsedNode _primary(int nesting) {
    final token = _next;
    if (token == null) _syntax('算式未完成，请输入数值或函数。');
    if (token.isNumber) {
      _decimalMatch(token.text);
      _advance();
      return _node(NumberLiteralNode(token.text));
    }
    switch (token.text) {
      case 'π':
      case 'pi':
        _advance();
        return _node(const ConstantNode(MathConstant.pi));
      case 'e':
        _advance();
        return _node(const ConstantNode(MathConstant.e));
      case 'Ans':
        _advance();
        return _node(const VariableRefNode('Ans'));
      case '(':
        final inner = _parenthesized(nesting);
        return _node(GroupNode(inner.node), inner.depth + 1);
    }
    if (_generalFunctions[token.text] case final fn?) {
      _advance();
      if (_text != '(') _syntax('${token.text} 后需要输入左括号。');
      final arg = _parenthesized(nesting);
      return _node(FunctionCallNode(fn, [arg.node]), arg.depth + 1);
    }
    _syntax('「${token.text}」前缺少数值或函数。');
  }

  _ParsedNode _parenthesized(int nesting) {
    _advance();
    final inner = _sum(nesting + 1);
    if (_text == ')') {
      _advance();
    } else if (!autoCloseParens || _next != null) {
      _syntax('算式缺少右括号。');
    }
    return inner;
  }
}
