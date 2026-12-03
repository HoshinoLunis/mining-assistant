import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/app/theme.dart';
import 'package:mining_assistant/application/app_preferences.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/presentation/tool_directory.dart';

void main() {
  test(
    'stored theme mode loads asynchronously and cycles in three states',
    () async {
      final records = _ThemeRecords(stored: 'dark');
      final container = ProviderContainer.test(
        overrides: [recordRepositoryProvider.overrideWithValue(records)],
      );
      addTearDown(container.dispose);
      expect(container.read(themeModeProvider), ThemeMode.system);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(themeModeProvider), ThemeMode.dark);

      final store = container.read(themeModeProvider.notifier);
      expect(store.nextMode(Brightness.light), ThemeMode.light);
      store.cycle(Brightness.light);
      expect(container.read(themeModeProvider), ThemeMode.light);
      expect(store.nextMode(Brightness.light), ThemeMode.system);
      store.cycle(Brightness.light);
      expect(container.read(themeModeProvider), ThemeMode.system);
      expect(store.nextMode(Brightness.light), ThemeMode.dark);
      await Future<void>.delayed(Duration.zero);
      expect(records.stored, 'system');
    },
  );

  test('system follow mode cycles through both explicit modes first', () async {
    final records = _ThemeRecords();
    final container = ProviderContainer.test(
      overrides: [recordRepositoryProvider.overrideWithValue(records)],
    );
    addTearDown(container.dispose);
    final store = container.read(themeModeProvider.notifier);
    expect(container.read(themeModeProvider), ThemeMode.system);
    store.cycle(Brightness.light);
    expect(container.read(themeModeProvider), ThemeMode.dark);
    store.cycle(Brightness.light);
    expect(container.read(themeModeProvider), ThemeMode.light);
    store.cycle(Brightness.light);
    expect(container.read(themeModeProvider), ThemeMode.system);
    await Future<void>.delayed(Duration.zero);
    expect(records.stored, 'system');
  });

  testWidgets('theme button cycles system, explicit modes, and back', (
    tester,
  ) async {
    final records = _ThemeRecords();
    final container = ProviderContainer.test(
      overrides: [
        recordRepositoryProvider.overrideWithValue(records),
        customFormulasProvider.overrideWith((ref) => Stream.value(const [])),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MiningAssistant(),
      ),
    );
    await tester.pumpAndSettle();
    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app().themeMode, ThemeMode.system);
    final toggle = find.byKey(const ValueKey('theme-mode-toggle'));
    expect(find.byTooltip('切换为深色主题（当前跟随系统）'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(app().themeMode, ThemeMode.dark);
    expect(find.byTooltip('切换为浅色主题'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(app().themeMode, ThemeMode.light);
    expect(find.byTooltip('切换为跟随系统主题'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(app().themeMode, ThemeMode.system);
    expect(find.byTooltip('切换为深色主题（当前跟随系统）'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(records.stored, 'system');
  });

  test(
    'MiningTheme caches light/dark ThemeData and tool search splits whitespace',
    () {
      expect(identical(MiningTheme.light(), MiningTheme.light()), isTrue);
      expect(identical(MiningTheme.dark(), MiningTheme.dark()), isTrue);
      expect(
        searchMiningTools('  D80   粒径  ').map((tool) => tool.id),
        contains('particle_size_d80'),
      );
    },
  );
}

class _ThemeRecords implements RecordRepository, AppPreferencesRepository {
  _ThemeRecords({this.stored});

  String? stored;

  @override
  Future<String?> readPreference(String preferenceKey) async => stored;

  @override
  Future<void> writePreference(
    String preferenceKey,
    String preferenceValue,
  ) async {
    stored = preferenceValue;
  }

  @override
  Future<int> append(CalculationSnapshot snapshot) =>
      throw UnimplementedError();

  @override
  Future<void> deleteById(int id) => throw UnimplementedError();

  @override
  Future<void> updateMemo(int id, String? memo) => throw UnimplementedError();

  @override
  Future<List<SavedCalculation>> readAll() async => const [];

  @override
  Stream<List<SavedCalculation>> watchAll() => const Stream.empty();

  @override
  Stream<int> watchCount() => const Stream.empty();
}
