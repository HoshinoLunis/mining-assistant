import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/data/local/app_database.dart';
import 'package:mining_assistant/presentation/history_page.dart';

class _Database extends AppDatabase {
  _Database() : super(NativeDatabase.memory());

  final reads = <int>[];

  @override
  Future<List<SavedCalculation>> readHistoryRecords(List<int> ids) {
    reads.addAll(ids);
    return super.readHistoryRecords(ids);
  }
}

void main() {
  late _Database db;
  setUp(() async {
    db = _Database();
    await db.transaction(() async {
      for (var i = 0; i < 151; i++) {
        await db.append(
          CalculationSnapshot(
            formulaId: i == 0 ? 'unit.mass' : 'dry_mass_yield',
            formulaVersion: '1',
            calculatedAt: DateTime.utc(2026, 12),
            inputs: {'mass': (raw: '0.123456789', unit: 'kg', basis: '')},
            results: {'value': (value: 123.456789, unit: 'g', basis: '')},
            memo: i == 0 ? 'old' : null,
          ),
        );
      }
    });
  });
  tearDown(() => db.close());

  testWidgets('SQLite history pages, searches older rows and refreshes edits', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [recordRepositoryProvider.overrideWithValue(db)],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HistoryPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(db.reads, [for (var i = 151; i >= 102; i--) i]);
    expect(
      find.byKey(const ValueKey('history-filter-unit_conversion')),
      findsOneWidget,
    );
    final scroll = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    for (var i = 0; i < 4 && db.reads.length == 50; i++) {
      scroll.jumpTo(scroll.maxScrollExtent);
      await tester.pumpAndSettle();
    }
    expect(db.reads.length, 100);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('history-search'));
    final oldest = find.byKey(const ValueKey('history-detail-1'));
    await tester.enterText(search, 'old 123.457');
    await tester.pumpAndSettle();
    expect(oldest, findsOneWidget);
    db.reads.clear();
    await db.updateMemo(1, 'new');
    await tester.pumpAndSettle();
    expect(oldest, findsNothing);
    expect(db.reads, [1]);
    await container
        .read(calculatorPrecisionStoreProvider)
        .setDecimalPlaces('unit_conversion', 2);
    await tester.enterText(search, 'new 123.46');
    await tester.pumpAndSettle();
    expect(oldest, findsOneWidget);
    await db.deleteById(1);
    await tester.pumpAndSettle();
    expect(oldest, findsNothing);
    expect(
      find.byKey(const ValueKey('history-filter-unit_conversion')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(seconds: 1));
  });
}
