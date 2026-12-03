import 'package:mining_core/mining_core.dart';

/// An ordered horizontal sequence of math tokens and nested containers.
final class MathRow {
  MathRow([List<MathItem> items = const []]) : items = List.unmodifiable(items);

  final List<MathItem> items;

  // Rows are immutable. Unchanged subtrees reuse their measured size.
  late final ({int count, int depth}) _size = _measure();

  ({int count, int depth}) _measure() {
    var count = items.length;
    var depth = 1;
    for (final item in items) {
      for (final slot in mathItemSlots(item)) {
        count += slot._size.count;
        if (slot._size.depth >= depth) depth = slot._size.depth + 1;
      }
    }
    return (count: count, depth: depth);
  }

  bool get exceedsEditBudget =>
      _size.count > _maxEditItems || _size.depth > _maxEditDepth;

  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;
}

/// Identifies a nested slot within a container item on the parent row.
typedef MathSlotStep = ({int itemIndex, int slotIndex});

/// Points between items (0..row.items.length) inside [rowPath].
final class MathCursor {
  const MathCursor(this.rowPath, this.offset);

  final List<MathSlotStep> rowPath;
  final int offset;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MathCursor ||
        other.offset != offset ||
        other.rowPath.length != rowPath.length) {
      return false;
    }
    for (var i = 0; i < rowPath.length; i++) {
      if (other.rowPath[i] != rowPath[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(offset, Object.hashAll(rowPath));
}

/// Atomic symbols and structural containers held in a [MathRow].
sealed class MathItem {
  const MathItem();
}

final class SymbolItem extends MathItem {
  const SymbolItem(this.symbol);

  /// `'0'..'9'`, `'.'`, `'+'`, `'−'`, `'×'`, `'÷'`, or `'%'`.
  final String symbol;
}

final class VariableItem extends MathItem {
  const VariableItem(this.varId);
  final String varId;
}

final class ConstantItem extends MathItem {
  const ConstantItem(this.constant);
  final MathConstant constant;
}

final class FractionItem extends MathItem {
  const FractionItem(this.numerator, this.denominator);
  final MathRow numerator;
  final MathRow denominator;
}

final class PowerItem extends MathItem {
  const PowerItem(this.base, this.exponent);
  final MathRow base;
  final MathRow exponent;
}

final class ParenItem extends MathItem {
  const ParenItem(this.inner);
  final MathRow inner;
}

final class SqrtItem extends MathItem {
  const SqrtItem(this.radicand);
  final MathRow radicand;
}

final class NthRootItem extends MathItem {
  const NthRootItem(this.indexRow, this.radicand);
  final MathRow indexRow;
  final MathRow radicand;
}

final class FunctionItem extends MathItem {
  FunctionItem(this.fn, List<MathRow> args) : args = List.unmodifiable(args);
  final MathFunction fn;
  final List<MathRow> args;
}

List<MathRow> mathItemSlots(MathItem item) => switch (item) {
  FractionItem(:final numerator, :final denominator) => [
    numerator,
    denominator,
  ],
  PowerItem(:final base, :final exponent) => [base, exponent],
  ParenItem(:final inner) => [inner],
  SqrtItem(:final radicand) => [radicand],
  NthRootItem(:final indexRow, :final radicand) => [indexRow, radicand],
  FunctionItem(:final args) => args,
  SymbolItem() || VariableItem() || ConstantItem() => const [],
};

MathItem mathItemWithSlots(MathItem item, List<MathRow> slots) =>
    switch (item) {
      FractionItem() => FractionItem(slots[0], slots[1]),
      PowerItem() => PowerItem(slots[0], slots[1]),
      ParenItem() => ParenItem(slots[0]),
      SqrtItem() => SqrtItem(slots[0]),
      NthRootItem() => NthRootItem(slots[0], slots[1]),
      FunctionItem(:final fn) => FunctionItem(fn, slots),
      SymbolItem() || VariableItem() || ConstantItem() => item,
    };

const _maxEditDepth = 32;
const _maxEditItems = 512;

/// Ensures interactive edit trees remain well within evaluation budgets.
void validateMathRowBudget(MathRow root, {MathRow? previous}) {
  if (!root.exceedsEditBudget) return;
  // Imported literals can exceed the interactive limit. Permit edits that
  // leave each excess unchanged or reduce it, including repeated backspaces.
  if (root._size.depth > _maxEditDepth &&
      root._size.depth > (previous?._size.depth ?? 0)) {
    throw const ExpressionException(ExpressionError.tooDeep);
  }
  if (root._size.count > _maxEditItems &&
      root._size.count > (previous?._size.count ?? 0)) {
    throw const ExpressionException(ExpressionError.tooManyNodes);
  }
}

bool _isDigitChar(String symbol) =>
    symbol.length == 1 &&
    symbol.codeUnitAt(0) >= 0x30 &&
    symbol.codeUnitAt(0) <= 0x39;

bool isNumericSymbol(String symbol) => symbol == '.' || _isDigitChar(symbol);

/// Compiles a visual [MathRow] into a bounded core [ExprNode].
ExprNode parseMathRow(MathRow row, {bool allowPlaceholders = false}) {
  final ast = _MathRowParser(row, allowPlaceholders: allowPlaceholders).parse();
  ExprNode.fromJson(ast.toJson());
  return ast;
}

final class _MathRowParser {
  _MathRowParser(this.root, {required this.allowPlaceholders});

  final MathRow root;
  final bool allowPlaceholders;

  ExprNode parse() => _parseRow(root);

  ExprNode _parseRow(MathRow row) {
    if (row.isEmpty) {
      if (allowPlaceholders) return const PlaceholderNode();
      throw const FormatException('公式或结构槽位不能为空。');
    }
    final cursor = _RowScanner(row.items);
    final expr = _parseAddSub(cursor);
    if (!cursor.atEnd) {
      final extra = cursor.peek();
      if (extra is SymbolItem) {
        throw FormatException('运算符「${extra.symbol}」位置无效。');
      }
      throw const FormatException('公式语法不完整，请检查运算符。');
    }
    return expr;
  }

  ExprNode _parseAddSub(_RowScanner scanner) {
    var left = _parseMulDiv(scanner);
    while (!scanner.atEnd) {
      final op = scanner.peekSymbol();
      if (op != '+' && op != '−') break;
      scanner.advance();
      final right = _parseMissingRight(op!, () => _parseMulDiv(scanner));
      left = BinaryNode(op == '+' ? BinaryOp.add : BinaryOp.sub, left, right);
    }
    return left;
  }

  ExprNode _parseMulDiv(_RowScanner scanner) {
    var left = _parseUnary(scanner);
    while (!scanner.atEnd) {
      final op = scanner.peekSymbol();
      if (op == '×' || op == '÷') {
        scanner.advance();
        final right = _parseMissingRight(op!, () => _parseUnary(scanner));
        left = BinaryNode(op == '×' ? BinaryOp.mul : BinaryOp.div, left, right);
      } else if (_startsImplicitFactor(scanner.peek())) {
        final right = _parseUnary(scanner);
        left = BinaryNode(BinaryOp.mul, left, right);
      } else {
        break;
      }
    }
    return left;
  }

  ExprNode _parseMissingRight(String op, ExprNode Function() parseRight) {
    try {
      return parseRight();
    } on _UnexpectedEndException {
      if (allowPlaceholders) return const PlaceholderNode();
      throw FormatException('运算符「$op」缺少右侧表达式。');
    }
  }

  bool _startsImplicitFactor(MathItem? next) => switch (next) {
    null => false,
    SymbolItem(:final symbol) => isNumericSymbol(symbol),
    _ => true,
  };

  ExprNode _parseUnary(_RowScanner scanner) {
    final sym = scanner.peekSymbol();
    if (sym == '−' || sym == '+') {
      scanner.advance();
      if (scanner.atEnd) {
        if (allowPlaceholders) {
          const operand = PlaceholderNode();
          return sym == '−'
              ? const UnaryNode(UnaryOp.negate, operand)
              : operand;
        }
        throw FormatException('运算符「$sym」缺少右侧表达式。');
      }
      final operand = _parseUnary(scanner);
      return sym == '−' ? UnaryNode(UnaryOp.negate, operand) : operand;
    }
    return _parsePostfix(scanner);
  }

  ExprNode _parsePostfix(_RowScanner scanner) {
    var node = _parsePrimary(scanner);
    while (scanner.peekSymbol() == '%') {
      scanner.advance();
      node = UnaryNode(UnaryOp.percent, node);
    }
    return node;
  }

  ExprNode _parsePrimary(_RowScanner scanner) {
    if (scanner.atEnd) throw const _UnexpectedEndException();
    final item = scanner.peek()!;
    switch (item) {
      case SymbolItem(:final symbol):
        if (!isNumericSymbol(symbol)) {
          throw FormatException('运算符「$symbol」缺少左侧表达式。');
        }
        final buffer = StringBuffer();
        var dots = 0;
        while (!scanner.atEnd) {
          final s = scanner.peekSymbol();
          if (s == null || !isNumericSymbol(s)) break;
          if (s == '.') dots++;
          buffer.write(s);
          scanner.advance();
        }
        if (scanner.peekSymbol() == 'e' || scanner.peekSymbol() == 'E') {
          buffer.write(scanner.peekSymbol());
          scanner.advance();
          final sign = scanner.peekSymbol();
          if (sign == '−' || sign == '+') {
            buffer.write(sign == '−' ? '-' : '+');
            scanner.advance();
          }
          while (_isDigitChar(scanner.peekSymbol() ?? '')) {
            buffer.write(scanner.peekSymbol());
            scanner.advance();
          }
        }
        final raw = buffer.toString();
        if (raw == '.' || dots > 1) {
          throw FormatException('数字格式无效：「$raw」。');
        }
        return NumberLiteralNode(raw);
      case VariableItem(:final varId):
        scanner.advance();
        return VariableRefNode(varId);
      case ConstantItem(:final constant):
        scanner.advance();
        return ConstantNode(constant);
      case FractionItem(:final numerator, :final denominator):
        scanner.advance();
        return BinaryNode(
          BinaryOp.fraction,
          _parseRow(numerator),
          _parseRow(denominator),
        );
      case PowerItem(:final base, :final exponent):
        scanner.advance();
        return BinaryNode(BinaryOp.pow, _parseRow(base), _parseRow(exponent));
      case ParenItem(:final inner):
        scanner.advance();
        return GroupNode(_parseRow(inner));
      case SqrtItem(:final radicand):
        scanner.advance();
        return FunctionCallNode(MathFunction.sqrt, [_parseRow(radicand)]);
      case NthRootItem(:final indexRow, :final radicand):
        scanner.advance();
        return FunctionCallNode(MathFunction.nthRoot, [
          _parseRow(indexRow),
          _parseRow(radicand),
        ]);
      case FunctionItem(:final fn, :final args):
        scanner.advance();
        return FunctionCallNode(fn, [for (final arg in args) _parseRow(arg)]);
    }
  }
}

final class _UnexpectedEndException implements Exception {
  const _UnexpectedEndException();
}

final class _RowScanner {
  _RowScanner(this.items);
  final List<MathItem> items;
  int index = 0;

  bool get atEnd => index >= items.length;
  MathItem? peek() => atEnd ? null : items[index];
  String? peekSymbol() => switch (peek()) {
    SymbolItem(:final symbol) => symbol,
    _ => null,
  };
  void advance() => index++;
}

int? _infixPrecedence(BinaryOp op) => switch (op) {
  BinaryOp.add || BinaryOp.sub => 1,
  BinaryOp.mul || BinaryOp.div => 2,
  _ => null,
};

/// Losslessly converts an [ExprNode] AST back into an editable [MathRow].
MathRow exprNodeToMathRow(ExprNode node) {
  List<MathItem> flatten(ExprNode current) => switch (current) {
    PlaceholderNode() => const [],
    NumberLiteralNode(:final raw) => _numberToItems(raw),
    VariableRefNode(:final varId) => [VariableItem(varId)],
    ConstantNode(:final constant) => [ConstantItem(constant)],
    GroupNode(:final inner) => [ParenItem(MathRow(flatten(inner)))],
    UnaryNode(:final op, :final operand) => _unaryToItems(op, operand, flatten),
    BinaryNode(op: BinaryOp.fraction, :final left, :final right) => [
      FractionItem(MathRow(flatten(left)), MathRow(flatten(right))),
    ],
    BinaryNode(op: BinaryOp.pow, :final left, :final right) => [
      PowerItem(MathRow(flatten(left)), MathRow(flatten(right))),
    ],
    BinaryNode(:final op, :final left, :final right) => _infixToItems(
      op,
      left,
      right,
      flatten,
    ),
    FunctionCallNode(fn: MathFunction.sqrt, :final args) => [
      SqrtItem(MathRow(flatten(args.single))),
    ],
    FunctionCallNode(fn: MathFunction.nthRoot, :final args) => [
      NthRootItem(MathRow(flatten(args[0])), MathRow(flatten(args[1]))),
    ],
    FunctionCallNode(:final fn, :final args) => [
      FunctionItem(fn, [for (final arg in args) MathRow(flatten(arg))]),
    ],
  };

  return MathRow(flatten(node));
}

final _literalSymbols = {
  for (final ch in '0123456789.eE+'.split('')) ch: SymbolItem(ch),
  '-': const SymbolItem('−'),
};

List<MathItem> _numberToItems(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const [];
  final items = <MathItem>[];
  var start = 0;
  if (trimmed.startsWith('-')) {
    items.add(const SymbolItem('−'));
    start = 1;
  } else if (trimmed.startsWith('+')) {
    start = 1;
  }
  for (var i = start; i < trimmed.length; i++) {
    final item = _literalSymbols[trimmed[i]];
    if (item != null) items.add(item);
  }
  return items;
}

List<MathItem> _unaryToItems(
  UnaryOp op,
  ExprNode operand,
  List<MathItem> Function(ExprNode) flatten,
) {
  final wrapForNegate =
      op == UnaryOp.negate &&
      operand is BinaryNode &&
      operand.op != BinaryOp.fraction &&
      operand.op != BinaryOp.pow;
  final wrapForPercent =
      op == UnaryOp.percent &&
      ((operand is BinaryNode &&
              operand.op != BinaryOp.fraction &&
              operand.op != BinaryOp.pow) ||
          operand is UnaryNode);
  final innerItems = (wrapForNegate || wrapForPercent)
      ? [ParenItem(MathRow(flatten(operand)))]
      : flatten(operand);
  return op == UnaryOp.negate
      ? [const SymbolItem('−'), ...innerItems]
      : [...innerItems, const SymbolItem('%')];
}

List<MathItem> _infixToItems(
  BinaryOp op,
  ExprNode left,
  ExprNode right,
  List<MathItem> Function(ExprNode) flatten,
) {
  final parentPrec = _infixPrecedence(op)!;
  bool needsParens(ExprNode child, {required bool isRight}) {
    if (child is! BinaryNode) return false;
    final childPrec = _infixPrecedence(child.op);
    if (childPrec == null) return false;
    if (childPrec < parentPrec) return true;
    if (isRight &&
        childPrec == parentPrec &&
        (op == BinaryOp.sub || op == BinaryOp.div)) {
      return true;
    }
    return false;
  }

  final leftItems = needsParens(left, isRight: false)
      ? [ParenItem(MathRow(flatten(left)))]
      : flatten(left);
  final rightItems = needsParens(right, isRight: true)
      ? [ParenItem(MathRow(flatten(right)))]
      : flatten(right);
  return [...leftItems, SymbolItem(op.label), ...rightItems];
}
