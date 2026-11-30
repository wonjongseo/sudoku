import 'package:daily_sudoku/app/core/enums/difficulty.dart';
import 'package:daily_sudoku/app/features/puzzle_features.dart';
import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('UTC rollover and existing daily seed stay stable', () {
    final before = DateTime.parse('2026-12-01T08:59:59+09:00');
    final after = DateTime.parse('2026-12-01T09:00:00+09:00');
    expect(dailyUtcDate(before), DateTime.utc(2026, 11, 30));
    expect(dailyUtcDate(after), DateTime.utc(2026, 12, 1));
    expect(dailySeed(before), 20261130);
    expect(dailySeed(after), 20261201);
    expect(dailySeed(after), dailySeed(after.toUtc()));
  });

  test('success wins over retry failures and future dates remain locked', () {
    final records = <Map<String, dynamic>>[
      {'dailyDate': '2026-11-27', 'won': false},
      {'dailyDate': '2026-11-28', 'won': true},
      {'dailyDate': '2026-11-28', 'won': false},
      {'dailyDate': null, 'won': true},
      {'dailyDate': '2026-12-01', 'won': true},
    ];
    final outcomes = dailyOutcomes(records);
    DailyStatus status(int day) => dailyStatusFor(
      DateTime.utc(2026, 11, day),
      today: DateTime.utc(2026, 11, 30),
      outcomes: outcomes,
      activeDate: '2026-11-29',
    );
    expect(status(26), DailyStatus.available);
    expect(status(27), DailyStatus.failed);
    expect(status(28), DailyStatus.completed);
    expect(status(29), DailyStatus.playing);
    expect(status(30), DailyStatus.available);
    expect(status(31), DailyStatus.future);
    expect(
      dailyStatusFor(
        DateTime.utc(2026, 11, 27),
        today: DateTime.utc(2026, 11, 30),
        outcomes: outcomes,
        activeDate: '2026-11-27',
      ),
      DailyStatus.playing,
    );
  });

  test('date seeds produce reproducible unique-solution daily puzzles', () {
    const difficulty = Difficulty.medium;
    final range = difficulty.scoreRange;
    List<int> puzzle(DateTime day) => SudokuEngine.generate(
      seed: dailySeed(day),
      clues: difficulty.clues,
      minimumScore: range.$1,
      maximumScore: range.$2,
    );
    final boards = <String>{};
    for (var day = 26; day <= 32; day++) {
      final date = DateTime.utc(2026, 11, day);
      final first = puzzle(date);
      expect(first, puzzle(date));
      expect(SudokuEngine.countSolutions(first), 1);
      expect(first.where((n) => n != 0).length, difficulty.clues);
      expect(boards.add(first.join()), isTrue);
    }
  });
}
