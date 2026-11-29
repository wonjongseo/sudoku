import 'package:flutter_test/flutter_test.dart';
import 'package:daily_sudoku/app/core/enums/difficulty.dart';
import '../../tool/verify_engine.dart' as verification;
import 'package:daily_sudoku/app/features/puzzle_features.dart';
import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';

void main() {
  test(
    'sampled puzzle quality, real logical elimination, JSON and UTC day',
    () {
      verification.main(['8']);
    },
  );
  test('strict rating even with only one attempt', () {
    for (final difficulty in Difficulty.values) {
      final (min, max) = difficulty.scoreRange;
      for (var seed = 0; seed < 24; seed++) {
        final puzzle = SudokuEngine.generate(
          seed: 20261129 + seed,
          clues: difficulty.clues,
          minimumScore: min,
          maximumScore: max,
          maxAttempts: 1,
        );
        expect(puzzle.where((n) => n != 0).length, difficulty.clues);
        expect(SudokuEngine.countSolutions(puzzle), 1);
        expect(SudokuEngine.rateDifficulty(puzzle), inInclusiveRange(min, max));
      }
    }
  });
  test('reject duplicate or malformed puzzle codes', () {
    expect(() => PuzzleCode.decode('not a code'), throwsFormatException);
    expect(
      () => PuzzleCode.decode('SDK1:medium:${List.filled(81, 1).join()}'),
      throwsFormatException,
    );
    expect(SudokuEngine.countSolutions(List.filled(81, 10)), 0);
  });
}
