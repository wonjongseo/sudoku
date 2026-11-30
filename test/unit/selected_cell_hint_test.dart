import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final solution = List.generate(
    81,
    (i) => ((i ~/ 9) * 3 + i ~/ 27 + i % 9) % 9 + 1,
  );

  test('hint targets selected cell instead of first global move', () {
    final board = [...solution]
      ..[0] = 0
      ..[80] = 0;
    expect(SudokuEngine.findHint(board)!.cells, [0]);
    final hint = SudokuEngine.findHintForCell(board, 80);
    expect(hint, isNotNull);
    expect(hint!.cells, [80]);
    expect(hint.isPlacement, isTrue);
    expect(hint.value, solution[80]);
    expect(hint.technique, HintTechnique.nakedSingle);
    expect(board[80], 0);
  });

  test('filled cell, invalid index and unavailable logic return null', () {
    expect(SudokuEngine.findHintForCell(solution, 0), isNull);
    expect(SudokuEngine.findHintForCell(solution, -1), isNull);
    expect(SudokuEngine.findHintForCell(solution, 81), isNull);
    expect(SudokuEngine.findHintForCell([], 0), isNull);
    expect(SudokuEngine.findHintForCell(List.filled(81, 0), 40), isNull);
  });
}
