import 'package:daily_sudoku/app/core/app_translations.dart';
import 'package:daily_sudoku/app/data/models/game_state.dart';
import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:daily_sudoku/app/services/purchases/support_service.dart';
import 'package:daily_sudoku/app/services/storage/local_store.dart';
import 'package:daily_sudoku/app/ui/game_over_view.dart';
import 'package:daily_sudoku/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../unit/play_rules_test.dart' show makeGame;

class _ResultStore extends LocalStore {
  _ResultStore(this.saved) : super(factory: databaseFactoryFfi);
  GameState saved;
  final finished = <Map<String, dynamic>>[];

  @override
  Future<GameState?> loadGame() async => saved;

  @override
  Future<Map<String, GameState>> loadSlots() async {
    final active = await loadGame();
    return active != null && active.status == 'playing'
        ? {LocalStore.slotFor(active): active}
        : {};
  }

  @override
  Future<bool> microSolved(String day) async => false;

  @override
  Future<void> saveGame(GameState state) async {
    saved = state;
  }

  @override
  Future<Map<String, dynamic>?> loadSettings() async => {
    'language': 'en',
    'theme': 'light',
    'autoNotes': false,
    'hapticsEnabled': false,
  };

  @override
  Future<void> saveSettings(Map<String, Object?> settings) async {}

  @override
  Future<List<Map<String, dynamic>>> loadRecords() async => [...finished];

  @override
  Future<void> finishGame(GameState state, Map<String, Object?> record) async {
    saved = state;
    finished.add(Map<String, dynamic>.from(record));
  }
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

  final mascot = find.byKey(const ValueKey('lossMascot'));
  final animation = find.byKey(const ValueKey('lossMascotAnimation'));
  final tryAgain = find.byKey(const ValueKey('lossTryAgain'));

  for (final (size, dark, reduced, scale) in [
    (const Size(390, 750), false, false, 1.0),
    (const Size(320, 450), true, false, 1.6),
    (const Size(852, 343), true, true, 1.6),
  ]) {
    testWidgets('loss layout: $size, dark=$dark, reduced=$reduced', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var retries = 0;
      var replayed = false;
      var shared = false;
      var code = false;
      var records = false;
      await tester.pumpWidget(
        GetMaterialApp(
          translations: AppTranslations(),
          locale: const Locale('en'),
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: reduced,
              textScaler: TextScaler.linear(scale),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: GameOverView(
              difficulty: 'Medium',
              elapsed: '02:11',
              mistakes: 3,
              hints: 1,
              onTryAgain: () => retries++,
              onShare: () => shared = true,
              onReplay: () => replayed = true,
              onPuzzleCode: () => code = true,
              onRecords: () => records = true,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(mascot, findsOneWidget);
      expect(animation, reduced ? findsNothing : findsOneWidget);
      if (!reduced) {
        final before = tester.widget<CustomPaint>(mascot).painter;
        await tester.pump(const Duration(milliseconds: 450));
        expect(tester.widget<CustomPaint>(mascot).painter, isNot(same(before)));
      }
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.text('Three mistakes ended this round.'), findsOneWidget);
      expect(find.text('3/3'), findsOneWidget);
      for (final key in [
        'lossTryAgain',
        'lossReplay',
        'lossShare',
        'lossPuzzleCode',
        'lossRecords',
      ]) {
        final button = find.byKey(ValueKey(key));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }
      expect(retries, 1);
      expect(replayed && shared && code && records, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('third mistake keeps one loss record and opens the new result', (
    tester,
  ) async {
    final store = _ResultStore(makeGame());
    Get.put<LocalStore>(store);
    Get.put(SupportService(enabled: false));
    Get.put(AdService());
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const SudokuApp());
    await tester.pumpAndSettle();

    final resume = find.byKey(const ValueKey('continueGame'));
    await tester.ensureVisible(resume);
    await tester.tap(resume);
    await tester.pumpAndSettle();

    final answer = store.saved.solution[store.saved.selected];
    final buttons = find.descendant(
      of: find.byKey(const ValueKey('gameNumberRow')),
      matching: find.byType(FilledButton),
    );
    final wrongDigits = List.generate(9, (i) => i + 1)
        .where(
          (n) =>
              n != answer &&
              tester.widget<FilledButton>(buttons.at(n - 1)).onPressed != null,
        )
        .take(3)
        .toList();
    expect(wrongDigits, hasLength(3));
    for (var i = 0; i < wrongDigits.length; i++) {
      final button = buttons.at(wrongDigits[i] - 1);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(store.saved.mistakes, i + 1);
      if (i < 2) {
        expect(store.saved.status, 'playing');
        expect(mascot, findsNothing);
        expect(store.finished, isEmpty);
      }
    }
    expect(store.saved.status, 'over');
    expect(store.finished, hasLength(1));
    expect(store.finished.single['won'], isFalse);
    expect(store.finished.single['mistakes'], 3);
    expect(find.byType(GameOverView), findsOneWidget);
    expect(find.text('So close!'), findsOneWidget);
    expect(find.byKey(const ValueKey('sudokuBoard')), findsNothing);

    await tester.ensureVisible(tryAgain);
    await tester.tap(tryAgain);
    await tester.pumpAndSettle();
    expect(find.byType(GameOverView), findsNothing);
    expect(find.text('Choose difficulty'), findsOneWidget);
    expect(store.finished, hasLength(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
