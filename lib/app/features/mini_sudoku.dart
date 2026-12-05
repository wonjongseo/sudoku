import 'dart:math';

/// Small rectangular-box or 9×9 diagonal Sudoku. Each generated puzzle has exactly one solution.
class MiniSudoku {
  MiniSudoku._(
    this.size,
    this.boxRows,
    this.boxCols,
    this.puzzle,
    this.solution,
  );
  final int size, boxRows, boxCols;
  final List<int> puzzle, solution;

  factory MiniSudoku.generate(int size, int seed) {
    if (size != 4 && size != 6 && size != 9) throw ArgumentError.value(size);
    final rows = size == 9 ? 3 : 2, cols = size ~/ rows;
    final random = Random(seed);
    final digits = List.generate(size, (i) => i + 1)..shuffle(random);
    final solution = List.generate(size * size, (i) {
      final r = i ~/ size, c = i % size;
      return size == 9
          ? digits[_diagonalSeed[i] - 1]
          : digits[(r * cols + r ~/ rows + c) % size];
    });
    final puzzle = [...solution];
    final order = List.generate(puzzle.length, (i) => i)..shuffle(random);
    var blanks = 0;
    for (final i in order) {
      final old = puzzle[i];
      puzzle[i] = 0;
      if (countSolutions(puzzle, size) != 1) {
        puzzle[i] = old;
      } else if (++blanks >= size * size ~/ 2) {
        break;
      }
    }
    return MiniSudoku._(
      size,
      rows,
      cols,
      List.unmodifiable(puzzle),
      List.unmodifiable(solution),
    );
  }

  bool get diagonal => size == 9;
  static const _diagonalSeed = <int>[
    1,
    2,
    3,
    4,
    5,
    6,
    7,
    8,
    9,
    4,
    5,
    6,
    7,
    8,
    9,
    1,
    2,
    3,
    7,
    8,
    9,
    1,
    2,
    3,
    4,
    5,
    6,
    9,
    3,
    5,
    2,
    4,
    1,
    8,
    6,
    7,
    6,
    1,
    7,
    5,
    3,
    8,
    2,
    9,
    4,
    8,
    4,
    2,
    6,
    9,
    7,
    5,
    3,
    1,
    2,
    9,
    8,
    3,
    1,
    4,
    6,
    7,
    5,
    3,
    7,
    1,
    8,
    6,
    5,
    9,
    4,
    2,
    5,
    6,
    4,
    9,
    7,
    2,
    3,
    1,
    8,
  ];

  static int countSolutions(List<int> source, int size) {
    if ((size != 4 && size != 6 && size != 9) ||
        source.length != size * size ||
        source.any((n) => n < 0 || n > size)) {
      return 0;
    }
    final board = [...source];
    final rows = size == 9 ? 3 : 2, cols = size ~/ rows;
    bool peer(int a, int b) =>
        a ~/ size == b ~/ size ||
        a % size == b % size ||
        (a ~/ size ~/ rows == b ~/ size ~/ rows &&
            a % size ~/ cols == b % size ~/ cols) ||
        (size == 9 &&
            ((a ~/ size == a % size && b ~/ size == b % size) ||
                (a ~/ size + a % size == 8 && b ~/ size + b % size == 8)));
    final peers = List.generate(
      board.length,
      (i) => [
        for (var j = 0; j < board.length; j++)
          if (i != j && peer(i, j)) j,
      ],
    );
    for (var i = 0; i < board.length; i++) {
      if (board[i] == 0) continue;
      for (var j = 0; j < i; j++) {
        if (board[i] == board[j] && peer(i, j)) return 0;
      }
    }
    int solve() {
      var target = -1;
      List<int> best = [];
      for (var i = 0; i < board.length; i++) {
        if (board[i] != 0) continue;
        final possible = [
          for (var n = 1; n <= size; n++)
            if (!peers[i].any((j) => board[j] == n)) n,
        ];
        if (possible.isEmpty) return 0;
        if (target < 0 || possible.length < best.length) {
          target = i;
          best = possible;
        }
      }
      if (target < 0) return 1;
      var count = 0;
      for (final n in best) {
        board[target] = n;
        count += solve();
        board[target] = 0;
        if (count >= 2) return 2;
      }
      return count;
    }

    return solve();
  }
}
