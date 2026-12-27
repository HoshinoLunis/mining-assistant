import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import '../application/batch_balance_snapshot.dart';
import '../application/custom_formula_snapshot.dart';
import '../application/record_repository.dart';
import 'batch_balance_table.dart';
import 'batch_comparison_page.dart';
import 'batch_export_dialog.dart';
import 'calculator_catalog.dart';
import 'calculator_page.dart';
import 'copy_result_button.dart';
import 'custom_formula_runner_page.dart';
import 'formula_math_canvas.dart';
import 'general_calculator_page.dart';
import 'mining_widgets.dart';
import 'result_format.dart';

part 'history_paging.dart';
part 'history_detail.dart';
part 'history_record_tile.dart';

final historyRecordsProvider =
    StreamProvider.autoDispose<List<SavedCalculation>>(
      (ref) => ref.watch(recordRepositoryProvider).watchAll(),
    );

typedef OpenSavedCalculation = void Function(
  BuildContext context,
  CalculationSnapshot snapshot,
);

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({
    super.key,
    this.onReuse,
    this.onBrowse,
    this.searchFocusNode,
  });

  final OpenSavedCalculation? onReuse;
  final VoidCallback? onBrowse;
  final FocusNode? searchFocusNode;

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

enum _HistoryTab {
  regular('常规记录'),
  batch('批次试验');

  const _HistoryTab(this.label);
  final String label;
}

const _batchFormulaId = 'batch_test_balance';

class _HistoryPageState extends ConsumerState<HistoryPage> {
  void _openSnapshot(BuildContext context, CalculationSnapshot snapshot) {
    final Widget page;
    if (snapshot.formulaId == generalCalculatorId) {
      if (!ref.read(generalCalculatorProvider.notifier).restore(snapshot)) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('无法恢复这条记录的算式。')));
        return;
      }
      page = const GeneralCalculatorPage();
    } else if (readFrozenCustomFormula(snapshot) case final frozen?) {
      page = CustomFormulaRunnerPage(frozen.formula, initialSnapshot: snapshot);
    } else if (calculatorForId(snapshot.formulaId) case final calculator?) {
      page = CalculatorPage(calculator, initialSnapshot: snapshot);
    } else {
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  final _search = TextEditingController();
  final _textCache = <int, _HistoryText>{};
  final _selectedBatchIds = <int>{};
  _HistoryTab _tab = _HistoryTab.regular;
  bool _multiSelect = false;
  int? _selectedRecordId;
  _HistoryScan? _scan;
  _HistoryScan? _otherScan;
  int _otherMatchCount = 0;
  List<SavedCalculation> _matches = [];
  bool _loading = false;
  bool _failed = false;
  String? _toolId;

  @override
  void dispose() {
    _scan?.cancelled = true;
    _otherScan?.cancelled = true;
    _search.dispose();
    super.dispose();
  }

  void _clearFilters() => setState(() {
    _toolId = null;
    _search.clear();
    _otherMatchCount = 0;
  });

  void _switchTab(_HistoryTab next) {
    if (_tab == next) return;
    setState(() {
      _tab = next;
      _toolId = null;
      _multiSelect = false;
      _selectedBatchIds.clear();
      _selectedRecordId = null;
      _matches = [];
      _otherMatchCount = 0;
    });
  }

  Future<List<SavedCalculation>> _selectedBatches(_HistoryIndex index) async {
    final ids = _selectedBatchIds.toList();
    final loaded = <SavedCalculation>[];
    final missing = <int>[];
    for (final id in ids) {
      if (index.records[id] case final rec?) {
        loaded.add(rec);
      } else {
        missing.add(id);
      }
    }
    if (missing.isNotEmpty && index.repository != null) {
      loaded.addAll(await index.repository!.readHistoryRecords(missing));
    }
    loaded.sort((a, b) {
      final time = b.snapshot.calculatedAt.compareTo(a.snapshot.calculatedAt);
      return time != 0 ? time : b.id.compareTo(a.id);
    });
    return loaded;
  }

  Future<void> _openComparison(_HistoryIndex index) async {
    final loaded = await _selectedBatches(index);
    if (!mounted || loaded.length < 2) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BatchComparisonPage(records: loaded),
      ),
    );
  }

  Future<void> _exportSelectedBatches(_HistoryIndex index) async {
    final loaded = await _selectedBatches(index);
    if (!mounted || loaded.isEmpty) return;
    final items = <BatchExportItem>[
      for (final rec in loaded)
        if (decodeBatchBalanceReport(rec.snapshot) case final report?)
          BatchExportItem(
            title: '批次 #${rec.id}',
            calculatedAt: rec.snapshot.calculatedAt,
            memo: rec.snapshot.memo,
            report: report,
          ),
    ];
    if (items.isEmpty) return;
    await exportBatchXlsxDialog(
      context,
      ref.read(formulaFileServiceProvider),
      items,
    );
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(_historyIndexProvider);
    ref.listen(_historyIndexProvider, (_, next) {
      final index = next.asData?.value;
      if (index == null) return;
      if (index.keys.isEmpty) {
        _scan?.cancelled = true;
        _otherScan?.cancelled = true;
        _scan = null;
        _otherScan = null;
        _matches = [];
        _otherMatchCount = 0;
        _selectedBatchIds.clear();
        _multiSelect = false;
        _textCache.clear();
        _clearFilters();
      } else {
        final liveIds = {for (final k in index.keys) k.id};
        _selectedBatchIds.removeWhere((id) => !liveIds.contains(id));
        if (_selectedRecordId != null && !liveIds.contains(_selectedRecordId)) {
          _selectedRecordId = null;
        }
        if (!index.tools.containsKey(_toolId)) {
          _toolId = null;
        }
      }
    });
    final indexData = history.asData?.value;
    final isWide = MediaQuery.sizeOf(context).width >= 960;
    final listBody = CustomScrollView(
      slivers: [
        const SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 12),
          sliver: SliverToBoxAdapter(child: MiningHeading('计算历史')),
        ),
        history.when(
          loading: () => const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
          error: (_, _) => SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('读取计算历史失败。'),
                  TextButton(
                    onPressed: () {
                      if (ref.read(recordRepositoryProvider)
                          is PagedRecordRepository) {
                        ref.invalidate(_pagedHistoryProvider);
                      } else {
                        ref.invalidate(historyRecordsProvider);
                      }
                    },
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          ),
          data: (index) => _historyContent(index, isWide: isWide),
        ),
      ],
    );
    final selectedRecord = isWide && _matches.isNotEmpty
        ? (_matches.where((r) => r.id == _selectedRecordId).firstOrNull ??
              _matches.first)
        : null;
    return Scaffold(
      appBar: miningBrandBar(),
      body: SafeArea(
        top: false,
        bottom: false,
        child: isWide
            ? Row(
                key: const ValueKey('history-desktop-split'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 44, child: listBody),
                  const VerticalDivider(width: 1),
                  Expanded(
                    flex: 56,
                    child: selectedRecord == null
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: MiningEmptyPanel(
                                '在左侧选择一条计算记录，可在此查看详情、步骤与导出。',
                              ),
                            ),
                          )
                        : _HistoryDetailBody(
                            selectedRecord,
                            onReuse: widget.onReuse ?? _openSnapshot,
                            embedded: true,
                          ),
                  ),
                ],
              )
            : listBody,
      ),
      bottomNavigationBar:
          _tab == _HistoryTab.batch && _multiSelect && indexData != null
          ? SafeArea(
              top: false,
              child: Material(
                elevation: 3,
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Text('已选 ${_selectedBatchIds.length} 组批次'),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            key: const ValueKey('batch-multi-export'),
                            onPressed: _selectedBatchIds.isEmpty
                                ? null
                                : () => _exportSelectedBatches(indexData),
                            icon: const Icon(
                              Icons.table_view_rounded,
                              size: 17,
                            ),
                            label: const Text('导出 .xlsx'),
                          ),
                          FilledButton.icon(
                            key: const ValueKey('batch-multi-compare'),
                            onPressed: _selectedBatchIds.length < 2
                                ? null
                                : () => _openComparison(indexData),
                            icon: const Icon(Icons.compare_rounded, size: 17),
                            label: const Text('对比校核'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Future<void> _load(_HistoryScan scan) async {
    final replace = scan.offset == 0;
    _loading = true;
    _failed = false;
    try {
      final page = await scan.next(
        replace ? math.max(_matches.length, _pageSize) : _pageSize,
      );
      if (!mounted || scan.cancelled) return;
      setState(() {
        _matches = replace ? page : [..._matches, ...page];
        _loading = false;
      });
    } catch (_) {
      if (!mounted || scan.cancelled) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _checkOtherTab(_HistoryScan otherScan) async {
    try {
      // Probe one past a page so a bounded search never claims an exact total.
      final hits = await otherScan.next(_pageSize + 1);
      if (!mounted || otherScan.cancelled) return;
      final count = hits.length;
      if (count != _otherMatchCount) {
        setState(() => _otherMatchCount = count);
      }
    } catch (_) {
      // Ignore background cross-tab probe errors.
    }
  }

  Widget _historyContent(_HistoryIndex index, {bool isWide = false}) {
    if (index.keys.isEmpty) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverToBoxAdapter(
          child: MiningEmptyPanel(
            '暂无计算记录。保存计算结果后，可以在这里查看。',
            action: widget.onBrowse == null
                ? null
                : FilledButton.tonal(
                    onPressed: widget.onBrowse,
                    child: const Text('浏览分类'),
                  ),
          ),
        ),
      );
    }

    final isBatchTab = _tab == _HistoryTab.batch;
    final tabKeys = isBatchTab ? index.batchKeys : index.regularKeys;
    final otherKeys = isBatchTab ? index.regularKeys : index.batchKeys;
    final tools = isBatchTab ? const <String, String>{} : index.regularTools;
    final query = _search.text.trim().toLowerCase();
    final activeTool = isBatchTab ? null : _toolId;
    final places = {
      if (query.isNotEmpty)
        for (final id in index.tools.keys)
          if (activeTool == null || activeTool == id)
            id: ref.watch(storedCalculatorDecimalPlacesProvider(id)),
    };
    final previous = _scan;
    final sameFilter =
        previous != null &&
        previous.tool == activeTool &&
        previous.query == query &&
        previous.batchOnly == isBatchTab;
    if (!sameFilter ||
        previous.index != index ||
        !mapEquals(previous.places, places)) {
      previous?.cancelled = true;
      _otherScan?.cancelled = true;
      if (previous?.index != index && _textCache.isNotEmpty) {
        final live = {for (final key in index.keys) key.id};
        _textCache.removeWhere((id, _) => !live.contains(id));
      }
      // Appending characters can only narrow a completed search. A partially
      // scanned page, edited memo or changed precision needs a fresh scan.
      final narrow =
          previous != null &&
          previous.index == index &&
          previous.batchOnly == isBatchTab &&
          previous.tool == activeTool &&
          previous.query.isNotEmpty &&
          query.startsWith(previous.query) &&
          mapEquals(previous.places, places) &&
          !previous.hasMore &&
          !_loading &&
          !_failed;
      final scan = _scan = _HistoryScan(
        index,
        query,
        activeTool,
        places,
        _textCache,
        batchOnly: isBatchTab,
        candidates: narrow ? _matches : null,
      );
      if (!sameFilter) _matches = [];
      _load(scan);
      if (query.isNotEmpty && otherKeys.isNotEmpty) {
        final other = _otherScan = _HistoryScan(
          index,
          query,
          null,
          {
            for (final id in index.tools.keys)
              id: ref.watch(storedCalculatorDecimalPlacesProvider(id)),
          },
          _textCache,
          batchOnly: !isBatchTab,
        );
        _otherMatchCount = 0;
        _checkOtherTab(other);
      } else {
        _otherScan = null;
        _otherMatchCount = 0;
      }
    }
    final scan = _scan!;
    final matches = _matches;
    final today = DateTime.now();
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ModeSegmentedSelector<_HistoryTab>(
                key: const ValueKey('history-tab-selector'),
                modes: [
                  (
                    value: _HistoryTab.regular,
                    label: '常规记录（${index.regularKeys.length}）',
                  ),
                  (
                    value: _HistoryTab.batch,
                    label: '批次试验（${index.batchKeys.length}）',
                  ),
                ],
                selected: _tab,
                onChanged: _switchTab,
              ),
            ),
          ),
          SliverToBoxAdapter(child: _filters(tools, isBatchTab: isBatchTab)),
          if (query.isNotEmpty && _otherMatchCount > 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    key: const ValueKey('history-cross-tab-hint'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _switchTab(
                      isBatchTab ? _HistoryTab.regular : _HistoryTab.batch,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: Theme.of(context)
                                .colorScheme
                                .onSecondaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '「${isBatchTab ? _HistoryTab.regular.label : _HistoryTab.batch.label}」'
                              '栏另有 ${_otherMatchCount > _pageSize ? '至少 $_otherMatchCount' : '$_otherMatchCount'} 条匹配记录，点击切换查看',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSecondaryContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: Theme.of(context)
                                .colorScheme
                                .onSecondaryContainer,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (_loading)
            const SliverToBoxAdapter(child: LinearProgressIndicator())
          else if (_failed)
            SliverToBoxAdapter(
              child: TextButton(
                onPressed: () => setState(() {
                  _load(scan);
                }),
                child: const Text('读取计算历史失败，点击重试'),
              ),
            ),
          if (tabKeys.isEmpty && !_loading && !_failed)
            SliverToBoxAdapter(
              child: MiningEmptyPanel(isBatchTab ? '暂无批次试验记录。' : '暂无常规计算记录。'),
            )
          else if (matches.isEmpty && !_loading && !_failed)
            SliverToBoxAdapter(
              child: MiningEmptyPanel(
                '没有符合筛选条件的记录。',
                action: TextButton(
                  onPressed: _clearFilters,
                  child: const Text('清空筛选'),
                ),
              ),
            )
          else if (matches.isNotEmpty)
            SliverList.builder(
              itemCount: matches.length + (scan.hasMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == matches.length) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted &&
                        !scan.cancelled &&
                        !_loading &&
                        !_failed &&
                        scan.hasMore) {
                      setState(() {
                        _load(scan);
                      });
                    }
                  });
                  return const SizedBox(height: 24);
                }
                final record = matches[index];
                final currentGroup = dayGroupLabel(
                  record.snapshot.calculatedAt.toLocal(),
                  today,
                );
                final previousGroup = index == 0
                    ? null
                    : dayGroupLabel(
                        matches[index - 1].snapshot.calculatedAt.toLocal(),
                        today,
                      );
                final showHeader = currentGroup != previousGroup;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showHeader)
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            4,
                            index == 0 ? 2 : 8,
                            4,
                            6,
                          ),
                          child: Text(
                            currentGroup,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      _HistoryRecordTile(
                        key: ValueKey('history-record-${record.id}'),
                        record: record,
                        onReuse: widget.onReuse ?? _openSnapshot,
                        selectable: isBatchTab && _multiSelect,
                        selected: _selectedBatchIds.contains(record.id),
                        highlighted:
                            isWide &&
                            !_multiSelect &&
                            (_selectedRecordId == record.id ||
                                (_selectedRecordId == null &&
                                    matches.isNotEmpty &&
                                    matches.first.id == record.id)),
                        onOpenDetail: isWide
                            ? () =>
                                  setState(() => _selectedRecordId = record.id)
                            : null,
                        onToggleSelect: () => setState(() {
                          if (!_selectedBatchIds.add(record.id)) {
                            _selectedBatchIds.remove(record.id);
                          }
                        }),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _filters(Map<String, String> tools, {required bool isBatchTab}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MiningSearchPill(
              fieldKey: const ValueKey('history-search'),
              controller: _search,
              focusNode: widget.searchFocusNode,
              hintText: isBatchTab ? '搜索批次备注、组分或数值' : '搜索历史记录、备注或数值',
              onChanged: (_) => setState(() {}),
              onClear: () => setState(() {
                _search.clear();
                _otherMatchCount = 0;
              }),
            ),
            const SizedBox(height: 8),
            if (isBatchTab)
              Align(
                alignment: Alignment.centerLeft,
                child: FilterChip(
                  key: const ValueKey('batch-history-multiselect'),
                  avatar: Icon(
                    _multiSelect
                        ? Icons.check_box_rounded
                        : Icons.checklist_rounded,
                    size: 18,
                  ),
                  label: Text(_multiSelect ? '退出多选' : '多选对比 / 导出'),
                  selected: _multiSelect,
                  onSelected: (selected) => setState(() {
                    _multiSelect = selected;
                    if (!selected) _selectedBatchIds.clear();
                  }),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 8,
                  children: [
                    _toolFilter('全部'),
                    for (final entry in tools.entries)
                      _toolFilter(entry.value, id: entry.key),
                  ],
                ),
              ),
          ],
        ),
      );

  Widget _toolFilter(String label, {String? id}) => FilterChip(
    key: ValueKey('history-filter-${id ?? 'all'}'),
    label: Text(label),
    selected: _toolId == id,
    onSelected: (selected) {
      if (selected) setState(() => _toolId = id);
    },
  );
}

String _recordSearchText(SavedCalculation record) {
  final snapshot = record.snapshot;
  return [
    _recordToolTitle(snapshot),
    _time(snapshot),
    if (readFrozenCustomFormula(snapshot) case final frozen?)
      frozen.formula.resultLabel,
    for (final input in snapshot.inputs.values) ...[
      input.raw,
      _displayInputNumber(input.raw),
      input.basis,
      input.unit,
    ],
    ?snapshot.memo,
  ].join('\n').toLowerCase();
}

String _recordResultSearchText(SavedCalculation record, int places) {
  final snapshot = record.snapshot;
  final calculator = calculatorForId(snapshot.formulaId);
  final buffer = StringBuffer();
  for (final entry in snapshot.results.entries) {
    buffer
      ..write('\n')
      ..write(_resultText(entry, snapshot, calculator, places))
      ..write('\n')
      ..write(entry.value.value)
      ..write('\n')
      ..write(entry.value.basis);
  }
  return buffer.toString().toLowerCase();
}

/// Groups a local timestamp by its calendar day, independent of DST length.
///
/// Comparing UTC midnight fields avoids the 23-hour (or 25-hour) local days
/// that would truncate `difference(...).inDays` to the wrong day.
String dayGroupLabel(DateTime localTime, DateTime now) {
  final day = DateTime.utc(localTime.year, localTime.month, localTime.day);
  final today = DateTime.utc(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return '今天';
  if (diff == 1) return '昨天';
  // Future timestamps and older days both use the explicit calendar date.
  return _dateLabel(localTime);
}

String _dateLabel(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}'
    '-${value.day.toString().padLeft(2, '0')}';

String _recordToolId(CalculationSnapshot snapshot) =>
    _toolIdFor(snapshot.formulaId);

String _recordToolTitle(CalculationSnapshot snapshot) =>
    snapshot.formulaId == generalCalculatorId
    ? generalCalculatorTitle
    : snapshot.formulaId.startsWith(customFormulaToolPrefix)
    ? readFrozenCustomFormula(snapshot)?.formula.name ??
          customFormulaResultBasis
    : calculatorForId(snapshot.formulaId)?.title ?? snapshot.formulaId;

int _defaultHistoryPlaces(CalculationSnapshot snapshot) =>
    readFrozenCustomFormula(snapshot)?.formula.defaultDecimalPlaces ??
    defaultDecimalPlaces;

int _historyPlaces(WidgetRef ref, CalculationSnapshot snapshot) =>
    ref.watch(storedCalculatorDecimalPlacesProvider(_recordToolId(snapshot))) ??
    _defaultHistoryPlaces(snapshot);

bool _canReuse(CalculationSnapshot snapshot, Calculator? calculator) =>
    snapshot.formulaId == generalCalculatorId
    ? snapshot.inputs['expression']?.raw.trim().isNotEmpty == true
    : readFrozenCustomFormula(snapshot) != null ||
          (calculator != null && snapshot.inputs.isNotEmpty);

final _searchTerms = RegExp(r'\s+');
final _plainDecimal = RegExp(r'^([+-]?)(\d*)(?:\.(\d*))?$');
final _leadingZeros = RegExp(r'^0+');
final _trailingZeros = RegExp(r'0+$');

String _displayInputNumber(String raw) {
  final value = raw.trim();
  final parts = _plainDecimal.firstMatch(value);
  if (parts == null) return value;
  final whole = parts[2]!;
  final fraction = parts[3] ?? '';
  if (whole.isEmpty && fraction.isEmpty) return value;

  final integer = whole.replaceFirst(_leadingZeros, '');
  final decimals = fraction.replaceFirst(_trailingZeros, '');
  return '${parts[1]}${integer.isEmpty ? '0' : integer}'
      '${decimals.isEmpty ? '' : '.$decimals'}';
}

({List<MapEntry<String, RecordedResult>> shown, int hiddenCount})
_previewResults(CalculationSnapshot snapshot) {
  final entries = snapshot.results.entries.toList();
  if (entries.length <= 4) {
    return (shown: entries, hiddenCount: 0);
  }
  final primary = entries.first;
  final rest = entries.skip(1).toList();
  final picked = <MapEntry<String, RecordedResult>>[primary];
  if (snapshot.formulaId == 'batch_test_balance') {
    final mainName = (snapshot.inputs['mainComponent']?.raw ?? '').trim();
    final mainLower = mainName.toLowerCase();
    final priorityMatchers = <bool Function(String key)>[
      (key) =>
          key.startsWith('精矿 ') &&
          key.endsWith(' 品位') &&
          (mainLower.isEmpty || key.toLowerCase() == '精矿 $mainLower 品位'),
      (key) =>
          key.startsWith('精矿 ') &&
          key.endsWith(' 回收率') &&
          (mainLower.isEmpty || key.toLowerCase() == '精矿 $mainLower 回收率'),
      (key) => key.endsWith(' 品位降幅') || key.endsWith(' 富集比'),
    ];
    for (final match in priorityMatchers) {
      for (final entry in rest) {
        if (picked.length >= 4) break;
        if (!picked.contains(entry) && match(entry.key)) {
          picked.add(entry);
          break;
        }
      }
    }
  }
  for (final entry in rest) {
    if (picked.length >= 4) break;
    if (!picked.contains(entry)) picked.add(entry);
  }
  return (shown: picked, hiddenCount: entries.length - picked.length);
}

String _resultText(
  MapEntry<String, RecordedResult> entry,
  CalculationSnapshot snapshot,
  Calculator? calculator,
  int places,
) {
  final label =
      readFrozenCustomFormula(snapshot)?.formula.resultLabel ??
      recordedResultLabel(entry.key, snapshot.inputs, calculator);
  final result = entry.value;
  return '${label.isEmpty ? '' : '$label：'}'
      '${_recordValueText(result, snapshot, places)}';
}

String _recordValueText(
  RecordedResult result,
  CalculationSnapshot snapshot,
  int places,
) => snapshot.formulaId == generalCalculatorId
    ? formatGeneralCalculatorNumber(
        result.value,
        exactDecimal: generalCalculatorExactDecimal(snapshot),
      )
    : formatQuantity(
        result.value,
        readFrozenCustomFormula(snapshot)?.formula.resultUnit ?? result.unit,
        places,
      );

String _recordUnitSuffix(String unit) => unit.isEmpty ? '' : ' $unit';

String _time(CalculationSnapshot snapshot, {bool full = true}) {
  final time = snapshot.calculatedAt.toLocal().toString();
  return time.substring(0, full ? time.indexOf('.') : time.lastIndexOf(':'));
}
