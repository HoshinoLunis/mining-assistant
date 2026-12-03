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
  bool _science = false;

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

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(generalCalculatorProvider);
    final theme = Theme.of(context);
    final returnToPrevious = widget.onReturnToPreviousTool;
    return ScaffoldMessenger(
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
          child: LayoutBuilder(
            builder: (context, constraints) {
              final keyHeight = _science
                  ? (constraints.maxHeight * .075).clamp(37.0, 56.0)
                  : (constraints.maxHeight * .12).clamp(48.0, 72.0);
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildDisplay(session, theme),
                        const SizedBox(height: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _keyRow(
                              [
                                'AC',
                                if (!_science) ...['Ans', '(', ')'],
                                '科学',
                              ],
                              height: 34,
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
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              for (final row in _scienceKeys)
                                _keyRow(row, height: 32, section: 'science'),
                            ],
                            const SizedBox(height: 4),
                            for (final row in _basicKeys)
                              _keyRow(row, height: keyHeight, section: 'main'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDisplay(GeneralCalculatorState session, ThemeData theme) {
    final colors = theme.colorScheme;
    final result = session.calculation;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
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
            const SizedBox(height: 3),
            Align(
              alignment: Alignment.centerRight,
              child: _scrollingText(
                session.expressionText.isEmpty ? '0' : session.expressionText,
                key: const ValueKey('general-expression'),
                style: theme.textTheme.headlineSmall,
                reverse: true,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: _scrollingText(
                session.error ?? result?.display ?? ' ',
                key: const ValueKey('general-result'),
                reverse: true,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: session.error != null
                      ? colors.error
                      : session.confirmed
                      ? colors.primary
                      : colors.onSurfaceVariant,
                  fontWeight: session.confirmed ? FontWeight.w700 : null,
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
                child: Text(
                  label,
                  semanticsLabel: switch (label) {
                    'C' => '清除算式',
                    'AC' => '清除全部',
                    '⌫' => '删除上一项',
                    '+/-' => '切换正负号',
                    '科学' => _science ? '收起科学函数' : '展开科学函数',
                    _ => null,
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
