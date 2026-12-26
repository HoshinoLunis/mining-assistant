import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import 'calculator_page.dart' show showMemoBottomSheet;
import 'mining_widgets.dart';
import 'tool_favorite_button.dart';

class GeneralCalculatorPage extends ConsumerStatefulWidget {
  const GeneralCalculatorPage({
    super.key,
    this.isTabRoot = false,
    this.onViewHistory,
    this.onCreateFormula,
    this.onReturnToPreviousTool,
    this.returnToolTitle,
  });

  final bool isTabRoot;
  final VoidCallback? onViewHistory;
  final VoidCallback? onCreateFormula;
  final VoidCallback? onReturnToPreviousTool;
  final String? returnToolTitle;

  @override
  ConsumerState<GeneralCalculatorPage> createState() =>
      _GeneralCalculatorPageState();
}

class _GeneralCalculatorPageState extends ConsumerState<GeneralCalculatorPage> {
  static const _basicKeys = [
    ['C', '⌫', '%', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '−'],
    ['1', '2', '3', '+'],
    ['+/-', '0', '.', '='],
  ];
  static const _desktopLeftRows = [
    (section: 'tools', keys: ['AC', 'Ans', '(', ')']),
    (section: 'science', keys: ['sin', 'cos', 'tan']),
    (section: 'science', keys: ['rad', '√', 'x^y']),
    (section: 'science', keys: ['ln', 'lg', 'exp']),
    (section: 'science', keys: ['abs', 'π', 'e']),
  ];
  static const _scienceKeys = [
    ['sin', 'cos', 'tan', 'rad', '√'],
    ['ln', 'lg', 'exp', 'abs', 'x^y'],
    ['π', 'e', 'Ans', '(', ')'],
  ];
  static const _functions = {
    'sin',
    'cos',
    'tan',
    'rad',
    '√',
    'ln',
    'lg',
    'exp',
    'abs',
  };
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  final _focusNode = FocusNode(debugLabel: 'general-calculator-keys');
  bool _science = false;
  bool _showShortcuts = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKeyEvent);
    _focusNode.dispose();
    super.dispose();
  }

  GeneralCalculatorStore get _store =>
      ref.read(generalCalculatorProvider.notifier);

  void _press(String label) {
    final store = _store;
    switch (label) {
      case '=':
        store.confirm();
      case 'C':
        store.clear();
      case 'AC':
        store.reset();
      case '⌫':
        store.backspace();
      case '+/-':
        store.toggleSign();
      case 'x^y':
        store.enter('^');
      default:
        store.enter(_functions.contains(label) ? '$label(' : label);
    }
  }

  void _notify(String text) => _messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _copy(String result) async {
    try {
      await Clipboard.setData(ClipboardData(text: result));
      if (mounted) _notify('已复制结果');
    } on PlatformException {
      if (mounted) _notify('复制失败，请重试。');
    }
  }

  Future<void> _save() async {
    try {
      if (await _store.save() && mounted) _notify('已保存到试验历史');
    } catch (_) {
      if (mounted) _notify('保存失败，请重试。');
    }
  }

  Future<void> _editMemo(GeneralCalculatorState state) async {
    final revision = _store.revision;
    final memo = await showMemoBottomSheet(
      context,
      title: state.memo.isEmpty ? '添加试验备注' : '编辑试验备注',
      initialMemo: state.memo,
      subtitle: generalCalculatorTitle,
    );
    if (!mounted || memo == null) return;
    await _updateMemo(
      memo.trim(),
      revision,
      wasSaved: state.savedRecordId != null,
    );
  }

  Future<void> _updateMemo(
    String memo,
    int revision, {
    required bool wasSaved,
  }) async {
    try {
      final updated = await _store.updateMemo(memo, revision: revision);
      if (mounted && updated && wasSaved) {
        _notify(memo.isEmpty ? '已清除保存记录备注' : '已更新保存记录备注');
      }
    } catch (_) {
      if (mounted) _notify('备注更新失败，请重试。');
    }
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text ?? '';
      if (!mounted) return;
      if (text.trim().isEmpty) return;
      if (!_store.pasteExpression(text)) {
        _notify('剪贴板内容不是有效数值或算式');
      }
    } on PlatformException {
      if (mounted) _notify('读取剪贴板失败，请重试。');
    }
  }

  bool _isTextInputFocused() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    return focusContext.widget is EditableText;
  }

  bool _onHardwareKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }
    if (!mounted ||
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.of(context)?.isCurrent != true ||
        _isTextInputFocused()) {
      return false;
    }

    final hardware = HardwareKeyboard.instance;
    final ctrl = hardware.isControlPressed || hardware.isMetaPressed;
    final shift = hardware.isShiftPressed;
    final key = event.logicalKey;
    final session = ref.read(generalCalculatorProvider);

    if (ctrl) {
      if (key == LogicalKeyboardKey.keyC && session.calculation != null) {
        _copy(session.calculation!.display);
        return true;
      }
      if (key == LogicalKeyboardKey.keyV) {
        _pasteFromClipboard();
        return true;
      }
      if (key == LogicalKeyboardKey.keyS &&
          session.confirmed &&
          session.savedRecordId == null) {
        _save();
        return true;
      }
      if (key == LogicalKeyboardKey.keyM && session.calculation != null) {
        _editMemo(session);
        return true;
      }
      return false;
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _store.confirm();
      return true;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _store.backspace();
      return true;
    }
    if (key == LogicalKeyboardKey.delete) {
      _store.reset();
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (shift) {
        _store.reset();
      } else {
        _store.clear();
      }
      return true;
    }
    if (key == LogicalKeyboardKey.f9) {
      _store.toggleSign();
      return true;
    }

    final char = event.character;
    if (char != null && char.length == 1) {
      if (_applyChar(char)) return true;
    }

    if (shift) {
      final shifted = switch (key) {
        LogicalKeyboardKey.equal => '+',
        LogicalKeyboardKey.digit8 => '*',
        LogicalKeyboardKey.digit6 => '^',
        LogicalKeyboardKey.digit5 => '%',
        LogicalKeyboardKey.digit9 => '(',
        LogicalKeyboardKey.digit0 => ')',
        _ => null,
      };
      if (shifted != null) return _applyChar(shifted);
    }

    // Fallback by LogicalKeyboardKey (covers synthetic events without character).
    final mapped = switch (key) {
      LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0 => '0',
      LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => '1',
      LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => '2',
      LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => '3',
      LogicalKeyboardKey.digit4 || LogicalKeyboardKey.numpad4 => '4',
      LogicalKeyboardKey.digit5 || LogicalKeyboardKey.numpad5 => '5',
      LogicalKeyboardKey.digit6 || LogicalKeyboardKey.numpad6 => '6',
      LogicalKeyboardKey.digit7 || LogicalKeyboardKey.numpad7 => '7',
      LogicalKeyboardKey.digit8 || LogicalKeyboardKey.numpad8 => '8',
      LogicalKeyboardKey.digit9 || LogicalKeyboardKey.numpad9 => '9',
      LogicalKeyboardKey.period || LogicalKeyboardKey.numpadDecimal => '.',
      LogicalKeyboardKey.add || LogicalKeyboardKey.numpadAdd => '+',
      LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract => '-',
      LogicalKeyboardKey.asterisk || LogicalKeyboardKey.numpadMultiply => '*',
      LogicalKeyboardKey.slash || LogicalKeyboardKey.numpadDivide => '/',
      LogicalKeyboardKey.percent => '%',
      LogicalKeyboardKey.caret => '^',
      LogicalKeyboardKey.parenthesisLeft => '(',
      LogicalKeyboardKey.parenthesisRight => ')',
      LogicalKeyboardKey.equal || LogicalKeyboardKey.numpadEqual => '=',
      LogicalKeyboardKey.keyS when !shift => 's',
      LogicalKeyboardKey.keyC when !shift => 'c',
      LogicalKeyboardKey.keyT when !shift => 't',
      LogicalKeyboardKey.keyR when !shift => 'r',
      LogicalKeyboardKey.keyL when !shift => 'l',
      LogicalKeyboardKey.keyG when !shift => 'g',
      LogicalKeyboardKey.keyX when !shift => 'x',
      LogicalKeyboardKey.keyB when !shift => 'b',
      LogicalKeyboardKey.keyP when !shift => 'p',
      LogicalKeyboardKey.keyE when !shift => 'e',
      LogicalKeyboardKey.keyA when !shift => 'a',
      _ => null,
    };
    if (mapped != null) return _applyChar(mapped);
    return false;
  }

  bool _applyChar(String raw) {
    final ch = switch (raw) {
      '。' => '.',
      '（' => '(',
      '）' => ')',
      '＋' => '+',
      '－' => '-',
      _ => raw,
    };
    if (RegExp(r'^[0-9.]$').hasMatch(ch)) {
      _store.enter(ch);
      return true;
    }
    switch (ch) {
      case '+':
        _store.enter('+');
        return true;
      case '-':
      case '−':
        _store.enter('−');
        return true;
      case '*':
      case '×':
        _store.enter('×');
        return true;
      case '/':
      case '÷':
        _store.enter('÷');
        return true;
      case '%':
      case '^':
      case '(':
      case ')':
        _store.enter(ch);
        return true;
      case '=':
        _store.confirm();
        return true;
      case 's':
        _store.enter('sin(');
        return true;
      case 'c':
        _store.enter('cos(');
        return true;
      case 't':
        _store.enter('tan(');
        return true;
      case 'r':
        _store.enter('√(');
        return true;
      case 'l':
        _store.enter('ln(');
        return true;
      case 'g':
        _store.enter('lg(');
        return true;
      case 'x':
        _store.enter('exp(');
        return true;
      case 'b':
        _store.enter('abs(');
        return true;
      case 'p':
        _store.enter('π');
        return true;
      case 'e':
        _store.enter('e');
        return true;
      case 'a':
        _store.enter('Ans');
        return true;
      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(generalCalculatorProvider);
    final theme = Theme.of(context);
    final returnToPrevious = widget.onReturnToPreviousTool;
    final isWide = MediaQuery.sizeOf(context).width >= 840;
    return Focus(
      focusNode: _focusNode,
      child: ScaffoldMessenger(
        key: _messengerKey,
        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading:
                !widget.isTabRoot && returnToPrevious == null,
            leading: returnToPrevious == null
                ? null
                : IconButton(
                    key: const ValueKey('general-return-previous-tool'),
                    tooltip: widget.returnToolTitle != null
                        ? '返回${widget.returnToolTitle}'
                        : '返回上一个计算功能',
                    onPressed: returnToPrevious,
                    icon: const Icon(Icons.arrow_back),
                  ),
            titleSpacing: returnToPrevious == null ? null : 0,
            title: returnToPrevious == null
                ? const Text(generalCalculatorTitle)
                : InkWell(
                    onTap: returnToPrevious,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            generalCalculatorTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (widget.returnToolTitle case final title?)
                            Text(
                              '返回：$title',
                              key: const ValueKey('general-return-subtitle'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
            actions: [
              if (widget.onCreateFormula case final create?)
                TextButton.icon(
                  key: const ValueKey('create-custom-formula-calc'),
                  onPressed: create,
                  icon: const Icon(Icons.add),
                  label: const Text('新建公式'),
                ),
              const ToolFavoriteButton(
                identifier: generalCalculatorId,
                title: generalCalculatorTitle,
              ),
              if (widget.isTabRoot) const ThemeModeToggleButton(),
            ],
          ),
          body: SafeArea(
            top: false,
            bottom: !widget.isTabRoot,
            child: isWide
                ? _buildDesktopBody(session, theme)
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final keyHeight = _science
                          ? (constraints.maxHeight * .075).clamp(37.0, 96.0)
                          : (constraints.maxHeight * .12).clamp(48.0, 128.0);
                      final toolKeyHeight = (constraints.maxHeight * .062)
                          .clamp(34.0, 68.0);
                      final scienceKeyHeight = (constraints.maxHeight * .058)
                          .clamp(32.0, 64.0);
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 760),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  8,
                                  12,
                                  8,
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _buildDisplay(session, theme),
                                    const SizedBox(height: 6),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        _keyRow(
                                          [
                                            'AC',
                                            if (!_science) ...['Ans', '(', ')'],
                                            '科学',
                                          ],
                                          height: toolKeyHeight,
                                          section: 'tools',
                                        ),
                                        if (_science) ...[
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 4,
                                            ),
                                            child: Text(
                                              '三角函数默认弧度制，角度请用 rad() 转换',
                                              textAlign: TextAlign.center,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                            ),
                                          ),
                                          for (final row in _scienceKeys)
                                            _keyRow(
                                              row,
                                              height: scienceKeyHeight,
                                              section: 'science',
                                            ),
                                        ],
                                        const SizedBox(height: 4),
                                        for (final row in _basicKeys)
                                          _keyRow(
                                            row,
                                            height: keyHeight,
                                            section: 'main',
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopBody(GeneralCalculatorState session, ThemeData theme) {
    final colors = theme.colorScheme;
    return LayoutBuilder(
      key: const ValueKey('general-desktop-split'),
      builder: (context, outerConstraints) {
        final sideWidth = (outerConstraints.maxWidth * 0.32).clamp(
          280.0,
          380.0,
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildDisplay(session, theme, desktop: true),
                    const SizedBox(height: 8),
                    Text(
                      '三角函数默认弧度制，角度请用 rad() 转换',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, keypad) {
                          const rowCount = 5;
                          final groupGap = (keypad.maxWidth * 0.024).clamp(
                            10.0,
                            24.0,
                          );
                          final approxCellW = (keypad.maxWidth - groupGap) / 7;
                          final approxCellH = keypad.maxHeight / rowCount;
                          final cellGap =
                              (math.min(approxCellW, approxCellH) * 0.10).clamp(
                                5.0,
                                12.0,
                              );
                          final cellHeight =
                              ((keypad.maxHeight - cellGap * (rowCount - 1)) /
                                      rowCount)
                                  .clamp(36.0, 260.0);
                          final rightWidth =
                              (keypad.maxWidth - groupGap) * (4 / 7);
                          final cellWidth = ((rightWidth - cellGap * 3) / 4)
                              .clamp(44.0, 320.0);
                          final minSide = math.min(cellWidth, cellHeight);
                          final mainFontSize = (minSide * 0.34).clamp(
                            15.0,
                            32.0,
                          );
                          final scienceFontSize = (minSide * 0.25).clamp(
                            12.5,
                            24.0,
                          );
                          final toolsFontSize = (minSide * 0.23).clamp(
                            12.0,
                            22.0,
                          );
                          final radius = (minSide * 0.18).clamp(8.0, 18.0);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < rowCount; i++) ...[
                                if (i > 0) SizedBox(height: cellGap),
                                Expanded(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: _desktopKeyGroup(
                                          _desktopLeftRows[i].keys,
                                          section: _desktopLeftRows[i].section,
                                          gap: cellGap,
                                          radius: radius,
                                          fontSize:
                                              _desktopLeftRows[i].section ==
                                                  'tools'
                                              ? toolsFontSize
                                              : scienceFontSize,
                                        ),
                                      ),
                                      SizedBox(width: groupGap),
                                      Expanded(
                                        flex: 4,
                                        child: _desktopKeyGroup(
                                          _basicKeys[i],
                                          section: 'main',
                                          gap: cellGap,
                                          radius: radius,
                                          fontSize: mainFontSize,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            SizedBox(
              width: sideWidth,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '本次计算纸带',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (session.sessionHistory.isNotEmpty)
                          TextButton(
                            key: const ValueKey('general-clear-tape'),
                            onPressed: _store.clearSessionHistory,
                            child: const Text('清空'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: session.sessionHistory.isEmpty
                          ? const MiningEmptyPanel(
                              '按下 Enter 或 = 后，算式与结果会记录在这里，点击可回填。',
                            )
                          : ListView.separated(
                              itemCount: session.sessionHistory.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (context, index) {
                                final item = session.sessionHistory[index];
                                return Material(
                                  color: colors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(12),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    key: ValueKey('general-tape-$index'),
                                    onTap: () => _store.loadTokens(item.tokens),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            item.expression,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '= ${item.result}',
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 10),
                    MiningSurface(
                      color: colors.surfaceContainerLow,
                      child: ExpansionTile(
                        initiallyExpanded: _showShortcuts,
                        onExpansionChanged: (expanded) =>
                            setState(() => _showShortcuts = expanded),
                        shape: const Border(),
                        collapsedShape: const Border(),
                        title: Text(
                          '键盘快捷键速查',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          14,
                          0,
                          14,
                          12,
                        ),
                        children: const [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '数字/运算：0–9、.、+ - * / % ^ ( )（含小键盘与中文全角）\n'
                              '计算/编辑：Enter 或 = 确认 · Backspace 退格 · Esc 清除 · Delete 重置 · F9 取反\n'
                              '科学速录：s→sin  c→cos  t→tan  r→√  l→ln  g→lg  x→exp  b→abs  p→π  e→e  a→Ans\n'
                              '效率操作：Ctrl+C 复制 · Ctrl+V 粘贴 · Ctrl+S 保存 · Ctrl+M 备注',
                              style: TextStyle(fontSize: 12, height: 1.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _desktopKeyGroup(
    List<String> labels, {
    required String section,
    required double gap,
    required double radius,
    required double fontSize,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final main = section == 'main';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, label) in labels.indexed) ...[
          if (index > 0) SizedBox(width: gap),
          Expanded(
            child: FilledButton(
              key: ValueKey('general-$section-$label'),
              onPressed: () => _press(label),
              style: FilledButton.styleFrom(
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(radius),
                  side: switch (label) {
                    '=' || '÷' || '×' || '−' || '+' => BorderSide.none,
                    'C' || 'AC' || '⌫' || '%' => BorderSide.none,
                    _ when !main => BorderSide(
                      color: colors.outlineVariant.withValues(alpha: 0.45),
                    ),
                    _ => BorderSide.none,
                  },
                ),
                textStyle: (theme.textTheme.titleMedium ?? const TextStyle())
                    .copyWith(
                      fontSize: fontSize,
                      fontWeight: switch (label) {
                        '=' => FontWeight.w700,
                        '÷' ||
                        '×' ||
                        '−' ||
                        '+' ||
                        'C' ||
                        'AC' ||
                        '⌫' ||
                        '%' => FontWeight.w600,
                        _ when !main => FontWeight.w500,
                        _ => FontWeight.w600,
                      },
                    ),
                backgroundColor: switch (label) {
                  '=' => colors.primary,
                  '÷' || '×' || '−' || '+' => colors.primaryContainer,
                  'C' || 'AC' || '⌫' || '%' => colors.secondaryContainer,
                  _ when !main => colors.surfaceContainer,
                  _ => colors.surfaceContainerHigh,
                },
                foregroundColor: switch (label) {
                  '=' => colors.onPrimary,
                  '÷' || '×' || '−' || '+' => colors.onPrimaryContainer,
                  'C' || 'AC' || '⌫' || '%' => colors.onSecondaryContainer,
                  _ => colors.onSurface,
                },
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  semanticsLabel: _keySemanticLabel(label),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  String? _keySemanticLabel(String label) => switch (label) {
    'C' => '清除算式',
    'AC' => '清除全部',
    '⌫' => '删除上一项',
    '+/-' => '切换正负号',
    '科学' => _science ? '收起科学函数' : '展开科学函数',
    _ => null,
  };

  Widget _buildDisplay(
    GeneralCalculatorState session,
    ThemeData theme, {
    bool desktop = false,
  }) {
    final colors = theme.colorScheme;
    final result = session.calculation;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: desktop
            ? const EdgeInsets.fromLTRB(16, 10, 16, 8)
            : const EdgeInsets.fromLTRB(10, 6, 10, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    child: Text(
                      'Ans',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _scrollingText(
                    session.lastEquation ?? session.ansDisplay ?? '—',
                    key: const ValueKey('general-last-equation'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: desktop ? 6 : 3),
            Align(
              alignment: Alignment.centerRight,
              child: _scrollingText(
                session.expressionText.isEmpty ? '0' : session.expressionText,
                key: const ValueKey('general-expression'),
                style: desktop
                    ? theme.textTheme.headlineMedium
                    : theme.textTheme.headlineSmall,
                reverse: true,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: _scrollingText(
                session.error ?? result?.display ?? ' ',
                key: const ValueKey('general-result'),
                reverse: true,
                style:
                    (desktop
                            ? theme.textTheme.headlineSmall
                            : theme.textTheme.titleLarge)
                        ?.copyWith(
                          color: session.error != null
                              ? colors.error
                              : session.confirmed
                              ? colors.primary
                              : colors.onSurfaceVariant,
                          fontWeight: session.confirmed
                              ? FontWeight.w700
                              : null,
                        ),
              ),
            ),
            if (result != null) _actions(session, result),
          ],
        ),
      ),
    );
  }

  Widget _actions(GeneralCalculatorState session, GeneralCalculation result) {
    final saved = session.savedRecordId != null;
    final textStyle = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 36),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (session.memo.isNotEmpty)
          _scrollingText(
            '备注：${session.memo}',
            key: const ValueKey('general-memo-text'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        Wrap(
          spacing: 2,
          alignment: WrapAlignment.end,
          children: [
            TextButton(
              key: const ValueKey('general-copy'),
              style: textStyle,
              onPressed: () => _copy(result.display),
              child: const Text('复制'),
            ),
            TextButton(
              key: const ValueKey('general-memo'),
              style: textStyle,
              onPressed: session.writing ? null : () => _editMemo(session),
              child: const Text('备注'),
            ),
            if (session.memo.isNotEmpty)
              TextButton(
                key: const ValueKey('general-clear-memo'),
                style: textStyle,
                onPressed: session.writing
                    ? null
                    : () => _updateMemo('', _store.revision, wasSaved: saved),
                child: const Text('清备注'),
              ),
            FilledButton.tonal(
              key: const ValueKey('general-save'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: session.confirmed && !saved && !session.writing
                  ? _save
                  : null,
              child: Text(saved ? '已保存' : '保存记录'),
            ),
            if (saved && widget.onViewHistory != null)
              TextButton(
                key: const ValueKey('general-history'),
                style: textStyle,
                onPressed: widget.onViewHistory,
                child: const Text('查看历史'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _scrollingText(
    String value, {
    required Key key,
    TextStyle? style,
    bool reverse = false,
  }) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    reverse: reverse,
    primary: false,
    child: Text(
      value,
      key: key,
      maxLines: 1,
      style: style?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );

  Widget _keyRow(
    List<String> labels, {
    required double height,
    required String section,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final main = section == 'main';
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          for (final (index, label) in labels.indexed) ...[
            if (index > 0) const SizedBox(width: 4),
            Expanded(
              child: FilledButton(
                key: ValueKey('general-$section-$label'),
                onPressed: label == '科学'
                    ? () => setState(() => _science = !_science)
                    : () => _press(label),
                style: FilledButton.styleFrom(
                  minimumSize: Size(0, height),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(main ? 12 : 8),
                  ),
                  textStyle: main ? theme.textTheme.titleMedium : null,
                  backgroundColor: switch (label) {
                    '=' => colors.primary,
                    '科学' when _science => colors.tertiaryContainer,
                    '÷' || '×' || '−' || '+' => colors.primaryContainer,
                    _ => colors.surfaceContainerHigh,
                  },
                  foregroundColor: switch (label) {
                    '=' => colors.onPrimary,
                    '科学' when _science => colors.onTertiaryContainer,
                    '÷' || '×' || '−' || '+' => colors.onPrimaryContainer,
                    _ => colors.onSurface,
                  },
                ),
                child: Text(label, semanticsLabel: _keySemanticLabel(label)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
