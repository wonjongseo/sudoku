import 'package:daily_sudoku/app/core/app_translations.dart';
import 'package:daily_sudoku/app/data/models/game_state.dart';
import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:daily_sudoku/app/services/purchases/support_service.dart';
import 'package:daily_sudoku/app/services/storage/local_store.dart';
import 'package:daily_sudoku/app/features/release_tools.dart';
import 'package:daily_sudoku/app/ui/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../unit/play_rules_test.dart' show makeGame;

class _DailyStore extends LocalStore {
  _DailyStore(this.saved, this.history) : super(factory: databaseFactoryFfi);
  GameState? saved;
  final List<Map<String, dynamic>> history;
  final otherSlots = <String, GameState>{};

  @override
  Future<GameState?> loadGame() async => saved;

  @override
  Future<Map<String, GameState>> loadSlots() async {
    final active = await loadGame();
    return active != null && active.status == 'playing'
        ? {...otherSlots, LocalStore.slotFor(active): active}
        : {...otherSlots};
  }

  @override
  Future<bool> microSolved(String day) async => false;

  @override
  Future<List<Map<String, dynamic>>> loadRecords() async => [...history];

  @override
  Future<Map<String, dynamic>?> loadSettings() async => {
    'language': 'en',
    'theme': 'light',
    'autoNotes': false,
    'hapticsEnabled': false,
  };

  @override
  Future<void> saveGame(GameState state) async {
    saved = state;
    otherSlots[LocalStore.slotFor(state)] = state;
  }

  @override
  Future<void> saveSettings(Map<String, Object?> settings) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    Get.testMode = true;
    Get.reset();
  });
  tearDown(() {
    Get.reset();
    Get.testMode = false;
  });

  Future<void> launch(
    WidgetTester tester,
    _DailyStore store,
    DateTime Function() clock,
  ) async {
    Get.put<LocalStore>(store);
    Get.put(SupportService(enabled: false));
    Get.put(AdService());
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('en'),
        home: AppShell(onTheme: (_) {}, onLocale: (_) {}, dailyClock: clock),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder day(String date) => find.byKey(ValueKey('daily-day-$date'));
  Future<void> revealCalendar(WidgetTester tester) async {
    final calendar = find.byKey(const ValueKey('dailyCalendar'));
    if (calendar.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        calendar,
        260,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.pumpAndSettle();
  }

  Future<void> tapDay(WidgetTester tester, String date) async {
    await revealCalendar(tester);
    await tester.ensureVisible(day(date));
    await tester.pumpAndSettle();
    await tester.tap(day(date));
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> record(String date, bool won, GameState game) => {
    'date': '${date}T12:00:00Z',
    'dailyDate': date,
    'won': won,
    'difficulty': 'medium',
    'seconds': 131,
    'mistakes': won ? 1 : 3,
    'hints': 0,
    'puzzle': game.puzzle,
    'frames': [game.puzzle, won ? game.solution : game.board],
  };

  testWidgets(
    'calendar resumes a saved date, opens completed result and replay',
    (tester) async {
      final saved = makeGame()..dailyDate = '2026-11-27';
      final store = _DailyStore(saved, [
        record('2026-11-28', true, saved),
        record('2026-11-29', false, saved),
      ]);
      final other = makeGame()..dailyDate = '2026-11-26';
      store.otherSlots['daily:2026-11-26'] = other;
      await launch(tester, store, () => DateTime.utc(2026, 11, 29, 20));
      await tester.tap(find.text('Records').last);
      await tester.pumpAndSettle();
      await revealCalendar(tester);
      // Future dates are rendered but not tappable.
      expect(tester.widget<InkWell>(day('2026-11-30')).onTap, isNull);
      expect(
        find.descendant(
          of: day('2026-11-28'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: day('2026-11-29'),
          matching: find.byIcon(Icons.close),
        ),
        findsOneWidget,
      );
      await tapDay(tester, '2026-11-28');
      expect(find.byKey(const ValueKey('dailyResultDialog')), findsOneWidget);
      expect(find.text('Time: 02:11'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dailyResultReplay')));
      await tester.pumpAndSettle();
      expect(find.byType(ReplayPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Switching dates resumes independent sessions without replacement.
      await tapDay(tester, '2026-11-26');
      expect(store.saved, same(other));
      await tester.tap(find.text('Records').last);
      await tester.pumpAndSettle();
      await tapDay(tester, '2026-11-27');
      expect(find.byKey(const ValueKey('sudokuBoard')), findsOneWidget);
      expect(store.saved, same(saved));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('open home and calendar update across UTC midnight', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 11, 30, 23, 59, 59);
    final store = _DailyStore(null, [record('2026-11-30', true, makeGame())]);
    await launch(tester, store, () => now);
    final daily = find.byKey(const ValueKey('homeDailyChallenge'));
    expect(
      find.descendant(
        of: daily,
        matching: find.text('Daily challenge completed'),
      ),
      findsOneWidget,
    );
    expect(find.text('2026-11-30 · UTC'), findsOneWidget);
    now = DateTime.utc(2026, 12, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.descendant(of: daily, matching: find.text('Daily challenge')),
      findsOneWidget,
    );
    expect(find.text('2026-12-01 · UTC'), findsOneWidget);
    await tester.tap(find.text('Records').last);
    await tester.pumpAndSettle();
    await revealCalendar(tester);
    expect(day('2026-12-01'), findsOneWidget);
    expect(tester.widget<InkWell>(day('2026-12-02')).onTap, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
