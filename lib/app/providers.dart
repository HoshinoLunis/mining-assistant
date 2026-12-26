import 'dart:async';
import 'dart:convert';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../application/app_preferences.dart';
import '../application/app_update_controller.dart';
import '../application/app_update_platform.dart';
import '../application/app_update_service.dart';
import '../application/calculator_precision.dart';
import '../application/custom_formula_repository.dart';
import '../application/formula_file_service.dart';
import '../application/portable_storage.dart';
import '../application/record_repository.dart';
import '../application/tool_activity.dart';
import '../data/local/app_database.dart';

import 'app_version.dart';

part 'general_calculator_store.dart';

final appUpdateControllerProvider = Provider<AppUpdateController>((ref) {
  final records = ref.watch(recordRepositoryProvider);
  final controller = AppUpdateController(
    platform: const MethodChannelAppUpdatePlatform(),
    service: AppUpdateService(manifestSources: [Uri.parse(updateManifestUrl)]),
    preferences: records is AppPreferencesRepository
        ? records as AppPreferencesRepository
        : null,
  );
  ref.onDispose(controller.dispose);
  return controller;
});

final generalCalculatorProvider =
    NotifierProvider<GeneralCalculatorStore, GeneralCalculatorState>(
      GeneralCalculatorStore.new,
    );

final themeModeProvider = NotifierProvider<ThemeModeStore, ThemeMode>(
  ThemeModeStore.new,
);

class ThemeModeStore extends Notifier<ThemeMode> {
  late final AppPreferencesRepository? _repository;
  Future<void> _settled = Future<void>.value();
  ThemeMode? _cycleEntry;
  var _userChanged = false;

  @override
  ThemeMode build() {
    final records = ref.read(recordRepositoryProvider);
    _repository = records is AppPreferencesRepository
        ? records as AppPreferencesRepository
        : null;
    unawaited(_load());
    return ThemeMode.system;
  }

  Future<void> _load() async {
    final repository = _repository;
    if (repository == null) return;
    try {
      final stored = await repository.readPreference(themeModePreferenceKey);
      final mode = _decode(stored);
      if (mode != null && !_userChanged && ref.mounted) {
        _cycleEntry = mode;
        state = mode;
      }
    } catch (_) {
      // A missing or unreadable preference keeps the system default.
    }
  }

  void setThemeMode(ThemeMode mode) {
    _userChanged = true;
    _cycleEntry = mode;
    state = mode;
    unawaited(_persist(mode));
  }

  /// The mode a tap on the theme button selects next.
  ThemeMode nextMode(Brightness currentBrightness) => switch (state) {
    ThemeMode.system =>
      currentBrightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark,
    ThemeMode.light =>
      _cycleEntry == ThemeMode.light ? ThemeMode.dark : ThemeMode.system,
    ThemeMode.dark =>
      _cycleEntry == ThemeMode.dark ? ThemeMode.light : ThemeMode.system,
  };

  void cycle(Brightness currentBrightness) {
    final next = nextMode(currentBrightness);
    _userChanged = true;
    if (state == ThemeMode.system) _cycleEntry = next;
    if (next == ThemeMode.system) _cycleEntry = null;
    state = next;
    unawaited(_persist(next));
  }

  Future<void> _persist(ThemeMode mode) {
    final repository = _repository;
    if (repository == null) return Future<void>.value();
    final write = _settled.then(
      (_) => repository.writePreference(themeModePreferenceKey, mode.name),
    );
    _settled = write.then<void>((_) {}, onError: (Object error) {});
    return write;
  }

  static ThemeMode? _decode(String? raw) => switch (raw) {
    'system' => ThemeMode.system,
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => null,
  };
}

final _appDatabaseProvider = Provider<AppDatabase>((ref) {
  final portableDir = resolvePortableDataDirectory();
  final database = AppDatabase(
    portableDir == null
        ? driftDatabase(name: 'mining_assistant')
        : driftDatabase(
            name: 'mining_assistant',
            native: DriftNativeOptions(
              databaseDirectory: () async => portableDir,
            ),
          ),
  );
  ref.onDispose(database.close);
  return database;
});

final recordRepositoryProvider = Provider<RecordRepository>(
  (ref) => ref.watch(_appDatabaseProvider),
);

final customFormulaRepositoryProvider = Provider<CustomFormulaRepository>(
  (ref) => ref.watch(_appDatabaseProvider).customFormulaRepository,
);

final customFormulasProvider = StreamProvider<List<CustomFormulaSpec>>(
  (ref) => ref.watch(customFormulaRepositoryProvider).watchAll(),
);

final formulaFileServiceProvider = Provider<FormulaFileService>((ref) {
  final service = MethodChannelFormulaFileService();
  ref.onDispose(service.dispose);
  return service;
});

final recordCountProvider = StreamProvider<int>(
  (ref) => ref.watch(recordRepositoryProvider).watchCount(),
);

final _toolActivityProvider = NotifierProvider<ToolActivityStore, ToolActivity>(
  ToolActivityStore.new,
);

final toolActivityProvider = Provider<ToolActivity>(
  (ref) => ref.watch(_toolActivityProvider),
);

final toolActivityStoreProvider = Provider<ToolActivityStore>(
  (ref) => ref.watch(_toolActivityProvider.notifier),
);

final _calculatorPrecisionsProvider =
    NotifierProvider<CalculatorPrecisionStore, Map<String, int>>(
      CalculatorPrecisionStore.new,
    );

final calculatorPrecisionStoreProvider = Provider<CalculatorPrecisionStore>(
  (ref) => ref.watch(_calculatorPrecisionsProvider.notifier),
);

final calculatorDecimalPlacesProvider = Provider.family<int, String>(
  (ref, calculatorId) =>
      ref.watch(storedCalculatorDecimalPlacesProvider(calculatorId)) ??
      defaultDecimalPlaces,
);

final storedCalculatorDecimalPlacesProvider = Provider.family<int?, String>(
  (ref, calculatorId) => ref.watch(
    _calculatorPrecisionsProvider.select((places) => places[calculatorId]),
  ),
);

enum _ToolActivityAction { success, toggleFavorite }

typedef _ToolActivityMutation = ({String id, _ToolActivityAction action});

class ToolActivityStore extends Notifier<ToolActivity> {
  final _saved = <String, ToolActivityEntry>{};
  final _pending = <_ToolActivityMutation>[];
  Map<String, ToolActivityEntry> _publishedEntries = const {};
  late final ToolActivityRepository? _repository;
  late Future<void> _settled;
  var _loaded = false;

  @override
  ToolActivity build() {
    final records = ref.read(recordRepositoryProvider);
    _repository = records is ToolActivityRepository
        ? records as ToolActivityRepository
        : null;
    _settled = Future<void>.microtask(() async {
      if (!ref.mounted) return;
      await _load();
      if (ref.mounted) _publish();
    }).then<void>((_) {}, onError: (Object error) {});
    return const ToolActivity.empty();
  }

  Future<void> recordSuccess(String id) =>
      _enqueue((id: id, action: _ToolActivityAction.success));

  Future<void> toggleFavorite(String id) =>
      _enqueue((id: id, action: _ToolActivityAction.toggleFavorite));

  Future<void> _load() async {
    if (_loaded) return;
    final repository = _repository;
    if (repository != null) _saved.addAll(await repository.readToolActivity());
    _loaded = true;
  }

  Future<void> _enqueue(_ToolActivityMutation mutation) {
    _pending.add(mutation);
    final write = _settled.then((_) async {
      try {
        await _load();
        final repository = _repository;
        switch (mutation.action) {
          case _ToolActivityAction.success:
            await repository?.recordToolSuccess(mutation.id);
          case _ToolActivityAction.toggleFavorite:
            await repository?.toggleToolFavorite(mutation.id);
        }
        _apply(_saved, mutation);
      } finally {
        _pending.removeAt(0);
        if (ref.mounted) _publish();
      }
    });
    // Keep subsequent mutations queued when a write fails.
    _settled = write.then<void>((_) {}, onError: (Object error) {});
    _publish();
    return write;
  }

  void _publish() {
    final projected = Map.of(_saved);
    for (final mutation in _pending) {
      _apply(projected, mutation);
    }
    if (_entriesEqual(_publishedEntries, projected)) return;
    _publishedEntries = projected;
    state = ToolActivity.fromEntries(projected);
  }

  static bool _entriesEqual(
    Map<String, ToolActivityEntry> left,
    Map<String, ToolActivityEntry> right,
  ) {
    if (left.length != right.length) return false;
    for (final entry in left.entries) {
      if (right[entry.key] != entry.value) return false;
    }
    return true;
  }

  static void _apply(
    Map<String, ToolActivityEntry> entries,
    _ToolActivityMutation mutation,
  ) {
    final current =
        entries[mutation.id] ??
        (count: 0, lastSuccessOrder: 0, favorite: false);
    switch (mutation.action) {
      case _ToolActivityAction.success:
        var lastSuccessOrder = 0;
        for (final entry in entries.values) {
          if (entry.lastSuccessOrder > lastSuccessOrder) {
            lastSuccessOrder = entry.lastSuccessOrder;
          }
        }
        entries[mutation.id] = (
          count: current.count + 1,
          lastSuccessOrder: lastSuccessOrder + 1,
          favorite: current.favorite,
        );
      case _ToolActivityAction.toggleFavorite:
        entries[mutation.id] = (
          count: current.count,
          lastSuccessOrder: current.lastSuccessOrder,
          favorite: !current.favorite,
        );
    }
  }
}

class CalculatorPrecisionStore extends Notifier<Map<String, int>> {
  final _saved = <String, int>{};
  final _pending = <String, ({int places, Future<void> settled})>{};
  late final CalculatorPrecisionRepository? _repository;
  late final Future<void> _loaded;

  @override
  Map<String, int> build() {
    final records = ref.read(recordRepositoryProvider);
    _repository = records is CalculatorPrecisionRepository
        ? records as CalculatorPrecisionRepository
        : null;
    _loaded = Future<void>.microtask(_load);
    return const {};
  }

  Future<void> _load() async {
    final repository = _repository;
    if (repository == null || !ref.mounted) return;
    try {
      _saved.addAll(await repository.readDecimalPlaces());
    } catch (_) {
      // A failed read leaves the defaults available and writes can still retry.
      return;
    }
    if (ref.mounted) _publish();
  }

  Future<void> setDecimalPlaces(String calculatorId, int places) async {
    RangeError.checkValueInInterval(
      places,
      minDecimalPlaces,
      maxDecimalPlaces,
      'places',
    );
    final previous = _pending[calculatorId]?.settled ?? _loaded;
    final write = previous.then((_) async {
      await _repository?.writeDecimalPlaces(calculatorId, places);
      _saved[calculatorId] = places;
    });
    // A failed write still permits a later choice for this calculator.
    final settled = write.then<void>((_) {}, onError: (Object error) {});
    _pending[calculatorId] = (places: places, settled: settled);
    _publish();
    try {
      await write;
    } finally {
      if (identical(_pending[calculatorId]?.settled, settled)) {
        _pending.remove(calculatorId);
        if (ref.mounted) _publish();
      }
    }
  }

  void _publish() {
    state = Map.unmodifiable({
      ..._saved,
      for (final entry in _pending.entries) entry.key: entry.value.places,
    });
  }
}
