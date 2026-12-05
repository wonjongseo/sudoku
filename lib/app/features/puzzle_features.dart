import '../core/enums/difficulty.dart';
import '../sudoku/engine/sudoku_engine.dart';

class PuzzleCode {
  static String encode(List<int> puzzle, Difficulty difficulty) =>
      'SDK1:${difficulty.name}:${puzzle.join()}';

  static (List<int>, Difficulty) decode(String input) {
    final parts = input.trim().split(':');
    if (parts.length != 3 ||
        parts.first != 'SDK1' ||
        !RegExp(r'^[0-9]{81}$').hasMatch(parts[2])) {
      throw const FormatException('Invalid puzzle code');
    }
    if (!Difficulty.values.any((d) => d.name == parts[1])) {
      throw const FormatException('Invalid difficulty');
    }
    final difficulty = Difficulty.values.byName(parts[1]);
    final puzzle = parts[2].split('').map(int.parse).toList();
    if (!SudokuEngine.isValidPartial(puzzle) ||
        puzzle.where((v) => v != 0).length < 17 ||
        !puzzle.contains(0) ||
        SudokuEngine.countSolutions(puzzle) != 1) {
      throw const FormatException('Puzzle must have one unique solution');
    }
    return (puzzle, difficulty);
  }
}

String utcDay(DateTime value) =>
    value.toUtc().toIso8601String().substring(0, 10);

Set<String> dailyWins(List<Map<String, dynamic>> records) => {
  for (final item in records)
    if (item['won'] == true && item['dailyDate'] is String)
      item['dailyDate'] as String,
};

int dailyStreak(List<Map<String, dynamic>> records, {DateTime? now}) {
  final wins = dailyWins(records);
  var date = (now ?? DateTime.now()).toUtc();
  if (!wins.contains(utcDay(date))) {
    date = date.subtract(const Duration(days: 1));
  }
  var count = 0;
  while (wins.contains(utcDay(date))) {
    count++;
    date = date.subtract(const Duration(days: 1));
  }
  return count;
}

/// Every daily puzzle uses the calendar day in UTC, never the device timezone.
DateTime dailyUtcDate(DateTime value) {
  final utc = value.toUtc();
  return DateTime.utc(utc.year, utc.month, utc.day);
}

/// Preserve the original deterministic seed and all released daily puzzles.
int dailySeed(DateTime value) {
  final date = dailyUtcDate(value);
  return date.year * 10000 + date.month * 100 + date.day;
}

enum DailyStatus { available, playing, failed, completed, future }

/// A win takes precedence over failed retries of the same puzzle.
Map<String, bool> dailyOutcomes(List<Map<String, dynamic>> records) {
  final outcomes = <String, bool>{};
  for (final record in records) {
    final date = record['dailyDate'];
    final won = record['won'];
    if (date is String && won is bool) {
      outcomes[date] = won || (outcomes[date] ?? false);
    }
  }
  return outcomes;
}

DailyStatus dailyStatusFor(
  DateTime date, {
  required DateTime today,
  required Map<String, bool> outcomes,
  String? activeDate,
}) {
  final day = dailyUtcDate(date);
  if (day.isAfter(dailyUtcDate(today))) return DailyStatus.future;
  final key = utcDay(day);
  if (outcomes[key] == true) return DailyStatus.completed;
  if (key == activeDate) return DailyStatus.playing;
  if (outcomes[key] == false) return DailyStatus.failed;
  return DailyStatus.available;
}
