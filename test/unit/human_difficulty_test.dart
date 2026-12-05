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
        if (difficulty == Difficulty.easy || difficulty == Difficulty.medium) {
          expect(report.basicEliminations, 0);
          expect(report.advancedSteps, 0);
        }
        if (difficulty == Difficulty.hard || difficulty == Difficulty.expert) {
          expect(report.advancedSteps, greaterThanOrEqualTo(1));
          expect(report.firstLogicStallRemaining, greaterThanOrEqualTo(26));
          expect(report.firstAdvancedStallRemaining, greaterThanOrEqualTo(20));
          expect(report.logicRounds, greaterThanOrEqualTo(2));
          expect(
            report.basicEliminations + report.advancedSteps,
            greaterThanOrEqualTo(3),
          );
        }
        if (difficulty == Difficulty.expert) {
          expect(report.advancedSteps, greaterThanOrEqualTo(3));
          expect(report.advancedRounds, greaterThanOrEqualTo(2));
          expect(report.firstLogicStallRemaining, greaterThanOrEqualTo(30));
          expect(report.firstAdvancedStallRemaining, greaterThanOrEqualTo(24));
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

  test('a late solitary advanced move no longer qualifies as hard', () {
    // Previously classified as Expert, despite 41 placements before XY-Wing.
    final puzzle =
        '104005000065400078000001000030082050070000002002060009800000903000000004200500010'
            .split('')
            .map(int.parse)
            .toList();
    final report = SudokuDifficultyGenerator.analyze(puzzle);
    expect(report.solved, isTrue);
    expect(report.advancedSteps, 1);
    expect(report.firstAdvancedStallRemaining, 15);
    expect(report.advancedRounds, 1);
    expect(report.difficulty, isNull);
    expect(
      SudokuDifficultyGenerator.matches(puzzle, Difficulty.expert),
      isFalse,
    );
    expect(SudokuDifficultyGenerator.matches(puzzle, Difficulty.hard), isFalse);
  });

  test('a few basic eliminations no longer qualify as hard', () {
    final puzzle =
        '090003100301050060000000090060008010000240300100030480000079005076010000009405021'
            .split('')
            .map(int.parse)
            .toList();
    final report = SudokuDifficultyGenerator.analyze(puzzle);
    expect(report.solved, isTrue);
    expect(report.advancedSteps, 0);
    expect(report.difficulty, isNull);
    expect(SudokuDifficultyGenerator.matches(puzzle, Difficulty.hard), isFalse);
  });

  test('expert bank contains early, independent advanced bottlenecks', () {
    final generated = <String>{};
    for (var seed = 0; seed < 40; seed++) {
      final puzzle = SudokuDifficultyGenerator.generate(
        seed: seed,
        difficulty: Difficulty.expert,
        freshAttempts: 0,
      );
      final report = SudokuDifficultyGenerator.analyze(puzzle);
      expect(report.difficulty, Difficulty.expert);
      expect(report.firstAdvancedStallRemaining, greaterThanOrEqualTo(24));
      expect(report.advancedRounds, greaterThanOrEqualTo(2));
      expect(SudokuEngine.countSolutions(puzzle), 1);
      generated.add(puzzle.join());
    }
    expect(generated.length, greaterThan(30));
  });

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
