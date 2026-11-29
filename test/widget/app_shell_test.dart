import 'package:daily_sudoku/app/data/models/game_state.dart';
import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:daily_sudoku/app/services/purchases/support_service.dart';
import 'package:daily_sudoku/app/services/storage/local_store.dart';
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
  @override
  Future<GameState?> loadGame() async => saved;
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
  }) async {
    final store = MemoryStore(makeGame())..hapticsEnabled = hapticsEnabled;
    Get.put<LocalStore>(store);
    Get.put(SupportService(enabled: false));
    Get.put(AdService());
    await tester.binding.setSurfaceSize(size);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    await tester.pumpWidget(const SudokuApp());
    await tester.pumpAndSettle();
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
      final boardSize = tester.getSize(find.byKey(const ValueKey('sudokuBoard')));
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
    final next = List.generate(81, (i) => i).firstWhere(
      (i) => i != initial && store.saved.puzzle[i] == 0,
    );
    Finder cell(int i) => find.byKey(ValueKey('sudokuCell-$i'));
    BoxDecoration? outline(int i) =>
        tester.widget<Container>(cell(i)).foregroundDecoration as BoxDecoration?;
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
      await tester.tap(find.widgetWithText(FilledButton, 'Hint'));
      await tester.pumpAndSettle();
      expect(store.saved.hints, 1);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(store.saved.hints, 1);
      expect(tester.takeException(), isNull);
      await close(tester);
    },
  );
}
