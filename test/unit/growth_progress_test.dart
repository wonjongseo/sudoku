import 'package:daily_sudoku/app/features/growth_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('deduplicates daily wins, counts month and historical streak', () {
    final progress = GrowthProgress([
      for (var day = 1; day <= 7; day++)
        {'won': true, 'dailyDate': '2026-11-0$day', 'mistakes': 0, 'hints': 0},
      {'won': true, 'dailyDate': '2026-11-07'},
      {'won': false, 'dailyDate': '2026-11-08'},
    ], DateTime.utc(2026, 11, 15));
    expect(progress.month, 7);
    expect(progress.monthTotal, 30);
    expect(progress.week, 0);
    expect(progress.longestStreak, 7);
    expect(
      progress.achievements,
      containsAll(['first', 'clean', 'noHint', 'three', 'seven']),
    );
  });

  test('record origin separates quick games and imported puzzles', () {
    final record = {
      'origin': 'quick',
      'won': true,
      'difficulty': 'easy',
      'mistakes': 0,
    };
    expect(matchesRecordFilter(record, 'classic'), isFalse);
    expect(matchesRecordFilter(record, 'quick'), isTrue);
    expect(matchesRecordFilter(record, 'daily'), isFalse);
    expect(matchesRecordFilter(record, 'clean'), isTrue);
    expect(matchesRecordFilter({'dailyDate': '2026-11-07'}, 'daily'), isTrue);
    expect(matchesRecordFilter({}, 'practice'), isFalse);
  });
}
