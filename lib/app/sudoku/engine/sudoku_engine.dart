import 'dart:math';

enum HintTechnique {
  nakedSingle,
  hiddenSingle,
  lockedCandidates,
  nakedPair,
  hiddenPair,
}

class SudokuHint {
  const SudokuHint({
    required this.technique,
    required this.cells,
    required this.value,
    required this.explanationKey,
    this.eliminations = const {},
  });
  final HintTechnique technique;
  final List<int> cells;
  final int value;
  final String explanationKey;
  final Map<int, Set<int>> eliminations;
  bool get isPlacement => eliminations.isEmpty;
}

/// 순수 Dart로 동작하는 스도쿠 보드, 검증, 생성 엔진.
class SudokuEngine {
  static const int size = 9;
  static const int empty = 0;

  static List<int> generate({
    required int seed,
    required int clues,
    int? minimumScore,
    int? maximumScore,
  }) {
    if (clues < 17 || clues > 81) throw ArgumentError.value(clues);
    final random = Random(seed);
    List<int>? best;
    var bestDistance = 1 << 30;
    for (var attempt = 0; attempt < 24; attempt++) {
      final puzzle = List<int>.filled(81, 0);
      _fill(puzzle, random);
      final positions = List<int>.generate(81, (i) => i)..shuffle(random);
      var remaining = 81;
      for (final index in positions) {
        if (remaining <= clues) break;
        final value = puzzle[index];
        puzzle[index] = 0;
        if (countSolutions(puzzle) != 1) {
          puzzle[index] = value;
        } else {
          remaining--;
        }
      }
      if (minimumScore == null && maximumScore == null && remaining == clues) {
        return puzzle;
      }
      final score = rateDifficulty(puzzle);
      final distance =
          (remaining - clues) * 4 +
          max(0, (minimumScore ?? score) - score) +
          max(0, score - (maximumScore ?? score));
      if (distance < bestDistance) {
        best = puzzle;
        bestDistance = distance.toInt();
      }
      if (distance == 0) return puzzle;
    }
    return best!;
  }

  static bool isValidPartial(List<int> board) =>
      board.length == 81 &&
      board.every((v) => v >= 0 && v <= 9) &&
      List.generate(81, (i) => i).every(
        (i) => board[i] == 0 || _valid(board, i, board[i], ignoreSelf: true),
      );

  static List<int> solveCopy(List<int> board) {
    if (!isValidPartial(board)) return [];
    final copy = [...board];
    return _solve(copy) ? copy : <int>[];
  }

  static int countSolutions(List<int> board, {int limit = 2}) {
    if (limit < 1 || !isValidPartial(board)) return 0;
    final copy = [...board];
    var count = 0;
    void visit() {
      if (count >= limit) return;
      final index = _bestEmpty(copy);
      if (index == -1) {
        count++;
        return;
      }
      for (var value = 1; value <= 9; value++) {
        if (_valid(copy, index, value)) {
          copy[index] = value;
          visit();
          copy[index] = 0;
        }
      }
    }

    visit();
    return count;
  }

  static Set<int> candidates(List<int> board, int index) => {
    for (var value = 1; value <= 9; value++)
      if (_valid(board, index, value)) value,
  };

  /// 보드에서 적용 가능한 실제 논리 풀이 단계를 우선순위대로 찾는다.
  static List<Set<int>> candidateGrid(
    List<int> board, [
    List<List<int>>? excluded,
  ]) => List.generate(
    81,
    (i) => board[i] == 0
        ? candidates(board, i).difference(excluded?[i].toSet() ?? {})
        : <int>{},
  );

  static SudokuHint? findHint(List<int> board, {List<List<int>>? excluded}) {
    if (!isValidPartial(board)) return null;
    return _findStep(board, candidateGrid(board, excluded));
  }

  static SudokuHint? _findStep(List<int> board, List<Set<int>> options) {
    SudokuHint placement(
      HintTechnique technique,
      int i,
      int value,
      String key,
    ) => SudokuHint(
      technique: technique,
      cells: [i],
      value: value,
      explanationKey: key,
    );
    SudokuHint? removal(
      HintTechnique technique,
      List<int> sources,
      int value,
      String key,
      Map<int, Set<int>> changes,
    ) {
      changes.removeWhere((i, values) => values.isEmpty);
      if (changes.isEmpty) return null;
      return SudokuHint(
        technique: technique,
        cells: sources,
        value: value,
        explanationKey: key,
        eliminations: changes,
      );
    }

    for (var i = 0; i < 81; i++) {
      if (board[i] == 0 && options[i].isEmpty) return null;
      if (options[i].length == 1) {
        return placement(
          HintTechnique.nakedSingle,
          i,
          options[i].first,
          'hintNakedSingle',
        );
      }
    }
    for (var u = 0; u < 27; u++) {
      final unit = _unitCells(u);
      for (var n = 1; n <= 9; n++) {
        final spots = unit.where((i) => options[i].contains(n)).toList();
        if (spots.length == 1) {
          return placement(
            HintTechnique.hiddenSingle,
            spots.single,
            n,
            'hintHiddenSingle',
          );
        }
      }
    }
    // Pointing and claiming: intersect any line with a box.
    for (var u = 0; u < 27; u++) {
      final unit = _unitCells(u);
      for (var n = 1; n <= 9; n++) {
        final spots = unit.where((i) => options[i].contains(n)).toList();
        if (spots.length < 2) continue;
        for (var v = 0; v < 27; v++) {
          if ((u < 18) == (v < 18)) continue;
          final other = _unitCells(v);
          if (!spots.every(other.contains)) continue;
          final hint = removal(
            HintTechnique.lockedCandidates,
            spots,
            n,
            'hintLockedCandidates',
            {
              for (final i in other)
                if (!unit.contains(i) && options[i].contains(n)) i: {n},
            },
          );
          if (hint != null) return hint;
        }
      }
    }
    for (var u = 0; u < 27; u++) {
      final cells = _unitCells(u).where((i) => board[i] == 0).toList();
      for (final a in cells) {
        final pair = options[a];
        if (pair.length != 2) continue;
        final spots = cells
            .where(
              (i) => options[i].length == 2 && options[i].containsAll(pair),
            )
            .toList();
        if (spots.length != 2) continue;
        final hint = removal(
          HintTechnique.nakedPair,
          spots,
          pair.first,
          'hintNakedPair',
          {
            for (final i in cells)
              if (!spots.contains(i)) i: options[i].intersection(pair),
          },
        );
        if (hint != null) return hint;
      }
      for (var a = 1; a <= 8; a++) {
        for (var b = a + 1; b <= 9; b++) {
          final spots = cells
              .where((i) => options[i].contains(a) || options[i].contains(b))
              .toList();
          if (spots.length != 2 ||
              !spots.every((i) => options[i].containsAll({a, b})))
            continue;
          final hint = removal(
            HintTechnique.hiddenPair,
            spots,
            a,
            'hintHiddenPair',
            {
              for (final i in spots) i: options[i].difference({a, b}),
            },
          );
          if (hint != null) return hint;
        }
      }
    }
    return null;
  }

  /// Applies one real logical step without consulting the answer.
  static void applyStep(
    List<int> board,
    List<Set<int>> options,
    SudokuHint hint,
  ) {
    if (hint.isPlacement) {
      final target = hint.cells.first;
      board[target] = hint.value;
      options[target].clear();
      for (var i = 0; i < 81; i++) {
        if (board[i] == 0 && arePeers(i, target)) {
          options[i].remove(hint.value);
        }
      }
    } else {
      for (final entry in hint.eliminations.entries) {
        options[entry.key].removeAll(entry.value);
      }
    }
  }

  static bool arePeers(int a, int b) =>
      a ~/ 9 == b ~/ 9 ||
      a % 9 == b % 9 ||
      (a ~/ 27 == b ~/ 27 && a % 9 ~/ 3 == b % 9 ~/ 3);

  static List<int> _unitCells(int unit) {
    if (unit < 9) return List.generate(9, (i) => unit * 9 + i);
    if (unit < 18) return List.generate(9, (i) => i * 9 + unit - 9);
    final box = unit - 18, row = box ~/ 3 * 3, col = box % 3 * 3;
    return [
      for (var r = row; r < row + 3; r++)
        for (var c = col; c < col + 3; c++) r * 9 + c,
    ];
  }

  /// 후보 수와 필요한 논리 전략으로 난이도를 평가한다.
  static int rateDifficulty(List<int> puzzle) {
    if (solveCopy(puzzle).isEmpty) return 10000;
    final board = [...puzzle];
    final options = candidateGrid(board);
    var score = 0;
    for (var step = 0; step < 810 && board.contains(0); step++) {
      final hint = _findStep(board, options);
      if (hint == null) return score + 1000;
      score += switch (hint.technique) {
        HintTechnique.nakedSingle => 1,
        HintTechnique.hiddenSingle => 3,
        HintTechnique.lockedCandidates => 8,
        HintTechnique.nakedPair => 12,
        HintTechnique.hiddenPair => 16,
      };
      applyStep(board, options, hint);
    }
    return isComplete(board) ? score : score + 1000;
  }

  static bool isComplete(List<int> board) =>
      isValidPartial(board) && !board.contains(0);

  static bool _fill(List<int> board, Random random) {
    final index = _bestEmpty(board);
    if (index == -1) return true;
    final values = List<int>.generate(9, (i) => i + 1)..shuffle(random);
    for (final value in values) {
      if (_valid(board, index, value)) {
        board[index] = value;
        if (_fill(board, random)) return true;
        board[index] = 0;
      }
    }
    return false;
  }

  static bool _solve(List<int> board) {
    final index = _bestEmpty(board);
    if (index == -1) return true;
    for (var value = 1; value <= 9; value++) {
      if (_valid(board, index, value)) {
        board[index] = value;
        if (_solve(board)) return true;
        board[index] = 0;
      }
    }
    return false;
  }

  static int _bestEmpty(List<int> board) {
    var best = -1;
    var fewest = 10;
    for (var i = 0; i < 81; i++) {
      if (board[i] != 0) continue;
      final count = candidates(board, i).length;
      if (count < fewest) {
        best = i;
        fewest = count;
        if (count <= 1) break;
      }
    }
    return best;
  }

  static bool _valid(
    List<int> board,
    int index,
    int value, {
    bool ignoreSelf = false,
  }) {
    final row = index ~/ 9, column = index % 9;
    for (var i = 0; i < 9; i++) {
      final rowIndex = row * 9 + i, columnIndex = i * 9 + column;
      if ((!ignoreSelf || rowIndex != index) && board[rowIndex] == value) {
        return false;
      }
      if ((!ignoreSelf || columnIndex != index) &&
          board[columnIndex] == value) {
        return false;
      }
    }
    final boxRow = row ~/ 3 * 3, boxColumn = column ~/ 3 * 3;
    for (var r = boxRow; r < boxRow + 3; r++) {
      for (var c = boxColumn; c < boxColumn + 3; c++) {
        final boxIndex = r * 9 + c;
        if ((!ignoreSelf || boxIndex != index) && board[boxIndex] == value) {
          return false;
        }
      }
    }
    return true;
  }
}
