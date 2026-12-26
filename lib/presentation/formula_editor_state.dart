import 'package:mining_core/mining_core.dart';

import 'formula_math_model.dart';

export 'formula_math_model.dart';

List<ExprNode> formulaChildren(ExprNode node) => switch (node) {
  BinaryNode(:final left, :final right) => [left, right],
  UnaryNode(:final operand) => [operand],
  GroupNode(:final inner) => [inner],
  FunctionCallNode(:final args) => args,
  _ => const [],
};

typedef _EditorSnapshot = ({
  MathRow document,
  MathCursor cursor,
  List<CustomFormulaVariable> variables,
});

/// Synchronous linear-block formula editing with 50-step undo.
final class FormulaEditorState {
  FormulaEditorState({
    ExprNode root = const PlaceholderNode(),
    List<CustomFormulaVariable> variables = const [],
  }) : _current = _initialSnapshot(root, variables);

  static _EditorSnapshot _initialSnapshot(
    ExprNode root,
    List<CustomFormulaVariable> variables,
  ) {
    final doc = exprNodeToMathRow(root);
    return (
      document: doc,
      cursor: MathCursor(const [], doc.items.length),
      variables: List.unmodifiable(variables),
    );
  }

  static const maxVariables = 12;
  static const _undoLimit = 50;
  final _undo = <_EditorSnapshot>[];
  final _redo = <_EditorSnapshot>[];
  _EditorSnapshot _current;

  MathRow get document => _current.document;
  MathCursor get cursor => _current.cursor;
  List<CustomFormulaVariable> get variables => _current.variables;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get canMoveOut => cursor.rowPath.isNotEmpty;

  ExprNode buildAst({bool allowPlaceholders = false}) =>
      parseMathRow(document, allowPlaceholders: allowPlaceholders);

  ExprNode? tryBuildAst({bool allowPlaceholders = false}) {
    try {
      return buildAst(allowPlaceholders: allowPlaceholders);
    } on FormatException {
      return null;
    } on ExpressionException {
      return null;
    }
  }

  ExprNode get root => buildAst(allowPlaceholders: true);

  String? get focusDescription {
    if (cursor.rowPath.isEmpty) {
      if (document.isEmpty) return null;
      if (cursor.offset == 0 &&
          mathItemSlots(document.items.first).isNotEmpty) {
        return '${_containerNoun(document.items.first)}前';
      }
      if (cursor.offset > 0 &&
          mathItemSlots(document.items[cursor.offset - 1]).isNotEmpty) {
        return '${_containerNoun(document.items[cursor.offset - 1])}后';
      }
      return null;
    }
    final step = cursor.rowPath.last;
    final parentRow = _rowAt(
      cursor.rowPath.sublist(0, cursor.rowPath.length - 1),
    );
    final parent = parentRow.items[step.itemIndex];
    return switch (parent) {
      FractionItem() => step.slotIndex == 0 ? '分子' : '分母',
      PowerItem() => step.slotIndex == 0 ? '底数' : '指数',
      SqrtItem() => '根号内',
      NthRootItem() => step.slotIndex == 0 ? '根指数' : '被开方数',
      FunctionItem(:final fn) => '${fn.label}() 内',
      ParenItem() => '括号内',
      SymbolItem() || VariableItem() || ConstantItem() => null,
    };
  }

  String? get unwrapLabel {
    final target = _unwrapTarget();
    if (target == null) return null;
    return switch (target.item) {
      SqrtItem() => '去根号',
      NthRootItem() => '去 n 次根',
      FunctionItem(:final fn) => '去 ${fn.label}',
      ParenItem() => '去括号',
      FractionItem() => '拆分数',
      PowerItem() => '去幂次',
      SymbolItem() || VariableItem() || ConstantItem() => null,
    };
  }

  bool get canUnwrap => _unwrapTarget() != null;

  MathRow _rowAt(List<MathSlotStep> path, [MathRow? from]) {
    var row = from ?? document;
    for (final step in path) {
      final item = row.items[step.itemIndex];
      row = mathItemSlots(item)[step.slotIndex];
    }
    return row;
  }

  void setCursor(MathCursor next) {
    final row = _rowAt(next.rowPath);
    if (next.offset < 0 || next.offset > row.items.length) {
      throw RangeError.range(next.offset, 0, row.items.length, 'offset');
    }
    _current = (
      document: document,
      cursor: MathCursor(List.unmodifiable(next.rowPath), next.offset),
      variables: variables,
    );
  }

  void undo() {
    if (!canUndo) return;
    if (_redo.length == _undoLimit) _redo.removeAt(0);
    _redo.add(_current);
    _current = _undo.removeLast();
  }

  void redo() {
    if (!canRedo) return;
    if (_undo.length == _undoLimit) _undo.removeAt(0);
    _undo.add(_current);
    _current = _redo.removeLast();
  }

  void _commit(
    MathRow nextDoc,
    MathCursor nextCursor,
    List<CustomFormulaVariable> nextVariables,
  ) {
    validateMathRowBudget(nextDoc, previous: document);
    if (_undo.length == _undoLimit) _undo.removeAt(0);
    _undo.add(_current);
    _redo.clear();
    _current = (
      document: nextDoc,
      cursor: MathCursor(
        List.unmodifiable(nextCursor.rowPath),
        nextCursor.offset,
      ),
      variables: List.unmodifiable(nextVariables),
    );
  }

  MathRow _replaceRow(
    MathRow rootRow,
    List<MathSlotStep> path,
    MathRow replacement,
  ) {
    if (path.isEmpty) return replacement;
    final head = path.first;
    final items = rootRow.items.toList();
    final target = items[head.itemIndex];
    final slots = mathItemSlots(target).toList();
    slots[head.slotIndex] = _replaceRow(
      slots[head.slotIndex],
      path.sublist(1),
      replacement,
    );
    items[head.itemIndex] = mathItemWithSlots(target, slots);
    return MathRow(items);
  }

  void _spliceAt({
    required List<MathSlotStep> path,
    required int start,
    required int end,
    required List<MathItem> inserted,
    required MathCursor nextCursor,
  }) {
    final row = _rowAt(path);
    final updatedItems = row.items.toList()..replaceRange(start, end, inserted);
    final nextDoc = _replaceRow(document, path, MathRow(updatedItems));
    _commit(nextDoc, nextCursor, variables);
  }

  void _insertItems(List<MathItem> inserted) {
    _spliceAt(
      path: cursor.rowPath,
      start: cursor.offset,
      end: cursor.offset,
      inserted: inserted,
      nextCursor: MathCursor(cursor.rowPath, cursor.offset + inserted.length),
    );
  }

  ({int start, List<MathItem> taken}) _takeLeftUnit(
    List<MathItem> items,
    int offset,
  ) {
    if (offset == 0) return (start: 0, taken: const []);
    final last = items[offset - 1];
    if (last case SymbolItem(:final symbol)) {
      if (!isNumericSymbol(symbol)) return (start: offset, taken: const []);
      var start = offset - 1;
      while (start > 0) {
        final prev = items[start - 1];
        if (prev is SymbolItem && isNumericSymbol(prev.symbol)) {
          start--;
        } else if (prev is SymbolItem &&
            (prev.symbol == 'e' || prev.symbol == 'E')) {
          start--;
        } else if (start >= 2 &&
            prev is SymbolItem &&
            (prev.symbol == '+' || prev.symbol == '−') &&
            items[start - 2] is SymbolItem &&
            (items[start - 2] as SymbolItem).symbol.toLowerCase() == 'e') {
          start -= 2;
        } else {
          break;
        }
      }
      return (start: start, taken: items.sublist(start, offset));
    }
    return (start: offset - 1, taken: [last]);
  }

  bool _numberSegmentHasDot(List<MathItem> items, int offset) {
    for (var i = offset - 1; i >= 0; i--) {
      final item = items[i];
      if (item is! SymbolItem || !isNumericSymbol(item.symbol)) break;
      if (item.symbol == '.') return true;
    }
    for (var i = offset; i < items.length; i++) {
      final item = items[i];
      if (item is! SymbolItem || !isNumericSymbol(item.symbol)) break;
      if (item.symbol == '.') return true;
    }
    return false;
  }

  void digit(String digit) {
    if (!isNumericSymbol(digit)) return;
    final items = _rowAt(cursor.rowPath).items;
    if (digit == '.') {
      if (_numberSegmentHasDot(items, cursor.offset)) return;
      final hasLeftDigit =
          cursor.offset > 0 &&
          items[cursor.offset - 1] is SymbolItem &&
          isNumericSymbol((items[cursor.offset - 1] as SymbolItem).symbol);
      _insertItems(
        hasLeftDigit
            ? const [SymbolItem('.')]
            : const [SymbolItem('0'), SymbolItem('.')],
      );
      return;
    }
    _insertItems([SymbolItem(digit)]);
  }

  void insertVariable(String id) => _insertItems([VariableItem(id)]);
  void insertConstant(MathConstant constant) =>
      _insertItems([ConstantItem(constant)]);

  void binary(BinaryOp op) {
    if (op != BinaryOp.fraction && op != BinaryOp.pow) {
      _insertItems([SymbolItem(op.label)]);
      return;
    }
    final row = _rowAt(cursor.rowPath);
    final absorbed = _takeLeftUnit(row.items, cursor.offset);
    final hasLeft = absorbed.taken.isNotEmpty;
    final item = op == BinaryOp.fraction
        ? FractionItem(MathRow(absorbed.taken), MathRow())
        : PowerItem(MathRow(absorbed.taken), MathRow());
    final targetSlot = hasLeft ? 1 : 0;
    _spliceAt(
      path: cursor.rowPath,
      start: absorbed.start,
      end: cursor.offset,
      inserted: [item],
      nextCursor: MathCursor([
        ...cursor.rowPath,
        (itemIndex: absorbed.start, slotIndex: targetSlot),
      ], 0),
    );
  }

  void group() {
    final row = _rowAt(cursor.rowPath);
    final absorbed = _takeLeftUnit(row.items, cursor.offset);
    final inner = MathRow(absorbed.taken);
    _spliceAt(
      path: cursor.rowPath,
      start: absorbed.start,
      end: cursor.offset,
      inserted: [ParenItem(inner)],
      nextCursor: MathCursor([
        ...cursor.rowPath,
        (itemIndex: absorbed.start, slotIndex: 0),
      ], inner.items.length),
    );
  }

  void function(MathFunction fn) {
    final row = _rowAt(cursor.rowPath);
    final absorbed = _takeLeftUnit(row.items, cursor.offset);
    final rawTaken = absorbed.taken;
    final hasLeft = rawTaken.isNotEmpty;
    final unwrapped =
        rawTaken.length == 1 &&
            rawTaken.first is ParenItem &&
            fn != MathFunction.sqrt &&
            fn != MathFunction.nthRoot
        ? (rawTaken.first as ParenItem).inner
        : MathRow(rawTaken);

    late final MathItem item;
    late final int slotIndex;
    late final int slotOffset;
    if (fn == MathFunction.sqrt) {
      item = SqrtItem(MathRow(rawTaken));
      slotIndex = 0;
      slotOffset = rawTaken.length;
    } else if (fn == MathFunction.nthRoot) {
      item = NthRootItem(MathRow(), MathRow(rawTaken));
      slotIndex = 0;
      slotOffset = 0;
    } else if (fn.arity == 1) {
      item = FunctionItem(fn, [unwrapped]);
      slotIndex = 0;
      slotOffset = unwrapped.items.length;
    } else {
      item = FunctionItem(fn, [unwrapped, MathRow()]);
      slotIndex = hasLeft ? 1 : 0;
      slotOffset = 0;
    }

    _spliceAt(
      path: cursor.rowPath,
      start: absorbed.start,
      end: cursor.offset,
      inserted: [item],
      nextCursor: MathCursor([
        ...cursor.rowPath,
        (itemIndex: absorbed.start, slotIndex: slotIndex),
      ], slotOffset),
    );
  }

  bool _isInfixSymbol(MathItem item) =>
      item is SymbolItem &&
      (item.symbol == '+' ||
          item.symbol == '−' ||
          item.symbol == '×' ||
          item.symbol == '÷');

  bool _isSymbolAt(List<MathItem> items, int index, String symbol) =>
      index >= 0 &&
      index < items.length &&
      items[index] is SymbolItem &&
      (items[index] as SymbolItem).symbol == symbol;

  void unary(UnaryOp op) {
    final row = _rowAt(cursor.rowPath);
    final items = row.items;
    if (op == UnaryOp.percent) {
      if (_isSymbolAt(items, cursor.offset - 1, '%')) {
        _spliceAt(
          path: cursor.rowPath,
          start: cursor.offset - 1,
          end: cursor.offset,
          inserted: const [],
          nextCursor: MathCursor(cursor.rowPath, cursor.offset - 1),
        );
        return;
      }
      _insertItems(const [SymbolItem('%')]);
      return;
    }

    if (_isSymbolAt(items, cursor.offset - 1, '−') &&
        (cursor.offset == 1 || _isInfixSymbol(items[cursor.offset - 2]))) {
      _spliceAt(
        path: cursor.rowPath,
        start: cursor.offset - 1,
        end: cursor.offset,
        inserted: const [],
        nextCursor: MathCursor(cursor.rowPath, cursor.offset - 1),
      );
      return;
    }

    final unit = _takeLeftUnit(items, cursor.offset);
    if (unit.taken.isNotEmpty &&
        unit.taken.first is SymbolItem &&
        isNumericSymbol((unit.taken.first as SymbolItem).symbol)) {
      if (_isSymbolAt(items, unit.start - 1, '−') &&
          (unit.start == 1 || _isInfixSymbol(items[unit.start - 2]))) {
        _spliceAt(
          path: cursor.rowPath,
          start: unit.start - 1,
          end: unit.start,
          inserted: const [],
          nextCursor: MathCursor(cursor.rowPath, cursor.offset - 1),
        );
      } else {
        _spliceAt(
          path: cursor.rowPath,
          start: unit.start,
          end: unit.start,
          inserted: const [SymbolItem('−')],
          nextCursor: MathCursor(cursor.rowPath, cursor.offset + 1),
        );
      }
      return;
    }
    _insertItems(const [SymbolItem('−')]);
  }

  void move({required bool forward}) {
    final row = _rowAt(cursor.rowPath);
    if (forward) {
      if (cursor.offset < row.items.length) {
        final nextItem = row.items[cursor.offset];
        final slots = mathItemSlots(nextItem);
        if (slots.isNotEmpty) {
          setCursor(
            MathCursor([
              ...cursor.rowPath,
              (itemIndex: cursor.offset, slotIndex: 0),
            ], 0),
          );
        } else {
          setCursor(MathCursor(cursor.rowPath, cursor.offset + 1));
        }
        return;
      }
      if (cursor.rowPath.isEmpty) return;
      final step = cursor.rowPath.last;
      final parentPath = cursor.rowPath.sublist(0, cursor.rowPath.length - 1);
      final parentItem = _rowAt(parentPath).items[step.itemIndex];
      final slots = mathItemSlots(parentItem);
      if (step.slotIndex + 1 < slots.length) {
        setCursor(
          MathCursor([
            ...parentPath,
            (itemIndex: step.itemIndex, slotIndex: step.slotIndex + 1),
          ], 0),
        );
      } else {
        setCursor(MathCursor(parentPath, step.itemIndex + 1));
      }
      return;
    }

    if (cursor.offset > 0) {
      final prevItem = row.items[cursor.offset - 1];
      final slots = mathItemSlots(prevItem);
      if (slots.isNotEmpty) {
        setCursor(
          MathCursor([
            ...cursor.rowPath,
            (itemIndex: cursor.offset - 1, slotIndex: slots.length - 1),
          ], slots.last.items.length),
        );
      } else {
        setCursor(MathCursor(cursor.rowPath, cursor.offset - 1));
      }
      return;
    }
    if (cursor.rowPath.isEmpty) return;
    final step = cursor.rowPath.last;
    final parentPath = cursor.rowPath.sublist(0, cursor.rowPath.length - 1);
    final parentItem = _rowAt(parentPath).items[step.itemIndex];
    final slots = mathItemSlots(parentItem);
    if (step.slotIndex > 0) {
      final prevSlot = slots[step.slotIndex - 1];
      setCursor(
        MathCursor([
          ...parentPath,
          (itemIndex: step.itemIndex, slotIndex: step.slotIndex - 1),
        ], prevSlot.items.length),
      );
    } else {
      setCursor(MathCursor(parentPath, step.itemIndex));
    }
  }

  void moveOut() {
    if (cursor.rowPath.isEmpty) return;
    final step = cursor.rowPath.last;
    final parentPath = cursor.rowPath.sublist(0, cursor.rowPath.length - 1);
    setCursor(MathCursor(parentPath, step.itemIndex + 1));
  }

  void moveToBoundary({required bool end}) {
    final row = _rowAt(cursor.rowPath);
    setCursor(MathCursor(cursor.rowPath, end ? row.items.length : 0));
  }

  void moveTab({required bool reverse}) {
    if (cursor.rowPath.isEmpty) {
      move(forward: !reverse);
      return;
    }
    final step = cursor.rowPath.last;
    final parentPath = cursor.rowPath.sublist(0, cursor.rowPath.length - 1);
    final parentItem = _rowAt(parentPath).items[step.itemIndex];
    final slots = mathItemSlots(parentItem);
    if (!reverse && step.slotIndex + 1 < slots.length) {
      setCursor(
        MathCursor([
          ...parentPath,
          (itemIndex: step.itemIndex, slotIndex: step.slotIndex + 1),
        ], 0),
      );
      return;
    }
    if (reverse && step.slotIndex > 0) {
      final prev = slots[step.slotIndex - 1];
      setCursor(
        MathCursor([
          ...parentPath,
          (itemIndex: step.itemIndex, slotIndex: step.slotIndex - 1),
        ], prev.items.length),
      );
      return;
    }
    setCursor(
      MathCursor(parentPath, reverse ? step.itemIndex : step.itemIndex + 1),
    );
  }

  /// Vertical navigation between stacked slots (fraction, power, nth root).
  void moveVertical({required bool up}) {
    // First check adjacent vertical containers at the current offset.
    final row = _rowAt(cursor.rowPath);
    for (final index in [cursor.offset - 1, cursor.offset]) {
      if (index < 0 || index >= row.items.length) continue;
      final item = row.items[index];
      final targetSlot = _verticalEntrySlot(item, up: up);
      if (targetSlot != null) {
        final slot = mathItemSlots(item)[targetSlot];
        setCursor(
          MathCursor([
            ...cursor.rowPath,
            (itemIndex: index, slotIndex: targetSlot),
          ], slot.items.length),
        );
        return;
      }
    }
    // Otherwise walk outward to find the nearest enclosing vertical container.
    for (var depth = cursor.rowPath.length - 1; depth >= 0; depth--) {
      final step = cursor.rowPath[depth];
      final parentPath = cursor.rowPath.sublist(0, depth);
      final parentItem = _rowAt(parentPath).items[step.itemIndex];
      final nextSlotIndex = switch ((parentItem, step.slotIndex, up)) {
        (FractionItem(), 1, true) => 0,
        (FractionItem(), 0, false) => 1,
        (PowerItem(), 0, true) => 1,
        (PowerItem(), 1, false) => 0,
        (NthRootItem(), 1, true) => 0,
        (NthRootItem(), 0, false) => 1,
        _ => null,
      };
      if (nextSlotIndex != null) {
        final targetRow = mathItemSlots(parentItem)[nextSlotIndex];
        final clamped = cursor.offset.clamp(0, targetRow.items.length);
        setCursor(
          MathCursor([
            ...parentPath,
            (itemIndex: step.itemIndex, slotIndex: nextSlotIndex),
          ], clamped),
        );
        return;
      }
    }
  }

  int? _verticalEntrySlot(MathItem item, {required bool up}) =>
      switch ((item, up)) {
        (FractionItem(), true) => 0,
        (FractionItem(), false) => 1,
        (PowerItem(), true) => 1,
        (PowerItem(), false) => 0,
        (NthRootItem(), true) => 0,
        (NthRootItem(), false) => 1,
        _ => null,
      };

  void deleteForward() {
    final row = _rowAt(cursor.rowPath);
    if (cursor.offset < row.items.length) {
      final right = row.items[cursor.offset];
      final slots = mathItemSlots(right);
      if (slots.isEmpty || slots.every((slot) => slot.isEmpty)) {
        _spliceAt(
          path: cursor.rowPath,
          start: cursor.offset,
          end: cursor.offset + 1,
          inserted: const [],
          nextCursor: cursor,
        );
      } else {
        setCursor(
          MathCursor([
            ...cursor.rowPath,
            (itemIndex: cursor.offset, slotIndex: 0),
          ], 0),
        );
      }
      return;
    }
    move(forward: true);
  }

  ({List<MathSlotStep> parentPath, int itemIndex, MathItem item})?
  _unwrapTarget() {
    if (cursor.rowPath.isNotEmpty) {
      final step = cursor.rowPath.last;
      final parentPath = cursor.rowPath.sublist(0, cursor.rowPath.length - 1);
      final parentItem = _rowAt(parentPath).items[step.itemIndex];
      return (
        parentPath: parentPath,
        itemIndex: step.itemIndex,
        item: parentItem,
      );
    }
    if (cursor.offset > 0) {
      final row = _rowAt(cursor.rowPath);
      final left = row.items[cursor.offset - 1];
      if (mathItemSlots(left).isNotEmpty) {
        return (
          parentPath: cursor.rowPath,
          itemIndex: cursor.offset - 1,
          item: left,
        );
      }
    }
    return null;
  }

  List<MathItem> _unwrapItem(MathItem item) => switch (item) {
    SqrtItem(:final radicand) => radicand.items,
    ParenItem(:final inner) => inner.items,
    FunctionItem(:final args) =>
      args.length == 1
          ? args[0].items
          : (args[0].isNotEmpty ? args[0].items : args[1].items),
    NthRootItem(:final indexRow, :final radicand) =>
      radicand.isNotEmpty ? radicand.items : indexRow.items,
    FractionItem(:final numerator, :final denominator) => switch ((
      numerator.isEmpty,
      denominator.isEmpty,
    )) {
      (true, false) => denominator.items,
      (false, true) => numerator.items,
      (true, true) => const [],
      (false, false) => [
        ...numerator.items,
        const SymbolItem('÷'),
        ...denominator.items,
      ],
    },
    PowerItem(:final base, :final exponent) =>
      base.isNotEmpty ? base.items : exponent.items,
    SymbolItem() || VariableItem() || ConstantItem() => [item],
  };

  void unwrap() {
    final target = _unwrapTarget();
    if (target == null) return;
    final rescued = _unwrapItem(target.item);
    _spliceAt(
      path: target.parentPath,
      start: target.itemIndex,
      end: target.itemIndex + 1,
      inserted: rescued,
      nextCursor: MathCursor(
        target.parentPath,
        target.itemIndex + rescued.length,
      ),
    );
  }

  void backspace() {
    final row = _rowAt(cursor.rowPath);
    if (cursor.offset > 0) {
      final left = row.items[cursor.offset - 1];
      final slots = mathItemSlots(left);
      if (slots.isEmpty || slots.every((slot) => slot.isEmpty)) {
        _spliceAt(
          path: cursor.rowPath,
          start: cursor.offset - 1,
          end: cursor.offset,
          inserted: const [],
          nextCursor: MathCursor(cursor.rowPath, cursor.offset - 1),
        );
      } else {
        setCursor(
          MathCursor([
            ...cursor.rowPath,
            (itemIndex: cursor.offset - 1, slotIndex: slots.length - 1),
          ], slots.last.items.length),
        );
      }
      return;
    }

    if (cursor.rowPath.isEmpty) return;
    final step = cursor.rowPath.last;
    final parentPath = cursor.rowPath.sublist(0, cursor.rowPath.length - 1);
    final parentItem = _rowAt(parentPath).items[step.itemIndex];
    final slots = mathItemSlots(parentItem);

    // Move back into a filled previous slot before dismantling two-branch items.
    if (step.slotIndex > 0) {
      final prevSlot = slots[step.slotIndex - 1];
      final unwrapFraction =
          parentItem is FractionItem &&
          parentItem.numerator.isNotEmpty &&
          parentItem.denominator.isNotEmpty;
      final keepCurrent = parentItem is NthRootItem && prevSlot.isEmpty;
      final flattenTwoArg =
          parentItem is FunctionItem && slots[step.slotIndex].isEmpty;
      if (!unwrapFraction &&
          !keepCurrent &&
          !flattenTwoArg &&
          prevSlot.isNotEmpty) {
        setCursor(
          MathCursor([
            ...parentPath,
            (itemIndex: step.itemIndex, slotIndex: step.slotIndex - 1),
          ], prevSlot.items.length),
        );
        return;
      }
    }

    final rescued = _unwrapItem(parentItem);
    final int nextOffset;
    if (parentItem is FractionItem &&
        parentItem.numerator.isNotEmpty &&
        parentItem.denominator.isNotEmpty) {
      nextOffset = step.itemIndex + parentItem.numerator.items.length;
    } else if (step.slotIndex > 0 && rescued.isNotEmpty) {
      nextOffset = step.itemIndex + rescued.length;
    } else {
      nextOffset = step.itemIndex;
    }
    _spliceAt(
      path: parentPath,
      start: step.itemIndex,
      end: step.itemIndex + 1,
      inserted: rescued,
      nextCursor: MathCursor(parentPath, nextOffset),
    );
  }

  void clear() => _commit(MathRow(), const MathCursor([], 0), variables);

  void saveVariable(CustomFormulaVariable variable) {
    final index = variables.indexWhere((item) => item.varId == variable.varId);
    final next = variables.toList();
    if (index == -1) {
      if (next.length >= maxVariables) {
        throw const FormatException('每条公式最多定义 12 个变量。');
      }
      next.add(variable);
    } else {
      next[index] = variable;
    }
    _commit(document, cursor, next);
  }

  bool references(String id) {
    bool contains(MathRow row) => row.items.any(
      (item) =>
          (item is VariableItem && item.varId == id) ||
          mathItemSlots(item).any(contains),
    );
    return contains(document);
  }

  void deleteVariable(String id) {
    MathRow stripRow(MathRow row) {
      final kept = <MathItem>[];
      for (final item in row.items) {
        if (item is VariableItem && item.varId == id) continue;
        final slots = mathItemSlots(item);
        if (slots.isEmpty) {
          kept.add(item);
        } else {
          kept.add(
            mathItemWithSlots(item, [for (final s in slots) stripRow(s)]),
          );
        }
      }
      return MathRow(kept);
    }

    final nextDoc = stripRow(document);
    final targetRow = _rowAt(cursor.rowPath, nextDoc);
    final clampedOffset = cursor.offset.clamp(0, targetRow.items.length);
    _commit(
      nextDoc,
      MathCursor(cursor.rowPath, clampedOffset),
      variables.where((item) => item.varId != id).toList(),
    );
  }
}

String _containerNoun(MathItem item) => switch (item) {
  FractionItem() => '分式',
  PowerItem() => '幂次',
  SqrtItem() || NthRootItem() => '根式',
  FunctionItem(:final fn) => '${fn.label}()',
  ParenItem() => '括号',
  SymbolItem() || VariableItem() || ConstantItem() => '表达式',
};
