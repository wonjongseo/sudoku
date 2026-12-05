import 'package:daily_sudoku/app/features/mini_sudoku.dart';
import 'package:daily_sudoku/app/features/retention_tools.dart';
import 'package:daily_sudoku/app/core/enums/difficulty.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('small boards are unique and their givens match solution', () {
    for (final size in [4, 6, 9]) {
      for (var seed = 0; seed < 20; seed++) {
        final game = MiniSudoku.generate(size, seed);
        expect(MiniSudoku.countSolutions(game.puzzle, size), 1);
        expect(MiniSudoku.countSolutions(game.solution, size), 1);
        if (size == 9) {
          expect({for (var i = 0; i < 9; i++) game.solution[i * 10]}.length, 9);
          expect(
            {for (var i = 0; i < 9; i++) game.solution[8 + i * 8]}.length,
            9,
          );
        }
        for (var i = 0; i < game.puzzle.length; i++) {
          expect(
            game.puzzle[i] == 0 || game.puzzle[i] == game.solution[i],
            isTrue,
          );
        }
      }
    }
  });
  test('UTC period includes today but not future days', () {
    final today = DateTime.utc(2026, 12, 3);
    expect(
      withinRecordPeriod({'date': '2026-12-03T10:00:00Z'}, 1, today),
      isTrue,
    );
    expect(
      withinRecordPeriod({'date': '2026-12-02T23:59:59Z'}, 1, today),
      isFalse,
    );
    expect(
      withinRecordPeriod({'date': '2026-12-04T00:00:00Z'}, 7, today),
      isFalse,
    );
  });
  test(
    'recommendation excludes replay and improves on clean repeated wins',
    () {
      expect(recommendedDifficulty([]), Difficulty.easy);
      expect(
        recommendedDifficulty(
          List.generate(
            3,
            (_) => {
              'difficulty': 'easy',
              'won': true,
              'hints': 0,
              'mistakes': 0,
            },
          ),
        ),
        Difficulty.medium,
      );
      expect(
        recommendedDifficulty([
          {'origin': 'replay', 'difficulty': 'expert'},
        ]),
        Difficulty.easy,
      );
    },
  );
}
