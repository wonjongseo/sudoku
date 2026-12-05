import 'dart:math';

enum SpecialistKind { killer, jigsaw, samurai, large }

class SumCage {
  const SumCage(this.cells, this.total);
  final List<int> cells;
  final int total;
}

/// Cells use a square canvas; -1 denotes an inactive Samurai cell.
class SpecialistPuzzle {
  SpecialistPuzzle(
    this.kind,
    this.side,
    this.digits,
    this.givens,
    this.solution,
    this.units,
    this.regions,
    this.cages,
  );
  final SpecialistKind kind;
  final int side, digits;
  final List<int> givens, solution, regions;
  final List<List<int>> units;
  final List<SumCage> cages;

  static SpecialistPuzzle generate(SpecialistKind kind, int seed) {
    final random = Random(seed);
    final side = kind == SpecialistKind.samurai
        ? 21
        : kind == SpecialistKind.large
        ? 16
        : 9;
    final digits = kind == SpecialistKind.large ? 16 : 9;
    final box = digits == 16 ? 4 : 3;
    final solution = List<int>.filled(side * side, -1);
    final regions = List<int>.filled(side * side, -1);
    final units = <List<int>>[];
    final cages = <SumCage>[];
    final regionUnits = <List<int>>[];
    final origins = kind == SpecialistKind.samurai
        ? [(6, 6), (0, 0), (0, 12), (12, 0), (12, 12)]
        : [(0, 0)];
    for (final (top, left) in origins) {
      final values = List.generate(digits, (i) => i + 1)..shuffle(random);
      final columns = List.generate(digits, (i) => i);
      if (kind == SpecialistKind.jigsaw) {
        columns[0] = 1;
        columns[1] = 2;
        columns[2] = 0;
      }
      int index(int r, int c) => (top + r) * side + left + c;
      int raw(int r, int c) => (r * box + r ~/ box + columns[c]) % digits;
      final fixed = <int, int>{};
      for (var r = 0; r < digits; r++) {
        for (var c = 0; c < digits; c++) {
          final existing = solution[index(r, c)];
          if (existing > 0) fixed[raw(r, c)] = existing;
        }
      }
      final remaining = values.where((v) => !fixed.containsValue(v)).iterator;
      final map = List.generate(digits, (i) {
        if (fixed.containsKey(i)) return fixed[i]!;
        remaining.moveNext();
        return remaining.current;
      });
      for (var r = 0; r < digits; r++) {
        for (var c = 0; c < digits; c++) {
          final i = index(r, c);
          if (solution[i] > 0 && solution[i] != map[raw(r, c)]) {
            throw StateError('Overlap mismatch');
          }
          solution[i] = map[raw(r, c)];
        }
        units.add([for (var c = 0; c < digits; c++) index(r, c)]);
        units.add([for (var c = 0; c < digits; c++) index(c, r)]);
      }
      for (var r = 0; r < digits; r += box) {
        for (var c = 0; c < digits; c += box) {
          final cells = [
            for (var dr = 0; dr < box; dr++)
              for (var dc = 0; dc < box; dc++) index(r + dr, c + dc),
          ];
          final id = regionUnits.length;
          regionUnits.add(cells);
          for (final i in cells) {
            if (regions[i] < 0) regions[i] = id;
          }
        }
      }
    }
    if (kind == SpecialistKind.jigsaw) {
      // Exchange equal digits on opposite edges of two adjacent boxes.
      // The exchanged cells remain connected to their new region.
      for (final band in [0, 3, 6]) {
        final left = band * 9 + 2;
        final right = (band + 2) * 9 + 3;
        if (solution[left] != solution[right]) {
          throw StateError('Jigsaw seed mismatch');
        }
        final a = regions[left], b = regions[right];
        regionUnits[a].remove(left);
        regionUnits[a].add(right);
        regionUnits[b].remove(right);
        regionUnits[b].add(left);
        regions[left] = b;
        regions[right] = a;
      }
    }
    units.addAll(regionUnits);
    if (kind == SpecialistKind.killer) {
      final free = {for (var i = 0; i < 81; i++) i};
      final order = free.toList()..shuffle(random);
      for (final start in order) {
        if (!free.remove(start)) continue;
        final cells = [start];
        final target = 2 + random.nextInt(2);
        while (cells.length < target) {
          final neighbors = <int>{};
          for (final i in cells) {
            final r = i ~/ 9, c = i % 9;
            if (r > 0) neighbors.add(i - 9);
            if (r < 8) neighbors.add(i + 9);
            if (c > 0) neighbors.add(i - 1);
            if (c < 8) neighbors.add(i + 1);
          }
          final choices =
              neighbors
                  .where(
                    (i) =>
                        free.contains(i) &&
                        !cells.any((j) => solution[j] == solution[i]),
                  )
                  .toList()
                ..shuffle(random);
          if (choices.isEmpty) break;
          free.remove(choices.first);
          cells.add(choices.first);
        }
        cages.add(
          SumCage(cells, cells.fold<int>(0, (s, i) => s + solution[i])),
        );
      }
    }
    final givens = [...solution];
    final result = SpecialistPuzzle(
      kind,
      side,
      digits,
      givens,
      solution,
      units,
      regions,
      cages,
    );
    if (result.countSolutions(solution) != 1) throw StateError('Invalid seed');
    final order = [
      for (var i = 0; i < solution.length; i++)
        if (solution[i] > 0) i,
    ]..shuffle(random);
    final target = kind == SpecialistKind.killer
        ? 60
        : kind == SpecialistKind.samurai
        ? 140
        : kind == SpecialistKind.large
        ? 95
        : 42;
    var removed = 0;
    for (final i in order) {
      final old = givens[i];
      givens[i] = 0;
      if (result.countSolutions(givens, budget: 16000) != 1) {
        givens[i] = old;
      } else if (++removed >= target) {
        break;
      }
    }
    return result;
  }

  /// 0 = impossible, 1 = unique, 2 = multiple, -1 = bounded search exhausted.
  int countSolutions(List<int> input, {int budget = 100000}) {
    if (input.length != solution.length || budget < 1) return 0;
    final board = [...input];
    final memberships = List.generate(board.length, (_) => <int>[]);
    final masks = List<int>.filled(units.length, 0);
    final cageOf = List<int>.filled(board.length, -1);
    final cageMasks = List<int>.filled(cages.length, 0);
    final sums = List<int>.filled(cages.length, 0);
    final blanks = List<int>.filled(cages.length, 0);
    for (var u = 0; u < units.length; u++) {
      for (final i in units[u]) {
        memberships[i].add(u);
      }
    }
    for (var c = 0; c < cages.length; c++) {
      for (final i in cages[c].cells) {
        cageOf[i] = c;
        blanks[c]++;
      }
    }
    final all = (1 << digits) - 1;
    bool cageAllows(int i, int n) {
      final c = cageOf[i];
      if (c < 0) return true;
      final bit = 1 << (n - 1);
      if (cageMasks[c] & bit != 0) return false;
      final left = blanks[c] - 1, remain = cages[c].total - sums[c] - n;
      if (left == 0) return remain == 0;
      final available = all & ~(cageMasks[c] | bit);
      var min = 0, max = 0, k = 0;
      for (var d = 1; d <= digits && k < left; d++) {
        if (available & (1 << (d - 1)) != 0) {
          min += d;
          k++;
        }
      }
      if (k < left) return false;
      k = 0;
      for (var d = digits; d >= 1 && k < left; d--) {
        if (available & (1 << (d - 1)) != 0) {
          max += d;
          k++;
        }
      }
      return remain >= min && remain <= max;
    }

    void put(int i, int n, bool add) {
      final bit = 1 << (n - 1);
      for (final u in memberships[i]) {
        if (add) {
          masks[u] |= bit;
        } else {
          masks[u] &= ~bit;
        }
      }
      final c = cageOf[i];
      if (c >= 0) {
        if (add) {
          cageMasks[c] |= bit;
          sums[c] += n;
          blanks[c]--;
        } else {
          cageMasks[c] &= ~bit;
          sums[c] -= n;
          blanks[c]++;
        }
      }
      board[i] = add ? n : 0;
    }

    for (var i = 0; i < board.length; i++) {
      final n = board[i];
      if (solution[i] < 0) {
        if (n != -1) return 0;
        continue;
      }
      if (n < 0 || n > digits) return 0;
      if (n == 0) continue;
      final bit = 1 << (n - 1);
      if (memberships[i].any((u) => masks[u] & bit != 0) || !cageAllows(i, n)) {
        return 0;
      }
      put(i, n, true);
    }
    int nodes = 0;
    int search() {
      if (++nodes > budget) return -1;
      var target = -1;
      List<int> best = [];
      for (var i = 0; i < board.length; i++) {
        if (board[i] != 0) continue;
        var mask = all;
        for (final u in memberships[i]) {
          mask &= ~masks[u];
        }
        final choices = <int>[
          for (var n = 1; n <= digits; n++)
            if (mask & (1 << (n - 1)) != 0 && cageAllows(i, n)) n,
        ];
        if (choices.isEmpty) return 0;
        if (target < 0 || choices.length < best.length) {
          target = i;
          best = choices;
          if (best.length == 1) break;
        }
      }
      if (target < 0) return 1;
      var total = 0;
      for (final n in best) {
        put(target, n, true);
        final count = search();
        put(target, n, false);
        if (count < 0) return -1;
        total += count;
        if (total >= 2) return 2;
      }
      return total;
    }

    return search();
  }
}
