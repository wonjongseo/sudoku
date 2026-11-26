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
  });
  final HintTechnique technique;
  final List<int> cells;
  final int value;
  final String explanationKey;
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
    final random = Random(seed);
    final solution = List<int>.filled(81, 0);
    _fill(solution, random);
    for (var attempt = 0; attempt < 18; attempt++) {
      final puzzle = [...solution];
      final positions = List<int>.generate(81, (i) => i)..shuffle(random);
      var remaining = 81;
      for (final index in positions) {
        if (remaining <= clues) break;
        final value = puzzle[index];
        puzzle[index] = 0;
        if (countSolutions(puzzle, limit: 2) != 1) {
          puzzle[index] = value;
        } else {
          remaining--;
        }
      }
      if (minimumScore == null || maximumScore == null) return puzzle;
      final score = rateDifficulty(puzzle);
      if (score >= minimumScore && score <= maximumScore) return puzzle;
    }
    // 제한된 생성 시간 안에 목표 점수가 안 나오면 유일해답 퍼즐을 반환한다.
    final fallback = [...solution];
    final positions = List<int>.generate(81, (i) => i)..shuffle(random);
    for (final index in positions) {
      if (fallback.where((v) => v != 0).length <= clues) break;
      final value = fallback[index];
      fallback[index] = 0;
      if (countSolutions(fallback, limit: 2) != 1) fallback[index] = value;
    }
    return fallback;
  }

  static List<int> solveCopy(List<int> board) {
    final copy = [...board];
    return _solve(copy) ? copy : <int>[];
  }

  static int countSolutions(List<int> board, {int limit = 2}) {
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
  static SudokuHint? findHint(List<int> board) {
    final options = List.generate(
      81,
      (i) => board[i] == 0 ? candidates(board, i) : <int>{},
    );
    for (var i = 0; i < 81; i++) {
      if (board[i] == 0 && options[i].length == 1) {
        return SudokuHint(
          technique: HintTechnique.nakedSingle,
          cells: [i],
          value: options[i].first,
          explanationKey: 'hintNakedSingle',
        );
      }
    }
    for (var unit = 0; unit < 27; unit++) {
      final cells = _unitCells(unit);
      for (var value = 1; value <= 9; value++) {
        final spots = cells
            .where((i) => board[i] == 0 && options[i].contains(value))
            .toList();
        if (spots.length == 1) {
          return SudokuHint(
            technique: HintTechnique.hiddenSingle,
            cells: spots,
            value: value,
            explanationKey: 'hintHiddenSingle',
          );
        }
      }
    }
    for (var box = 18; box < 27; box++) {
      final cells = _unitCells(box);
      for (var value = 1; value <= 9; value++) {
        final spots = cells
            .where((i) => board[i] == 0 && options[i].contains(value))
            .toList();
        if (spots.length < 2) continue;
        final rows = spots.map((i) => i ~/ 9).toSet(),
            cols = spots.map((i) => i % 9).toSet();
        if (rows.length == 1) {
          final outside = _unitCells(rows.first)
              .where(
                (i) =>
                    (i % 9) ~/ 3 != (spots.first % 9) ~/ 3 &&
                    board[i] == 0 &&
                    options[i].contains(value),
              )
              .toList();
          if (outside.isNotEmpty) {
            return SudokuHint(
              technique: HintTechnique.lockedCandidates,
              cells: spots,
              value: value,
              explanationKey: 'hintLockedCandidates',
            );
          }
        }
        if (cols.length == 1) {
          final outside = _unitCells(9 + cols.first)
              .where(
                (i) =>
                    (i ~/ 9) ~/ 3 != (spots.first ~/ 9) ~/ 3 &&
                    board[i] == 0 &&
                    options[i].contains(value),
              )
              .toList();
          if (outside.isNotEmpty) {
            return SudokuHint(
              technique: HintTechnique.lockedCandidates,
              cells: spots,
              value: value,
              explanationKey: 'hintLockedCandidates',
            );
          }
        }
      }
    }
    for (var unit = 0; unit < 27; unit++) {
      final cells = _unitCells(unit).where((i) => board[i] == 0).toList();
      for (var a = 0; a < cells.length; a++) {
        final first = options[cells[a]];
        if (first.length != 2) continue;
        for (var b = a + 1; b < cells.length; b++) {
          if (options[cells[b]].length == 2 &&
              options[cells[b]].containsAll(first)) {
            return SudokuHint(
              technique: HintTechnique.nakedPair,
              cells: [cells[a], cells[b]],
              value: first.first,
              explanationKey: 'hintNakedPair',
            );
          }
        }
      }
      for (var a = 1; a <= 8; a++) {
        for (var b = a + 1; b <= 9; b++) {
          final spots = cells
              .where((i) => options[i].contains(a) || options[i].contains(b))
              .toList();
          if (spots.length == 2 &&
              spots.every((i) => options[i].containsAll({a, b}))) {
            return SudokuHint(
              technique: HintTechnique.hiddenPair,
              cells: spots,
              value: a,
              explanationKey: 'hintHiddenPair',
            );
          }
        }
      }
    }
    return null;
  }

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
    final board = [...puzzle];
    final solution = solveCopy(puzzle);
    if (solution.isEmpty) return 10000;
    var score = 0;
    var steps = 0;
    while (board.contains(0)) {
      final hint = findHint(board);
      if (hint == null) return score + 1000;
      score += switch (hint.technique) {
        HintTechnique.nakedSingle => 1,
        HintTechnique.hiddenSingle => 3,
        HintTechnique.lockedCandidates => 8,
        HintTechnique.nakedPair => 12,
        HintTechnique.hiddenPair => 16,
      };
      // Singles are placed by the discovered technique. For pair/locked-candidate
      // motifs the rating advances one solved cell to estimate later techniques;
      // gameplay hints never use this score path to reveal a value.
      final target = hint.cells.first;
      board[target] =
          hint.technique == HintTechnique.nakedSingle ||
              hint.technique == HintTechnique.hiddenSingle
          ? hint.value
          : solution[target];
      if (++steps > 81) return 10000;
    }
    return score;
  }

  static bool isComplete(List<int> board) =>
      board.length == 81 &&
      !board.contains(0) &&
      List<int>.generate(
        81,
        (i) => i,
      ).every((i) => _valid(board, i, board[i], ignoreSelf: true));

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
