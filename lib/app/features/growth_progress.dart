import 'puzzle_features.dart';

/// Derive achievements locally from real wins; never grant game rewards.
class GrowthProgress {
  GrowthProgress(List<Map<String, dynamic>> records, DateTime now)
      : today = dailyUtcDate(now),
        wins = records.where((r) => r['won'] == true &&
            r['origin'] != 'quick' && r['origin'] != 'import' &&
            r['practiceMode'] != true).toList(),
        dailyDates = dailyWins(records).where((key) {
          final parsed = DateTime.tryParse('${key}T00:00:00Z');
          return parsed != null && utcDay(parsed) == key &&
              !parsed.isAfter(dailyUtcDate(now));
        }).toSet();

  final DateTime today;
  final List<Map<String, dynamic>> wins;
  final Set<String> dailyDates;

  int get week => List.generate(7, (i) => utcDay(today.subtract(Duration(days: i))))
      .where(dailyDates.contains).length;

  int get month => dailyDates.where((d) => d.startsWith(utcDay(today).substring(0, 7))).length;

  int get monthTotal => DateTime.utc(today.year, today.month + 1, 0).day;

  int get longestStreak {
    var best = 0;
    for (final value in dailyDates) {
      final parsed = DateTime.tryParse('${value}T00:00:00Z');
      if (parsed == null || dailyDates.contains(utcDay(parsed.subtract(const Duration(days: 1))))) continue;
      var date = parsed;
      var count = 0;
      while (dailyDates.contains(utcDay(date))) {
        count++;
        date = date.add(const Duration(days: 1));
      }
      if (count > best) best = count;
    }
    return best;
  }

  Set<String> get achievements => {
    if (wins.isNotEmpty) 'first',
    if (wins.any((r) => r['mistakes'] == 0)) 'clean',
    if (wins.any((r) => r['hints'] == 0)) 'noHint',
    if (longestStreak >= 3) 'three',
    if (longestStreak >= 7) 'seven',
    if (wins.any((r) => r['difficulty'] == 'expert' && r['origin'] != 'import' && r['origin'] != 'quick' && r['practiceMode'] != true)) 'expert',
  };
}

bool matchesRecordFilter(Map<String, dynamic> record, String filter) {
  return switch (filter) {
    'classic' => record['origin'] != 'quick',
    'daily' => record['dailyDate'] is String,
    'normal' => record['dailyDate'] == null && record['origin'] != 'quick' && record['origin'] != 'import',
    'quick' => record['origin'] == 'quick',
    'import' => record['origin'] == 'import',
    'practice' => record['practiceMode'] == true,
    'clean' => record['won'] == true && record['mistakes'] == 0,
    'noHint' => record['won'] == true && record['hints'] == 0,
    'easy' || 'medium' || 'hard' || 'expert' => record['difficulty'] == filter,
    _ => true,
  };
}
