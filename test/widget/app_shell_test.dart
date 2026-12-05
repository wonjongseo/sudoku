import 'package:daily_sudoku/app/data/models/game_state.dart';
import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:daily_sudoku/app/services/purchases/support_service.dart';
import 'package:daily_sudoku/app/services/storage/local_store.dart';
import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';
import 'package:daily_sudoku/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../unit/play_rules_test.dart' show makeGame;

class MemoryStore extends LocalStore {
  MemoryStore(this.saved) : super(factory: databaseFactoryFfi);
  GameState saved;
  bool hapticsEnabled = true;
  bool hasSavedGame = true;
  @override
  Future<GameState?> loadGame() async => hasSavedGame ? saved : null;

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
  Future<Map<String, dynamic>?> loadSettings() async => {
    'language': 'en',
    'theme': 'light',
    'autoNotes': false,
    'hapticsEnabled': hapticsEnabled,
  };
  @override
  Future<List<Map<String, dynamic>>> loadRecords() async => [];
  @override
  Future<void> saveGame(GameState state) async {
    hasSavedGame = true;
    saved = state;
  }

  @override
  Future<void> saveSettings(Map<String, Object?> settings) async {
    hapticsEnabled = settings['hapticsEnabled'] as bool? ?? true;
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

  Future<MemoryStore> launch(
    WidgetTester tester,
    Size size, {
    double scale = 1,
    bool hapticsEnabled = true,
    bool hasSavedGame = true,
    bool openSavedGame = true,
  }) async {
    final store = MemoryStore(makeGame())
      ..hapticsEnabled = hapticsEnabled
      ..hasSavedGame = hasSavedGame;
    Get.put<LocalStore>(store);
    Get.put(SupportService(enabled: false));
    Get.put(AdService());
    await tester.binding.setSurfaceSize(size);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    await tester.pumpWidget(const SudokuApp());
    await tester.pumpAndSettle();
    if (openSavedGame && hasSavedGame) {
      final resume = find.byKey(const ValueKey('continueGame'));
      await tester.ensureVisible(resume);
      await tester.tap(resume);
      await tester.pumpAndSettle();
    }
    return store;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.binding.setSurfaceSize(null);
  }

  for (final size in [
    const Size(320, 568),
    const Size(852, 393),
    const Size(1024, 768),
  ]) {
    testWidgets('play layout fits ${size.width} x ${size.height}', (
      tester,
    ) async {
      await launch(tester, size, scale: 1.6);
      expect(find.text('Mistakes'), findsOneWidget);
      final boardSize = tester.getSize(
        find.byKey(const ValueKey('sudokuBoard')),
      );
      expect(boardSize.width, closeTo(boardSize.height, .01));
      if (size.width < 700) {
        expect(boardSize.width, closeTo(size.width - 8, .01));
      }
      // Exactly 4, 6 and 9 equally-sized columns at every viewport.
      for (final (key, expected) in [
        ('gameMetricsRow', 4),
        ('gameToolsRow', 6),
        ('gameNumberRow', 9),
      ]) {
        final row = tester.widget<Row>(find.byKey(ValueKey(key)));
        expect(row.children.whereType<Expanded>().length, expected);
      }
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  // Subtract the standard banner's 50 logical pixels from each viewport
  // because the ads plugin is intentionally inactive in widget tests.
  for (final size in [
    const Size(320, 518),
    const Size(390, 794),
    const Size(852, 343),
  ]) {
    for (final hasSavedGame in [true, false]) {
      testWidgets(
        'compact home fits ${size.width}x${size.height}, saved=$hasSavedGame',
        (tester) async {
          await launch(
            tester,
            size,
            scale: 1.6,
            hasSavedGame: hasSavedGame,
            openSavedGame: false,
          );
          final home = find.byKey(const ValueKey('difficultyHome'));
          final grid = find.byKey(const ValueKey('difficultyGrid'));
          final import = find.byKey(const ValueKey('homeImportPuzzle'));
          final daily = find.byKey(const ValueKey('homeDailyChallenge'));
          final header = find.text('Choose difficulty');
          expect(home, findsOneWidget);
          expect(grid, findsOneWidget);
          expect(find.byType(Scrollable), findsNothing);
          final homeRect = tester.getRect(home);
          final screen = Offset.zero & size;
          for (final finder in [grid, import, daily]) {
            final rect = tester.getRect(finder);
            expect(screen.contains(rect.center), isTrue);
            expect(homeRect.contains(rect.center), isTrue);
          }
          expect(
            tester.getCenter(import).dx,
            greaterThan(tester.getCenter(header).dx),
          );
          expect(
            tester.getCenter(import).dy,
            closeTo(tester.getCenter(header).dy, 1),
          );
          final cards = [
            for (final difficulty in ['easy', 'medium', 'hard', 'expert'])
              tester.getRect(find.byKey(ValueKey('difficulty-$difficulty'))),
          ];
          expect(cards[0].center.dy, closeTo(cards[1].center.dy, .01));
          expect(cards[2].center.dy, closeTo(cards[3].center.dy, .01));
          expect(cards[0].center.dx, closeTo(cards[2].center.dx, .01));
          expect(cards[1].center.dx, closeTo(cards[3].center.dx, .01));
          expect(cards[0].center.dy, lessThan(cards[2].center.dy));
          expect(cards[0].center.dx, lessThan(cards[1].center.dx));
          for (final card in cards) {
            expect(card.height, greaterThanOrEqualTo(48));
            expect(card.width, greaterThanOrEqualTo(48));
          }
          expect(tester.takeException(), isNull);
          await close(tester);
        },
      );
    }
  }

  testWidgets('home import code remains accessible on the heading row', (
    tester,
  ) async {
    await launch(tester, const Size(390, 844), openSavedGame: false);
    await tester.tap(find.byKey(const ValueKey('homeImportPuzzle')));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('difficultyHome')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('fresh launch displays all four difficulties', (tester) async {
    await launch(
      tester,
      const Size(420, 900),
      hasSavedGame: false,
      openSavedGame: false,
    );
    expect(find.byKey(const ValueKey('difficultyHome')), findsOneWidget);
    expect(find.byKey(const ValueKey('sudokuBoard')), findsNothing);
    expect(find.byKey(const ValueKey('continueGame')), findsNothing);
    for (final difficulty in ['easy', 'medium', 'hard', 'expert']) {
      expect(find.byKey(ValueKey('difficulty-$difficulty')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('saved game opens only after Continue and home stops timer', (
    tester,
  ) async {
    final store = await launch(
      tester,
      const Size(420, 900),
      openSavedGame: false,
    );
    final board = [...store.saved.board];
    final elapsed = store.saved.elapsedSeconds;
    expect(find.text('Choose difficulty'), findsOneWidget);
    expect(find.byKey(const ValueKey('sudokuBoard')), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(store.saved.elapsedSeconds, elapsed);
    final resume = find.byKey(const ValueKey('continueGame'));
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sudokuBoard')), findsOneWidget);
    expect(store.saved.board, board);
    await tester.pump(const Duration(seconds: 2));
    expect(store.saved.elapsedSeconds, greaterThan(elapsed));
    final back = find.byKey(const ValueKey('backToDifficulty'));
    await tester.ensureVisible(back);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('difficultyHome')), findsOneWidget);
    expect(find.byKey(const ValueKey('sudokuBoard')), findsNothing);
    final savedTime = store.saved.elapsedSeconds;
    await tester.pump(const Duration(seconds: 5));
    expect(store.saved.elapsedSeconds, savedTime);
    expect(store.saved.board, board);
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sudokuBoard')), findsOneWidget);
    expect(store.saved.board, board);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('difficulty selection protects saved game and tabs remain', (
    tester,
  ) async {
    final store = await launch(
      tester,
      const Size(420, 900),
      openSavedGame: false,
    );
    final before = [...store.saved.board];
    final expert = find.byKey(const ValueKey('difficulty-expert'));
    await tester.ensureVisible(expert);
    await tester.tap(expert);
    await tester.pumpAndSettle();
    expect(
      find.text('Start a new puzzle? Current progress will be replaced.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(store.saved.board, before);
    expect(find.byKey(const ValueKey('difficultyHome')), findsOneWidget);
    await tester.tap(find.text('Records').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(find.byKey(const ValueKey('difficultyHome')), findsNothing);
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );
    await tester.tap(find.text('Play').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('difficultyHome')), findsOneWidget);
    expect(store.saved.board, before);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  void observeHaptics(WidgetTester tester, List<String> calls) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        calls.add(call.arguments?.toString() ?? 'vibrate');
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
  }

  testWidgets('selected cell has a complete outline and native haptics', (
    tester,
  ) async {
    final store = await launch(tester, const Size(420, 900));
    final calls = <String>[];
    observeHaptics(tester, calls);
    final initial = store.saved.selected;
    final next = List.generate(
      81,
      (i) => i,
    ).firstWhere((i) => i != initial && store.saved.puzzle[i] == 0);
    Finder cell(int i) => find.byKey(ValueKey('sudokuCell-$i'));
    BoxDecoration? outline(int i) =>
        tester.widget<Container>(cell(i)).foregroundDecoration
            as BoxDecoration?;
    expect((outline(initial)!.border as Border).isUniform, isTrue);
    expect(outline(next), isNull);
    await tester.ensureVisible(cell(next));
    await tester.tap(cell(next));
    await tester.pumpAndSettle();
    expect(outline(initial), isNull);
    final border = outline(next)!.border as Border;
    expect(border.isUniform, isTrue);
    expect(border.top.width, 2.5);
    expect(border.top.color, const Color(0xff086044));
    expect(calls, ['HapticFeedbackType.mediumImpact']);
    await tester.tap(cell(next));
    await tester.pumpAndSettle();
    expect(calls, [
      'HapticFeedbackType.mediumImpact',
      'HapticFeedbackType.mediumImpact',
    ]);
    final buttons = find.descendant(
      of: find.byKey(const ValueKey('gameNumberRow')),
      matching: find.byType(FilledButton),
    );
    final answer = store.saved.solution[next];
    await tester.ensureVisible(buttons.at(answer - 1));
    await tester.tap(buttons.at(answer - 1));
    await tester.pumpAndSettle();
    expect(store.saved.board[next], answer);
    expect(calls.last, 'HapticFeedbackType.mediumImpact');
    final wrong = List.generate(9, (i) => i + 1).firstWhere(
      (n) =>
          n != answer &&
          tester.widget<FilledButton>(buttons.at(n - 1)).onPressed != null,
    );
    await tester.tap(buttons.at(wrong - 1));
    await tester.pumpAndSettle();
    expect(store.saved.board[next], wrong);
    expect(calls.last, 'HapticFeedbackType.heavyImpact');
    expect(store.saved.mistakes, 1);
    await close(tester);
  });

  testWidgets('wrong cell stays marked after notice and selection change', (
    tester,
  ) async {
    final store = await launch(tester, const Size(420, 900));
    final calls = <String>[];
    observeHaptics(tester, calls);
    final target = store.saved.selected;
    final answer = store.saved.solution[target];
    Finder cell(int i) => find.byKey(ValueKey('sudokuCell-$i'));
    final wrongMark = find.byKey(ValueKey('wrongCellMark-$target'));
    final notice = find.byKey(const ValueKey('mistakeNotice'));
    final counter = find.byKey(const ValueKey('mistakeCounter'));
    final buttons = find.descendant(
      of: find.byKey(const ValueKey('gameNumberRow')),
      matching: find.byType(FilledButton),
    );
    final wrong = List.generate(9, (i) => i + 1).firstWhere(
      (n) =>
          n != answer &&
          tester.widget<FilledButton>(buttons.at(n - 1)).onPressed != null,
    );
    await tester.ensureVisible(buttons.at(wrong - 1));
    final boardSize = tester.getSize(find.byKey(const ValueKey('sudokuBoard')));
    await tester.tap(buttons.at(wrong - 1));
    await tester.pump();
    expect(store.saved.mistakes, 1);
    expect(notice, findsOneWidget);
    expect(find.text('Mistake! Chances left: 2'), findsOneWidget);
    expect(wrongMark, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(calls, [
      'HapticFeedbackType.heavyImpact',
      'HapticFeedbackType.heavyImpact',
    ]);
    BoxDecoration bg() =>
        tester.widget<Container>(cell(target)).decoration! as BoxDecoration;
    Border outline() =>
        (tester.widget<Container>(cell(target)).foregroundDecoration!
                    as BoxDecoration)
                .border!
            as Border;
    expect(bg().color, const Color(0xffffdfe3));
    expect(outline().top.color, const Color(0xffd22740));
    expect(outline().top.width, 3.0);
    final counterBg =
        tester.widget<DecoratedBox>(counter).decoration as BoxDecoration;
    expect(counterBg.color, const Color(0xffffdfe3));
    expect(
      tester.getSize(find.byKey(const ValueKey('sudokuBoard'))),
      boardSize,
    );

    final other = List.generate(
      81,
      (i) => i,
    ).firstWhere((i) => i != target && store.saved.puzzle[i] == 0);
    await tester.ensureVisible(cell(other));
    await tester.tap(cell(other));
    await tester.pumpAndSettle();
    expect(bg().color, const Color(0xffffdfe3));
    expect(outline().top.width, 1.8);
    expect(wrongMark, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(notice, findsNothing);
    expect(wrongMark, findsOneWidget);

    await tester.ensureVisible(cell(target));
    await tester.tap(cell(target));
    await tester.pumpAndSettle();
    await tester.ensureVisible(buttons.at(answer - 1));
    await tester.tap(buttons.at(answer - 1));
    await tester.pumpAndSettle();
    expect(store.saved.board[target], answer);
    expect(store.saved.mistakes, 1);
    expect(wrongMark, findsNothing);
    expect(bg().color, isNot(const Color(0xffffdfe3)));
    expect(outline().top.color, const Color(0xff086044));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('practice error gives notice without haptics when disabled', (
    tester,
  ) async {
    final store = await launch(
      tester,
      const Size(420, 900),
      hapticsEnabled: false,
    );
    store.saved.practiceMode = true;
    final calls = <String>[];
    observeHaptics(tester, calls);
    final answer = store.saved.solution[store.saved.selected];
    final buttons = find.descendant(
      of: find.byKey(const ValueKey('gameNumberRow')),
      matching: find.byType(FilledButton),
    );
    final wrong = List.generate(9, (i) => i + 1).firstWhere(
      (n) =>
          n != answer &&
          tester.widget<FilledButton>(buttons.at(n - 1)).onPressed != null,
    );
    await tester.ensureVisible(buttons.at(wrong - 1));
    await tester.tap(buttons.at(wrong - 1));
    await tester.pumpAndSettle();
    expect(find.text('Mistake! Practice mode'), findsOneWidget);
    expect(find.text('1/∞'), findsOneWidget);
    expect(store.saved.mistakes, 1);
    expect(calls, isEmpty);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('haptics preference is restored and can be changed', (
    tester,
  ) async {
    final store = await launch(
      tester,
      const Size(420, 900),
      hapticsEnabled: false,
    );
    final calls = <String>[];
    observeHaptics(tester, calls);
    final next = (store.saved.selected + 1) % 81;
    final target = find.byKey(ValueKey('sudokuCell-$next'));
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    final toggle = find.widgetWithText(
      SwitchListTile,
      'Touch feedback (haptics)',
    );
    await tester.ensureVisible(toggle);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    final testButton = find.byKey(const ValueKey('testHaptics'));
    expect(tester.widget<OutlinedButton>(testButton).onPressed, isNull);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(store.hapticsEnabled, isTrue);
    expect(calls.last, 'HapticFeedbackType.mediumImpact');
    await tester.ensureVisible(testButton);
    await tester.tap(testButton);
    await tester.pumpAndSettle();
    expect(calls.last, 'HapticFeedbackType.heavyImpact');
    await close(tester);
  });

  testWidgets(
    'hint confirmation is free; revealing then cancelling uses one hint',
    (tester) async {
      final store = await launch(tester, const Size(420, 900));
      final hint = find.text('Hint').last;
      await tester.ensureVisible(hint);
      await tester.tap(hint);
      await tester.pumpAndSettle();
      expect(store.saved.hints, 0);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(store.saved.hints, 0);
      await tester.ensureVisible(hint);
      await tester.tap(hint);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('revealSelectedCellHint')));
      await tester.pumpAndSettle();
      expect(store.saved.hints, 1);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(store.saved.hints, 1);
      expect(tester.takeException(), isNull);
      await close(tester);
    },
  );

  testWidgets('selected cell hint never fills a different cell', (
    tester,
  ) async {
    final store = await launch(tester, const Size(420, 900));
    final before = [...store.saved.board];
    final logical = SudokuEngine.findHint(before);
    expect(logical, isNotNull);
    final alternatives = List.generate(
      81,
      (i) => i,
    ).where((i) => before[i] == 0 && !logical!.cells.contains(i)).toList();
    expect(alternatives, isNotEmpty);
    final target = alternatives.firstWhere(
      (i) => SudokuEngine.findHintForCell(before, i) == null,
      orElse: () => alternatives.first,
    );
    final cell = find.byKey(ValueKey('sudokuCell-$target'));
    await tester.ensureVisible(cell);
    await tester.tap(cell);
    await tester.pumpAndSettle();
    final hint = find.text('Hint').last;
    await tester.ensureVisible(hint);
    await tester.tap(hint);
    await tester.pumpAndSettle();
    expect(find.text('Whole-board logic hint'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('revealSelectedCellHint')));
    await tester.pumpAndSettle();
    expect(store.saved.board, before);
    expect(store.saved.hints, 1);
    expect(
      find.textContaining('R${target ~/ 9 + 1}C${target % 9 + 1}'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await tester.pumpAndSettle();
    final expected = [...before]..[target] = store.saved.solution[target];
    expect(store.saved.board, expected);
    expect(store.saved.selected, target);
    expect(store.saved.hints, 1);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('hint on a given cell does not consume a hint', (tester) async {
    final store = await launch(tester, const Size(420, 900));
    final before = [...store.saved.board];
    final target = before.indexWhere((value) => value != 0);
    final cell = find.byKey(ValueKey('sudokuCell-$target'));
    await tester.ensureVisible(cell);
    await tester.tap(cell);
    await tester.pumpAndSettle();
    final hint = find.text('Hint').last;
    await tester.ensureVisible(hint);
    await tester.tap(hint);
    await tester.pumpAndSettle();
    expect(find.text('Select an empty cell to use a hint.'), findsOneWidget);
    expect(store.saved.hints, 0);
    expect(store.saved.board, before);
    expect(find.byKey(const ValueKey('revealSelectedCellHint')), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await close(tester);
  });
}
