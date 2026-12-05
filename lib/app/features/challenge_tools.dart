/// Separate challenge records from normal and daily statistics.
const timedLimitSeconds = 600;

bool listEqualsInt(Object? a, List<int> b) =>
    a is List &&
    a.length == b.length &&
    List.generate(b.length, (i) => a[i] == b[i]).every((v) => v);

bool numberComplete(List<int> board, List<int> solution, int digit) =>
    digit >= 1 &&
    digit <= 9 &&
    List.generate(
          board.length,
          (i) => i,
        ).where((i) => board[i] == digit && solution[i] == digit).length ==
        9;

double gridLineWidth(String style, bool major) => switch (style) {
  'soft' => major ? 1.3 : .45,
  'strong' => major ? 2.5 : 1.0,
  _ => major ? 1.6 : .7,
};

int endlessRun(List<Map<String, dynamic>> records) {
  var count = 0;
  for (final r in records.where((r) => r['origin'] == 'endless')) {
    if (r['won'] != true) break;
    count++;
  }
  return count;
}

int? personalBest(
  List<Map<String, dynamic>> records,
  String difficulty,
  String? origin,
) {
  final mode = origin ?? 'normal';
  int? best;
  for (final r in records) {
    if (r['won'] != true ||
        r['difficulty'] != difficulty ||
        (r['origin'] ?? 'normal') != mode ||
        r['practiceMode'] == true ||
        r['seconds'] is! int) {
      continue;
    }
    final seconds = r['seconds'] as int;
    if (best == null || seconds < best) best = seconds;
  }
  return best;
}

List<int> mistakeHeat(List<Map<String, dynamic>> records) {
  final counts = List<int>.filled(81, 0);
  for (final r in records) {
    final entries = r['wrongEntries'];
    if (entries is! List) continue;
    for (final i in entries) {
      if (i is int && i >= 0 && i < 81) counts[i]++;
    }
  }
  return counts;
}
