import '../core/enums/difficulty.dart';
import 'puzzle_features.dart';

/// UTC calendar periods include today and exclude future records.
bool withinRecordPeriod(Map<String, dynamic> record, int days, DateTime now) {
  if (days == 0) return true;
  if (days < 0 || record['date'] is! String) return false;
  final date = DateTime.tryParse(record['date'] as String);
  if (date == null) return false;
  final today = dailyUtcDate(now);
  final day = dailyUtcDate(date);
  return !day.isAfter(today) &&
      !day.isBefore(today.subtract(Duration(days: days - 1)));
}

/// A conservative, deterministic recommendation using recent classic results.
Difficulty recommendedDifficulty(List<Map<String, dynamic>> records) {
  final recent = records
      .where(
        (r) =>
            !const [
              'quick',
              'import',
              'replay',
              'timed',
              'endless',
              'personal',
              'season',
            ].contains(r['origin']) &&
            r['practiceMode'] != true &&
            r['dailyDate'] == null,
      )
      .take(16)
      .toList();
  if (recent.isEmpty) return Difficulty.easy;
  final name = recent.first['difficulty'];
  final level = Difficulty.values.firstWhere(
    (d) => d.name == name,
    orElse: () => Difficulty.easy,
  );
  final same = recent
      .where((r) => r['difficulty'] == level.name)
      .take(8)
      .toList();
  final wins = same.where((r) => r['won'] == true).length;
  final clean = same
      .where((r) => r['won'] == true && r['hints'] == 0 && r['mistakes'] == 0)
      .length;
  if (same.length >= 3 && clean == same.length ||
      same.length >= 5 &&
          wins / same.length >= .8 &&
          clean / same.length >= .6) {
    return Difficulty.values[(level.index + 1).clamp(
      0,
      Difficulty.values.length - 1,
    )];
  }
  if (same.length >= 2 && wins * 2 < same.length ||
      same.length >= 5 &&
          same
                      .where(
                        (r) =>
                            r['won'] != true ||
                            (r['hints'] is int && (r['hints'] as int) >= 2),
                      )
                      .length /
                  same.length >=
              .6) {
    return Difficulty.values[(level.index - 1).clamp(
      0,
      Difficulty.values.length - 1,
    )];
  }
  return level;
}
