import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import 'formula_math_model.dart';

/// Renders an AST directly. Supplying [onSelect] enables node editing.
class FormulaMathCanvas extends StatelessWidget {
  const FormulaMathCanvas({
    super.key,
    required this.root,
    this.variables = const [],
    this.resultLabel,
    this.selectedPath = const [],
    this.onSelect,
    this.maxHeight = 180,
  });

  final ExprNode root;
  final List<CustomFormulaVariable> variables;
  final String? resultLabel;
  final List<int> selectedPath;
  final ValueChanged<List<int>>? onSelect;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final layout = _FormulaLayout(
      Theme.of(context).colorScheme,
      {for (final variable in variables) variable.varId: variable.label},
      selectedPath.join('.'),
      onSelect,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        primary: false,
        child: SingleChildScrollView(
          primary: false,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (resultLabel case final label? when label.isNotEmpty)
                layout.text('$label = ', 20),
              layout.node(root, const [], 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _FormulaLayout {
  _FormulaLayout(this.colors, this.labels, this.selection, this.onSelect);

  final ColorScheme colors;
  final Map<String, String> labels;
  final String selection;
  final ValueChanged<List<int>>? onSelect;

  Widget text(String value, double size) => Text(
    value,
    style: TextStyle(fontSize: size, color: colors.onSurface),
  );

  Widget node(ExprNode value, List<int> path, double size) {
    final pathKey = path.join('.');
    final focused = onSelect != null && selection == pathKey;
    final small = math.max(12.0, size * .78);
    Widget child(ExprNode child, int index, [double? font]) =>
        node(child, [...path, index], font ?? size);
    final Widget content = switch (value) {
      NumberLiteralNode(:final raw) => text(raw, size),
      ConstantNode(:final constant) => text(constant.label, size),
      VariableRefNode(:final varId) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: colors.secondaryContainer,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          child: Text(
            labels[varId] ?? '变量',
            style: TextStyle(
              fontSize: size,
              color: colors.onSecondaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      PlaceholderNode() => CustomPaint(
        painter: _SlotPainter(focused ? colors.primary : colors.outline),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: text('□', size),
        ),
      ),
      GroupNode(:final inner) => _parens(child(inner, 0)),
      UnaryNode(:final op, :final operand) => _inline([
        if (op == UnaryOp.negate) text('−', size),
        if (operand is BinaryNode &&
            operand.op != BinaryOp.fraction &&
            (op == UnaryOp.percent || operand.op != BinaryOp.pow))
          _parens(child(operand, 0))
        else
          child(operand, 0),
        if (op == UnaryOp.percent) text('%', size),
      ]),
      BinaryNode(op: BinaryOp.fraction, :final left, :final right) =>
        IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: child(left, 0, small)),
              Container(height: 1.25, color: colors.onSurface),
              Center(child: child(right, 1, small)),
            ],
          ),
        ),
      BinaryNode(op: BinaryOp.pow, :final left, :final right) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: size * .32),
            child: _powerBaseNeedsBrackets(left)
                ? _parens(child(left, 0))
                : child(left, 0),
          ),
          child(right, 1, small),
        ],
      ),
      BinaryNode(:final op, :final left, :final right) => _inline([
        _binaryChild(left, op, child(left, 0), right: false),
        text(' ${op.label} ', size),
        _binaryChild(right, op, child(right, 1), right: true),
      ]),
      FunctionCallNode(fn: MathFunction.sqrt, :final args) => _radical(
        child(args.single, 0),
        null,
      ),
      FunctionCallNode(fn: MathFunction.nthRoot, :final args) => _radical(
        child(args[1], 1),
        child(args[0], 0, small),
      ),
      FunctionCallNode(:final fn, :final args) => _inline([
        text(fn.label, size),
        _parens(
          _inline([
            for (final (index, arg) in args.indexed) ...[
              if (index > 0) text(', ', size),
              child(arg, index),
            ],
          ]),
        ),
      ]),
    };
    if (onSelect == null) return content;
    final isComposite = switch (value) {
      BinaryNode() || UnaryNode() || GroupNode() || FunctionCallNode() => true,
      _ => false,
    };
    return GestureDetector(
      key: ValueKey('formula-node-$pathKey'),
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelect!(path),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: focused
              ? colors.primaryContainer.withValues(alpha: .54)
              : null,
          borderRadius: BorderRadius.circular(5),
          border: focused ? Border.all(color: colors.primary) : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
          child: focused && isComposite
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    content,
                    Container(
                      key: const ValueKey('formula-cursor-caret'),
                      width: 2,
                      height: math.max(18.0, size * 1.15),
                      margin: const EdgeInsets.only(left: 2),
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ],
                )
              : content,
        ),
      ),
    );
  }

  Widget _inline(List<Widget> children) =>
      Row(mainAxisSize: MainAxisSize.min, children: children);

  bool _powerBaseNeedsBrackets(ExprNode base) => switch (base) {
    BinaryNode() || UnaryNode() => true,
    NumberLiteralNode(:final raw) =>
      raw.trimLeft().startsWith('-') || raw.trimLeft().startsWith('+'),
    _ => false,
  };

  Widget _binaryChild(
    ExprNode value,
    BinaryOp parent,
    Widget child, {
    required bool right,
  }) {
    if (value is! BinaryNode ||
        value.op == BinaryOp.fraction ||
        value.op == BinaryOp.pow) {
      return child;
    }
    final parentTight = parent == BinaryOp.mul || parent == BinaryOp.div;
    final childTight = value.op == BinaryOp.mul || value.op == BinaryOp.div;
    final needsBrackets =
        (parentTight && !childTight) || (right && parentTight == childTight);
    return needsBrackets ? _parens(child) : child;
  }

  Widget _parens(Widget child) => _buildParens(colors.onSurface, child);

  Widget _radical(Widget radicand, Widget? exponent) =>
      _buildRadical(colors.onSurface, radicand, exponent);
}

/// Interactive linear-block math canvas with precise between-item caret placement.
class FormulaEditCanvas extends StatelessWidget {
  const FormulaEditCanvas({
    super.key,
    required this.document,
    required this.cursor,
    this.variables = const [],
    this.resultLabel,
    required this.onCursorChanged,
    this.maxHeight = 145,
  });

  final MathRow document;
  final MathCursor cursor;
  final List<CustomFormulaVariable> variables;
  final String? resultLabel;
  final ValueChanged<MathCursor> onCursorChanged;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final layout = _EditLayout(
      Theme.of(context).colorScheme,
      {for (final variable in variables) variable.varId: variable.label},
      cursor,
      onCursorChanged,
    );
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        key: const ValueKey('formula-canvas-area'),
        behavior: HitTestBehavior.translucent,
        onTapUp: (details) {
          final box = context.findRenderObject() as RenderBox?;
          final width = box?.size.width ?? 0;
          if (width > 0 && details.localPosition.dx < 20) {
            onCursorChanged(const MathCursor([], 0));
          } else {
            onCursorChanged(MathCursor(const [], document.items.length));
          }
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight, minHeight: 56),
          child: SingleChildScrollView(
            primary: false,
            child: SingleChildScrollView(
              primary: false,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (resultLabel case final label? when label.isNotEmpty)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onCursorChanged(const MathCursor([], 0)),
                      child: layout.plainText('$label = ', 20),
                    ),
                  GestureDetector(
                    key: const ValueKey('formula-tap-start'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onCursorChanged(const MathCursor([], 0)),
                    child: const SizedBox(width: 14, height: 32),
                  ),
                  layout.row(document, const [], 20),
                  GestureDetector(
                    key: const ValueKey('formula-tap-end'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onCursorChanged(
                      MathCursor(const [], document.items.length),
                    ),
                    child: const SizedBox(width: 48, height: 32),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditLayout {
  _EditLayout(this.colors, this.labels, this.cursor, this.onCursorChanged);

  final ColorScheme colors;
  final Map<String, String> labels;
  final MathCursor cursor;
  final ValueChanged<MathCursor> onCursorChanged;

  Widget plainText(String value, double size) => Text(
    value,
    style: TextStyle(fontSize: size, color: colors.onSurface),
  );

  bool _rowEquals(List<MathSlotStep> a, List<MathSlotStep> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  bool _cursorInsideContainer(List<MathSlotStep> rowPath, int itemIndex) =>
      cursor.rowPath.length > rowPath.length &&
      _rowEquals(cursor.rowPath.sublist(0, rowPath.length), rowPath) &&
      cursor.rowPath[rowPath.length].itemIndex == itemIndex;

  Widget _caret(double size) => Builder(
    builder: (context) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final position = Scrollable.of(context, axis: Axis.horizontal).position;
        final caret = context.findRenderObject()!;
        for (final policy in [
          ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ]) {
          position.ensureVisible(caret, alignmentPolicy: policy);
        }
      });
      return Container(
        key: const ValueKey('formula-cursor-caret'),
        width: 2,
        height: math.max(18.0, size * 1.15),
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: BorderRadius.circular(1),
        ),
      );
    },
  );

  Widget row(MathRow row, List<MathSlotStep> rowPath, double size) {
    final activeRow = _rowEquals(cursor.rowPath, rowPath);
    if (row.isEmpty) {
      return GestureDetector(
        key: ValueKey('formula-slot-${_pathKey(rowPath)}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onCursorChanged(MathCursor(rowPath, 0)),
        child: CustomPaint(
          painter: _SlotPainter(activeRow ? colors.primary : colors.outline),
          child: Container(
            decoration: activeRow
                ? BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: .32),
                    borderRadius: BorderRadius.circular(5),
                  )
                : null,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [if (activeRow) _caret(size), plainText('□', size)],
            ),
          ),
        ),
      );
    }

    final children = <Widget>[];
    final caret = activeRow ? cursor.offset : -1;
    var i = 0;
    while (i < row.items.length) {
      if (i == caret) children.add(_caret(size));
      final start = i;
      final item = row.items[i++];
      if (item is! SymbolItem || !isNumericSymbol(item.symbol)) {
        children.add(_item(row, item, rowPath, start, size));
        continue;
      }
      final digits = StringBuffer(item.symbol);
      while (i < row.items.length && i != caret) {
        final next = row.items[i];
        if (next is! SymbolItem || !isNumericSymbol(next.symbol)) break;
        digits.write(next.symbol);
        i++;
      }
      children.add(_number(digits.toString(), rowPath, start, size));
    }
    if (i == caret) children.add(_caret(size));
    return Row(mainAxisSize: MainAxisSize.min, children: children);
  }

  // Hit-test the rendered run, including the active font and text scale.
  Widget _number(
    String digits,
    List<MathSlotStep> path,
    int start,
    double size,
  ) {
    final key = GlobalKey();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        final paragraph =
            key.currentContext!.findRenderObject()! as RenderParagraph;
        final position = paragraph.getPositionForOffset(
          paragraph.globalToLocal(details.globalPosition),
        );
        onCursorChanged(MathCursor(path, start + position.offset));
      },
      child: Text(
        digits,
        key: key,
        textDirection: TextDirection.ltr,
        style: TextStyle(fontSize: size, color: colors.onSurface),
      ),
    );
  }

  String _pathKey(List<MathSlotStep> path) =>
      path.map((step) => '${step.itemIndex}:${step.slotIndex}').join('.');

  Widget _wrapAtomicTap(
    List<MathSlotStep> rowPath,
    int index,
    Widget child,
  ) => Builder(
    builder: (context) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        final width = context.size?.width ?? 0;
        final placeRight = width > 0 && details.localPosition.dx >= width / 2;
        onCursorChanged(MathCursor(rowPath, placeRight ? index + 1 : index));
      },
      child: child,
    ),
  );

  Widget _item(
    MathRow parentRow,
    MathItem item,
    List<MathSlotStep> rowPath,
    int index,
    double size,
  ) {
    final small = math.max(12.0, size * .78);
    List<MathSlotStep> slotPath(int slotIndex) => [
      ...rowPath,
      (itemIndex: index, slotIndex: slotIndex),
    ];

    Widget? containerHighlight(Widget child) {
      if (!_cursorInsideContainer(rowPath, index)) return child;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: colors.primaryContainer.withValues(alpha: .28),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: colors.primary.withValues(alpha: .65)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
          child: child,
        ),
      );
    }

    switch (item) {
      case SymbolItem(:final symbol):
        final isInfix =
            symbol == '+' || symbol == '−' || symbol == '×' || symbol == '÷';
        final prevIsInfix =
            index > 0 &&
            parentRow.items[index - 1] is SymbolItem &&
            const {
              '+',
              '−',
              '×',
              '÷',
            }.contains((parentRow.items[index - 1] as SymbolItem).symbol);
        final isUnaryNegate = symbol == '−' && (index == 0 || prevIsInfix);
        final pad = (isInfix && !isUnaryNegate)
            ? const EdgeInsets.symmetric(horizontal: 3)
            : EdgeInsets.zero;
        return _wrapAtomicTap(
          rowPath,
          index,
          Padding(padding: pad, child: plainText(symbol, size)),
        );
      case VariableItem(:final varId):
        return _wrapAtomicTap(
          rowPath,
          index,
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: colors.secondaryContainer,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              child: Text(
                labels[varId] ?? '变量',
                style: TextStyle(
                  fontSize: size,
                  color: colors.onSecondaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        );
      case ConstantItem(:final constant):
        return _wrapAtomicTap(rowPath, index, plainText(constant.label, size));
      case FractionItem(:final numerator, :final denominator):
        Widget fracSlot(MathRow slotRow, int slotIndex) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onCursorChanged(
            MathCursor(slotPath(slotIndex), slotRow.items.length),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 28, minHeight: 20),
            child: Center(child: row(slotRow, slotPath(slotIndex), small)),
          ),
        );
        return containerHighlight(
          IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                fracSlot(numerator, 0),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onCursorChanged(MathCursor(rowPath, index + 1)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Container(height: 1.25, color: colors.onSurface),
                  ),
                ),
                fracSlot(denominator, 1),
              ],
            ),
          ),
        )!;
      case PowerItem(:final base, :final exponent):
        return containerHighlight(
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    onCursorChanged(MathCursor(slotPath(0), base.items.length)),
                child: Padding(
                  padding: EdgeInsets.only(top: size * .32),
                  child: row(base, slotPath(0), size),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onCursorChanged(
                  MathCursor(slotPath(1), exponent.items.length),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: row(exponent, slotPath(1), small),
                ),
              ),
            ],
          ),
        )!;
      case ParenItem(:final inner):
        return containerHighlight(
          _buildParens(
            colors.onSurface,
            row(inner, slotPath(0), size),
            onTapLeft: () => onCursorChanged(MathCursor(rowPath, index)),
            onTapRight: () => onCursorChanged(MathCursor(rowPath, index + 1)),
          ),
        )!;
      case SqrtItem(:final radicand):
        return containerHighlight(
          _buildRadical(
            colors.onSurface,
            row(radicand, slotPath(0), size),
            null,
            onTapLeft: () => onCursorChanged(MathCursor(rowPath, index)),
          ),
        )!;
      case NthRootItem(:final indexRow, :final radicand):
        return containerHighlight(
          _buildRadical(
            colors.onSurface,
            row(radicand, slotPath(1), size),
            row(indexRow, slotPath(0), small),
            onTapLeft: () => onCursorChanged(MathCursor(rowPath, index)),
          ),
        )!;
      case FunctionItem(:final fn, :final args):
        return containerHighlight(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _wrapAtomicTap(rowPath, index, plainText(fn.label, size)),
              _buildParens(
                colors.onSurface,
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var slot = 0; slot < args.length; slot++) ...[
                      if (slot > 0)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (details) {
                            final placeNext = details.localPosition.dx >= 6;
                            onCursorChanged(
                              placeNext
                                  ? MathCursor(slotPath(slot), 0)
                                  : MathCursor(
                                      slotPath(slot - 1),
                                      args[slot - 1].items.length,
                                    ),
                            );
                          },
                          child: plainText(', ', size),
                        ),
                      row(args[slot], slotPath(slot), size),
                    ],
                  ],
                ),
                onTapRight: () =>
                    onCursorChanged(MathCursor(rowPath, index + 1)),
              ),
            ],
          ),
        )!;
    }
  }
}

Widget _buildParens(
  Color color,
  Widget child, {
  VoidCallback? onTapLeft,
  VoidCallback? onTapRight,
}) {
  Widget bracket(bool right, VoidCallback? onTap) {
    final painted = CustomPaint(
      size: const Size(8, 0),
      painter: _BracketPainter(color, right),
    );
    if (onTap == null) return painted;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: painted,
    );
  }

  return IntrinsicHeight(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [bracket(false, onTapLeft), child, bracket(true, onTapRight)],
    ),
  );
}

Widget _buildRadical(
  Color color,
  Widget radicand,
  Widget? exponent, {
  VoidCallback? onTapLeft,
}) => Row(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    ?exponent,
    CustomPaint(
      painter: _RadicalPainter(color),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 5, 2, 1),
            child: radicand,
          ),
          if (onTapLeft != null)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 15,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTapLeft,
              ),
            ),
        ],
      ),
    ),
  ],
);

class _RadicalPainter extends CustomPainter {
  const _RadicalPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(1, size.height * .58)
      ..lineTo(4, size.height * .49)
      ..lineTo(8, size.height - 2)
      ..lineTo(14, 2)
      ..lineTo(size.width, 2);
    canvas.drawPath(path, _line(color));
  }

  @override
  bool shouldRepaint(_RadicalPainter oldDelegate) => oldDelegate.color != color;
}

class _BracketPainter extends CustomPainter {
  const _BracketPainter(this.color, this.right);
  final Color color;
  final bool right;

  @override
  void paint(Canvas canvas, Size size) {
    final start = right ? 1.0 : size.width - 1;
    final outer = right ? size.width + 1 : -1.0;
    final path = Path()
      ..moveTo(start, 1)
      ..quadraticBezierTo(outer, size.height / 2, start, size.height - 1);
    canvas.drawPath(path, _line(color));
  }

  @override
  bool shouldRepaint(_BracketPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.right != right;
}

class _SlotPainter extends CustomPainter {
  const _SlotPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final border = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.8),
          const Radius.circular(5),
        ),
      );
    final paint = _line(color);
    for (final metric in border.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += 6) {
        canvas.drawPath(
          metric.extractPath(start, math.min(start + 3, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SlotPainter oldDelegate) => oldDelegate.color != color;
}

Paint _line(Color color) => Paint()
  ..color = color
  ..strokeWidth = 1.25
  ..strokeJoin = StrokeJoin.round
  ..style = PaintingStyle.stroke;
