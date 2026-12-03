import 'dart:math';

/// Small rectangular-box Sudoku. Each generated puzzle has exactly one solution.
class MiniSudoku {
  MiniSudoku._(this.size, this.boxRows, this.boxCols, this.puzzle, this.solution);
  final int size, boxRows, boxCols;
  final List<int> puzzle, solution;

  factory MiniSudoku.generate(int size, int seed) {
    if (size != 4 && size != 6) throw ArgumentError.value(size);
    final rows = 2, cols = size ~/ 2;
    final random = Random(seed);
    final digits = List.generate(size, (i) => i + 1)..shuffle(random);
    final solution = List.generate(size * size, (i) {
      final r = i ~/ size, c = i % size;
      return digits[(r * cols + r ~/ rows + c) % size];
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
    return MiniSudoku._(size, rows, cols, List.unmodifiable(puzzle),
        List.unmodifiable(solution));
  }

  static int countSolutions(List<int> source, int size) {
    if ((size != 4 && size != 6) || source.length != size * size ||
        source.any((n) => n < 0 || n > size)) return 0;
    final board = [...source];
    final cols = size ~/ 2;
    bool peer(int a, int b) => a ~/ size == b ~/ size || a % size == b % size ||
        (a ~/ size ~/ 2 == b ~/ size ~/ 2 && a % size ~/ cols == b % size ~/ cols);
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
            if (!List.generate(board.length, (j) => j)
                .any((j) => board[j] == n && peer(i, j))) n,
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
