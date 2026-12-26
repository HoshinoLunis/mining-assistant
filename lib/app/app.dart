import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../application/custom_formula_snapshot.dart';
import '../application/formula_file_service.dart';
import '../application/formula_import_plan.dart';
import '../application/record_repository.dart';
import '../presentation/app_update_dialog.dart';
import '../presentation/calculator_catalog.dart';
import '../presentation/calculator_page.dart';
import '../presentation/category_page.dart';
import '../presentation/custom_formula_editor_page.dart';
import '../presentation/custom_formula_runner_page.dart';
import '../presentation/formula_export_dialog.dart';
import '../presentation/formula_import_dialog.dart';
import '../presentation/general_calculator_page.dart';
import '../presentation/history_page.dart';
import '../presentation/mining_widgets.dart';
import '../presentation/start_page.dart';
import '../presentation/tool_directory.dart';
import '../presentation/unit_handbook_page.dart';
import 'providers.dart';
import 'theme.dart';

class MiningAssistant extends ConsumerWidget {
  const MiningAssistant({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: '选矿计算助手',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh'),
    supportedLocales: const [Locale('zh')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: MiningTheme.light(),
    darkTheme: MiningTheme.dark(),
    themeMode: ref.watch(themeModeProvider),
    home: const KeyboardVisibilityScope(child: _MiningNavigation()),
  );
}

enum _Destination { home, calculator, categories, history }

class _MiningNavigation extends ConsumerStatefulWidget {
  const _MiningNavigation();

  @override
  ConsumerState<_MiningNavigation> createState() => _MiningNavigationState();
}

class _MiningNavigationState extends ConsumerState<_MiningNavigation> {
  static const _maxPendingImports = 4;
  late final FormulaFileService _formulaFiles;
  late final StreamSubscription<IncomingFormulaFile> _formulaImports;
  final _pendingImports = Queue<({IncomingFormulaFile? file, String? error})>();
  Timer? _startupUpdateTimer;
  bool _importReady = false;
  bool _importBusy = false;

  final _navigators = {
    for (final destination in _Destination.values)
      destination: GlobalKey<NavigatorState>(),
  };
  final _homeSearchFocus = FocusNode(debugLabel: 'home-search');
  final _categorySearchFocus = FocusNode(debugLabel: 'category-search');
  final _historySearchFocus = FocusNode(debugLabel: 'history-search');
  final _selectedCategoryNotifier = ValueNotifier<String?>(null);
  final _visited = {_Destination.home};
  final _canHandleBack = <_Destination, bool>{};
  var _selected = _Destination.home;
  _Destination? _previousDestination;

  Calculator? _activeCalculator;
  CustomFormulaSpec? _activeCustomFormula;
  CalculationSnapshot? _activeSnapshot;
  int _calculatorSession = 0;
  bool _showingGeneral = true;
  bool _generalReturnToTool = false;

  @override
  void initState() {
    super.initState();
    _formulaFiles = ref.read(formulaFileServiceProvider);
    _formulaImports = _formulaFiles.incomingImports.listen(
      (file) => _queueExternalImport(file: file),
      onError: (Object error) => _queueExternalImport(error: _fileError(error)),
    );
    HardwareKeyboard.instance.addHandler(_onGlobalKeyEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_consumeInitialImport());
      unawaited(_scheduleStartupUpdate());
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onGlobalKeyEvent);
    _homeSearchFocus.dispose();
    _categorySearchFocus.dispose();
    _historySearchFocus.dispose();
    _selectedCategoryNotifier.dispose();
    _startupUpdateTimer?.cancel();
    unawaited(_formulaImports.cancel());
    super.dispose();
  }

  bool _onGlobalKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    final hardware = HardwareKeyboard.instance;
    final ctrl = hardware.isControlPressed || hardware.isMetaPressed;
    if (!ctrl || hardware.isAltPressed || hardware.isShiftPressed) return false;
    // Do not intercept shortcuts while a full-screen dialog/editor is pushed
    // on the root navigator.
    if (ModalRoute.of(context)?.isCurrent != true) return false;

    final key = event.logicalKey;
    final destination = switch (key) {
      LogicalKeyboardKey.digit1 => _Destination.home,
      LogicalKeyboardKey.digit2 => _Destination.calculator,
      LogicalKeyboardKey.digit3 => _Destination.categories,
      LogicalKeyboardKey.digit4 => _Destination.history,
      _ => null,
    };
    if (destination != null) {
      _select(destination);
      return true;
    }
    if (key == LogicalKeyboardKey.keyK) {
      final node = switch (_selected) {
        _Destination.home => _homeSearchFocus,
        _Destination.categories => _categorySearchFocus,
        _Destination.history => _historySearchFocus,
        _Destination.calculator => null,
      };
      if (node != null && node.canRequestFocus) {
        node.requestFocus();
        return true;
      }
    }
    return false;
  }

  Future<void> _scheduleStartupUpdate() async {
    final controller = ref.read(appUpdateControllerProvider);
    await controller.initialize();
    if (!mounted || !controller.isSupported) return;
    _startupUpdateTimer = Timer(const Duration(seconds: 2), () async {
      final update = await controller.checkAutomatically();
      if (!mounted || _importBusy || _pendingImports.isNotEmpty) return;
      if (update != null) {
        await showAppUpdateDialog(context, controller, update);
      }
    });
  }

  String _fileError(Object error) => switch (error) {
    FormulaFileException(:final message) => message,
    FormatException(:final message) => message,
    ExpressionException(:final message) => message,
    _ => '无法导入公式文件，请重试。',
  };

  void _formulaNotice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _queueExternalImport({IncomingFormulaFile? file, String? error}) {
    if (!mounted) return;
    if (_pendingImports.length >= _maxPendingImports) {
      if (_importReady) _formulaNotice('待处理的公式文件较多，请稍后重新打开。');
      return;
    }
    _pendingImports.addLast((file: file, error: error));
    if (_importReady && !_importBusy) unawaited(_drainImports());
  }

  Future<void> _consumeInitialImport() async {
    try {
      final file = await _formulaFiles.consumeInitialImportFile();
      if (mounted && file != null) {
        _pendingImports.addFirst((file: file, error: null));
      }
    } catch (error) {
      if (mounted) {
        _pendingImports.addFirst((file: null, error: _fileError(error)));
      }
    }
    _importReady = true;
    if (mounted) await _drainImports();
  }

  Future<void> _drainImports() async {
    if (_importBusy || !mounted) return;
    _importBusy = true;
    try {
      while (mounted && _pendingImports.isNotEmpty) {
        final next = _pendingImports.removeFirst();
        if (next.file case final file?) {
          await _previewImport(file, allowJson: false);
        } else if (next.error case final error?) {
          await _showImportError(error);
        }
      }
    } finally {
      _importBusy = false;
    }
  }

  Future<void> _pickFormulaFile() async {
    if (!_importReady || _importBusy) {
      _formulaNotice('已有公式导入正在进行。');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _importBusy = true;
    try {
      final picked = await _formulaFiles.pickFormulaFile();
      if (!mounted) return;
      if (picked == null) {
        _formulaNotice('已取消导入');
      } else {
        await _previewImport(picked, allowJson: true);
      }
    } catch (error) {
      if (mounted) await _showImportError(_fileError(error));
    } finally {
      _importBusy = false;
      if (mounted && _pendingImports.isNotEmpty) unawaited(_drainImports());
    }
  }

  Future<void> _previewImport(
    IncomingFormulaFile file, {
    required bool allowJson,
  }) async {
    try {
      final name = file.fileName.toLowerCase();
      if (!name.endsWith(formulaFileExtension) &&
          !(allowJson && name.endsWith('.json'))) {
        throw FormatException(
          allowJson
              ? '请选择 .miningformula 或 .json 公式文件。'
              : '外部打开仅支持 .miningformula 公式文件。',
        );
      }
      final bundle = CustomFormulaCodec.decode(file.bytes);
      final repository = ref.read(customFormulaRepositoryProvider);
      final library = await repository.readAll();
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      final report = await showDialog<FormulaImportReport>(
        context: context,
        barrierDismissible: false,
        builder: (_) => FormulaImportDialog(
          fileName: file.fileName,
          formulas: bundle.formulas,
          library: library,
          repository: repository,
        ),
      );
      if (report != null) {
        _formulaNotice(
          '已导入 ${report.added} 条，覆盖 ${report.overwritten} 条，跳过 ${report.skipped} 条',
        );
      }
    } catch (error) {
      if (mounted) await _showImportError(_fileError(error));
    }
  }

  Future<void> _showImportError(String error) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('formula-import-error'),
      title: const Text('无法导入公式'),
      content: Text(error),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    ),
  );

  void _select(_Destination destination, {bool showRoot = false}) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (showRoot || destination == _selected) {
      _navigators[destination]!.currentState?.popUntil(
        (route) => route.isFirst,
      );
    }
    if (_selected == destination) return;
    setState(() {
      _previousDestination = _selected;
      _selected = destination;
      _visited.add(destination);
    });
  }

  void _openTool(BuildContext context, MiningTool tool) {
    if (tool.id == generalCalculatorId) {
      _openGeneralCalculator();
    } else if (tool.customFormula case final formula?) {
      _openCalculator(customFormula: formula);
    } else if (tool.calculator case final calculator?) {
      _openCalculator(calculator: calculator);
    } else {
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const UnitHandbookPage()));
    }
  }

  void _openCalculator({
    Calculator? calculator,
    CustomFormulaSpec? customFormula,
    CalculationSnapshot? snapshot,
  }) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (_selected != _Destination.calculator) {
        _previousDestination = _selected;
      }
      if (calculator != null || customFormula != null) {
        _activeCalculator = calculator;
        _activeCustomFormula = customFormula;
        _activeSnapshot = snapshot;
        _calculatorSession++;
        _showingGeneral = false;
        _generalReturnToTool = false;
      } else {
        _activeCalculator = null;
        _activeCustomFormula = null;
        _activeSnapshot = null;
        _showingGeneral = true;
        _generalReturnToTool = false;
      }
      _selected = _Destination.calculator;
      _visited.add(_Destination.calculator);
    });
  }

  void _openGeneralCalculator() => _openCalculator();

  void _openGeneralFromTool() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _showingGeneral = true;
      _generalReturnToTool = true;
      _selected = _Destination.calculator;
      _visited.add(_Destination.calculator);
    });
  }

  void _returnToPreviousTool() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _showingGeneral = false;
      _generalReturnToTool = false;
    });
  }

  String? _returnableToolTitle(AsyncValue<List<CustomFormulaSpec>> formulas) {
    if (_activeCalculator case final calc?) return calc.title;
    if (_activeCustomFormula case final cf?) {
      if (_activeSnapshot != null) return cf.name;
      if (formulas.value case final list?) {
        for (final item in list) {
          if (item.id == cf.id) return item.name;
        }
        return null;
      }
      return formulas.hasValue ? null : cf.name;
    }
    return null;
  }

  Future<void> _showFormulaEditor([CustomFormulaSpec? formula]) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final saved = await Navigator.of(context, rootNavigator: true)
        .push<CustomFormulaSpec>(
          MaterialPageRoute(
            builder: (_) => CustomFormulaEditorPage(formula: formula),
          ),
        );
    if (mounted && saved != null && formula == null) {
      _openCalculator(customFormula: saved);
    }
  }

  void _reuseSnapshot(BuildContext context, CalculationSnapshot snapshot) {
    if (snapshot.formulaId == generalCalculatorId) {
      if (ref.read(generalCalculatorProvider.notifier).restore(snapshot)) {
        _openGeneralCalculator();
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('无法恢复这条记录的算式。')));
      }
    } else if (readFrozenCustomFormula(snapshot) case final frozen?) {
      _openCalculator(customFormula: frozen.formula, snapshot: snapshot);
    } else if (calculatorForId(snapshot.formulaId) case final calculator?) {
      _openCalculator(calculator: calculator, snapshot: snapshot);
    }
  }

  void _viewHistory() => _select(_Destination.history, showRoot: true);

  void _openCategory(BuildContext context, String categoryId) {
    FocusManager.instance.primaryFocus?.unfocus();
    final category = miningCategories
        .where((c) => c.id == categoryId)
        .firstOrNull;
    if (category == null) return;
    if (MediaQuery.sizeOf(context).width >= 840) {
      _selectedCategoryNotifier.value = category.id;
      _select(_Destination.categories, showRoot: true);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CategoryToolsPage(category, onOpenTool: _openTool),
      ),
    );
  }

  Widget _calculatorRoot() {
    final formulas = ref.watch(customFormulasProvider);
    final returnTitle = _generalReturnToTool
        ? _returnableToolTitle(formulas)
        : null;
    final Widget? toolPage = switch ((
      _activeCalculator,
      _activeCustomFormula,
    )) {
      (final calculator?, _) => CalculatorPage(
        calculator,
        key: ValueKey('active-calc-$_calculatorSession'),
        initialSnapshot: _activeSnapshot,
        isTabRoot: true,
        onViewHistory: _viewHistory,
        onOpenGeneralCalculator: _openGeneralFromTool,
      ),
      (_, final formula?) => CustomFormulaRunnerPage(
        formula,
        key: ValueKey('active-calc-$_calculatorSession'),
        initialSnapshot: _activeSnapshot,
        isTabRoot: true,
        onViewHistory: _viewHistory,
        onOpenGeneralCalculator: _openGeneralFromTool,
      ),
      _ => null,
    };
    final generalPage = GeneralCalculatorPage(
      isTabRoot: true,
      onViewHistory: _viewHistory,
      onCreateFormula: _showFormulaEditor,
      onReturnToPreviousTool: returnTitle != null
          ? _returnToPreviousTool
          : null,
      returnToolTitle: returnTitle,
    );
    if (toolPage == null) return generalPage;
    return IndexedStack(
      index: _showingGeneral ? 1 : 0,
      children: [
        ExcludeFocus(
          excluding: _showingGeneral,
          child: TickerMode(enabled: !_showingGeneral, child: toolPage),
        ),
        ExcludeFocus(
          excluding: !_showingGeneral,
          child: TickerMode(enabled: _showingGeneral, child: generalPage),
        ),
      ],
    );
  }

  Widget _rootFor(_Destination destination) => switch (destination) {
    _Destination.home => StartPage(
      onBrowse: () => _select(_Destination.categories, showRoot: true),
      onOpenCategory: _openCategory,
      onOpenTool: _openTool,
      searchFocusNode: _homeSearchFocus,
      onOpenGeneralCalculator: _openGeneralCalculator,
      onCreateFormula: _showFormulaEditor,
      onViewHistory: _viewHistory,
      onOpenHistoryRecord: _reuseSnapshot,
    ),
    _Destination.calculator => _calculatorRoot(),
    _Destination.categories => CategoryPage(
      onOpenTool: _openTool,
      onCreateFormula: _showFormulaEditor,
      onEditFormula: _showFormulaEditor,
      onImportFormulas: _pickFormulaFile,
      onExportFormula: (formula) =>
          exportFormulaFiles(context, _formulaFiles, [formula]),
      onExportFormulas: (formulas) =>
          exportFormulaFiles(context, _formulaFiles, formulas),
      searchFocusNode: _categorySearchFocus,
      selectedCategoryNotifier: _selectedCategoryNotifier,
    ),
    _Destination.history => HistoryPage(
      onReuse: _reuseSnapshot,
      onBrowse: () => _select(_Destination.categories, showRoot: true),
      searchFocusNode: _historySearchFocus,
    ),
  };

  Widget _branch(_Destination destination) {
    if (!_visited.contains(destination)) return const SizedBox.shrink();
    final active = destination == _selected;
    if (destination == _Destination.calculator) {
      return ExcludeFocus(
        excluding: !active,
        child: TickerMode(
          enabled: active,
          child: _rootFor(_Destination.calculator),
        ),
      );
    }
    return ExcludeFocus(
      excluding: !active,
      child: TickerMode(
        enabled: active,
        child: NotificationListener<NavigationNotification>(
          onNotification: (notification) {
            if (_canHandleBack[destination] != notification.canHandlePop) {
              setState(() {
                _canHandleBack[destination] = notification.canHandlePop;
              });
            }
            return true;
          },
          child: Navigator(
            key: _navigators[destination],
            onGenerateRoute: (_) =>
                MaterialPageRoute<void>(builder: (_) => _rootFor(destination)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 840;
    final stack = IndexedStack(
      index: _selected.index,
      children: [
        for (final destination in _Destination.values) _branch(destination),
      ],
    );
    return PopScope<Object?>(
      canPop:
          _selected == _Destination.home && _canHandleBack[_selected] != true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_canHandleBack[_selected] == true) {
          _navigators[_selected]!.currentState!.maybePop(result);
        } else if (_selected == _Destination.calculator &&
            _showingGeneral &&
            _generalReturnToTool &&
            _returnableToolTitle(ref.read(customFormulasProvider)) != null) {
          _returnToPreviousTool();
        } else if (_selected == _Destination.calculator &&
            _previousDestination != null &&
            _previousDestination != _Destination.calculator) {
          _select(_previousDestination!);
        } else if (_selected != _Destination.home) {
          _select(_Destination.home, showRoot: true);
        }
      },
      child: Scaffold(
        body: isWide
            ? Row(
                children: [
                  NavigationRail(
                    key: const ValueKey('desktop-nav-rail'),
                    selectedIndex: _selected.index,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: (index) =>
                        _select(_Destination.values[index]),
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.space_dashboard_outlined),
                        selectedIcon: Icon(Icons.space_dashboard_rounded),
                        label: Text('工作台'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.calculate_outlined),
                        selectedIcon: Icon(Icons.calculate_rounded),
                        label: Text('计算器'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.grid_view_outlined),
                        selectedIcon: Icon(Icons.grid_view_rounded),
                        label: Text('分类'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.history_outlined),
                        selectedIcon: Icon(Icons.history_rounded),
                        label: Text('历史'),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: stack),
                ],
              )
            : stack,
        bottomNavigationBar: isWide
            ? null
            : NavigationBar(
                selectedIndex: _selected.index,
                onDestinationSelected: (index) =>
                    _select(_Destination.values[index]),
                destinations: const [
                  NavigationDestination(
                    key: ValueKey('nav-home'),
                    icon: Icon(Icons.space_dashboard_outlined),
                    selectedIcon: Icon(Icons.space_dashboard_rounded),
                    label: '工作台',
                  ),
                  NavigationDestination(
                    key: ValueKey('nav-calculator'),
                    icon: Icon(Icons.calculate_outlined),
                    selectedIcon: Icon(Icons.calculate_rounded),
                    label: '计算器',
                  ),
                  NavigationDestination(
                    key: ValueKey('nav-categories'),
                    icon: Icon(Icons.grid_view_outlined),
                    selectedIcon: Icon(Icons.grid_view_rounded),
                    label: '分类',
                  ),
                  NavigationDestination(
                    key: ValueKey('nav-history'),
                    icon: Icon(Icons.history_outlined),
                    selectedIcon: Icon(Icons.history_rounded),
                    label: '历史',
                  ),
                ],
              ),
      ),
    );
  }
}
