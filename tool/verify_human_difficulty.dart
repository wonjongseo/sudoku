// ignore_for_file: avoid_print

import 'package:daily_sudoku/app/core/enums/difficulty.dart';
import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';

void main(List<String> args) {
  final samples = args.isEmpty ? 100 : int.parse(args.first);
  if (samples < 1) throw ArgumentError('Sample count must be positive');
  for (final difficulty in Difficulty.values) {
    final seen = <String>{};
    final stopwatch = Stopwatch()..start();
    for (var i = 0; i < samples; i++) {
      final puzzle = SudokuDifficultyGenerator.generate(
        seed: 20261129 + i,
        difficulty: difficulty,
        freshAttempts: i.isEven ? 0 : 8,
      );
      if (!SudokuDifficultyGenerator.matches(puzzle, difficulty)) {
        throw StateError('Mismatched ${difficulty.name} at seed $i');
      }
      seen.add(puzzle.join());
    }
    print(
      '${difficulty.name}: $samples verified, '
      '${seen.length} distinct, ${stopwatch.elapsedMilliseconds} ms',
    );
  }
}
