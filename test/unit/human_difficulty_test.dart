import 'package:daily_sudoku/app/core/enums/difficulty.dart';
import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final difficulty in Difficulty.values) {
    test('${difficulty.name}: verified human logic and unique solution', () {
      for (var seed = 0; seed < 24; seed++) {
        // Exercise both fresh generation and the bank-only path.
        final puzzle = SudokuDifficultyGenerator.generate(
          seed: seed,
          difficulty: difficulty,
          freshAttempts: seed.isEven ? 0 : 4,
        );
        final report = SudokuDifficultyGenerator.analyze(puzzle);
        expect(report.solved, isTrue);
        expect(report.difficulty, difficulty);
        expect(SudokuDifficultyGenerator.matches(puzzle, difficulty), isTrue);
        expect(SudokuEngine.countSolutions(puzzle), 1);
        expect(report.advancedSteps > 0, difficulty == Difficulty.expert);
        if (difficulty == Difficulty.hard) {
          expect(report.basicEliminations, greaterThanOrEqualTo(2));
          expect(report.pairSteps, greaterThan(0));
        }
        // Replay user-facing hints: no placement or elimination may
        // contradict the independently computed unique solution.
        final answer = SudokuEngine.solveCopy(puzzle);
        final board = [...puzzle];
        final excluded = List.generate(81, (_) => <int>[]);
        for (var step = 0; board.contains(0) && step < 810; step++) {
          final hint = SudokuEngine.findHint(board, excluded: excluded);
          expect(hint, isNotNull);
          if (hint == null) break;
          if (hint.isPlacement) {
            expect(hint.value, answer[hint.cells.single]);
            board[hint.cells.single] = hint.value;
          } else {
            for (final entry in hint.eliminations.entries) {
              expect(entry.value.contains(answer[entry.key]), isFalse);
              excluded[entry.key].addAll(entry.value);
            }
          }
        }
        expect(board, answer);
      }
    });
  }

  test('bank path is reproducible and supports new layouts', () {
    final generated = <String>{};
    for (var seed = 0; seed < 20; seed++) {
      final first = SudokuDifficultyGenerator.generate(
        seed: seed,
        difficulty: Difficulty.hard,
        freshAttempts: 0,
      );
      final second = SudokuDifficultyGenerator.generate(
        seed: seed,
        difficulty: Difficulty.hard,
        freshAttempts: 0,
      );
      expect(first, second);
      generated.add(first.join());
    }
    expect(generated.length, greaterThan(10));
  });
}
