import 'puzzle_features.dart';

int personalSeed(DateTime day, bool seasonal) =>
    dailyUtcDate(day).millisecondsSinceEpoch ~/ 86400000 * 1009 +
    (seasonal ? 623 : 197);

/// Only actual recorded actions; not a diagnosis of a player's reasoning.
Map<String, Object> summarizeActions(List<Map<String, Object?>> actions) {
  final counts = <String, int>{};
  final hints = <String, int>{};
  for (final action in actions) {
    final type = action['type'];
    if (type is! String) continue;
    if (const [
      'entry',
      'note',
      'erase',
      'undo',
      'redo',
      'hint',
    ].contains(type)) {
      counts[type] = (counts[type] ?? 0) + 1;
    }
    if (type == 'entry' && action['wrong'] == true) {
      counts['wrong'] = (counts['wrong'] ?? 0) + 1;
    }
    if (type == 'hint' && action['technique'] is String) {
      final name = action['technique'] as String;
      if (const [
        'nakedSingle',
        'hiddenSingle',
        'lockedCandidates',
        'nakedPair',
        'hiddenPair',
        'xWing',
        'xyWing',
        'swordfish',
        'answerReveal',
      ].contains(name)) {
        hints[name] = (hints[name] ?? 0) + 1;
      }
    }
  }
  return {'counts': counts, 'hints': hints, 'sampled': actions.length};
}

Map<String, int> aggregateProcess(
  Iterable<Map<String, dynamic>> records,
  String group,
) {
  final result = <String, int>{};
  for (final record in records) {
    final summary = record['processSummary'];
    if (summary is! Map || summary[group] is! Map) continue;
    for (final entry in (summary[group] as Map).entries) {
      if (entry.key is String &&
          entry.value is int &&
          (entry.value as int) >= 0 &&
          (entry.value as int) <= 500) {
        final key = entry.key as String;
        result[key] = (result[key] ?? 0) + (entry.value as int);
      }
    }
  }
  return result;
}

bool hasSeasonAchievement(Set<String> days) {
  final groups = <int, int>{};
  for (final day in days) {
    final date = DateTime.tryParse('${day}T00:00:00Z');
    if (date == null || utcDay(date) != day) continue;
    final year = date.month == 12 ? date.year + 1 : date.year;
    final quarter = (date.month % 12) ~/ 3;
    final key = year * 4 + quarter;
    groups[key] = (groups[key] ?? 0) + 1;
  }
  return groups.values.any((n) => n >= 10);
}

Map<String, Map<String, dynamic>> readThemePresets(Object? raw) {
  final result = <String, Map<String, dynamic>>{};
  if (raw is! Map) return result;
  for (final item in raw.entries) {
    if (result.length >= 20) break;
    if (item.key is! String ||
        (item.key as String).trim().isEmpty ||
        (item.key as String).length > 40 ||
        item.value is! Map) {
      continue;
    }
    final data = item.value as Map;
    if (data['color'] is! int ||
        !const ['default', 'mono', 'serif'].contains(data['font']) ||
        !const ['classic', 'soft', 'strong'].contains(data['grid'])) {
      continue;
    }
    result[item.key as String] = {
      'color': ((data['color'] as int) & 0xffffff) | 0xff000000,
      'font': data['font'],
      'grid': data['grid'],
    };
  }
  return result;
}
