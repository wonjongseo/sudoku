// ignore_for_file: avoid_print

import 'dart:convert';
import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';
import 'package:daily_sudoku/app/core/enums/difficulty.dart';
import 'package:daily_sudoku/app/data/models/game_state.dart';
import 'package:daily_sudoku/app/features/puzzle_features.dart';

void check(bool value, String message) {
  if (!value) throw StateError(message);
}

void main(List<String> args) {
  final samples = args.isEmpty ? 20 : int.parse(args.first);
  var steps = 0;
  var removals = 0;
  for (var d = 0; d < 4; d++) {
    final difficulty = Difficulty.values[d];
    final clues = difficulty.clues;
    final (minimum, maximum) = difficulty.scoreRange;
    final scores = <int>[];
    var matched = 0;
    for (var seed = 0; seed < samples; seed++) {
      final puzzle = SudokuEngine.generate(
        seed: seed + 20261126,
        clues: clues,
        minimumScore: minimum,
        maximumScore: maximum,
      );
      check(SudokuEngine.countSolutions(puzzle) == 1, 'unique solution');
      check(SudokuEngine.isValidPartial(puzzle), 'valid partial');
      final answer = SudokuEngine.solveCopy(puzzle);
      check(SudokuEngine.isComplete(answer), 'valid solution');
      check(
        PuzzleCode.decode(
              PuzzleCode.encode(puzzle, Difficulty.values[d]),
            ).$1.join() ==
            puzzle.join(),
        'code round trip',
      );
      final score = SudokuEngine.rateDifficulty(puzzle);
      scores.add(score);
      check(puzzle.where((n) => n != 0).length == clues, 'clue count');
      check(
        score >= minimum && score <= maximum,
        '${difficulty.name} seed ${seed + 20261126} has score $score outside $minimum..$maximum',
      );
      matched++;
      final board = [...puzzle];
      final options = SudokuEngine.candidateGrid(board);
      for (var n = 0; n < 810 && board.contains(0); n++) {
        final excluded = List.generate(
          81,
          (i) =>
              SudokuEngine.candidates(board, i).difference(options[i]).toList(),
        );
        final hint = SudokuEngine.findHint(board, excluded: excluded);
        if (hint == null) break;
        if (hint.isPlacement) {
          check(
            hint.value == answer[hint.cells.first],
            'incorrect logical placement',
          );
        } else {
          removals++;
          for (final entry in hint.eliminations.entries) {
            check(
              !entry.value.contains(answer[entry.key]),
              'removed correct solution',
            );
            check(options[entry.key].containsAll(entry.value), 'no-op removal');
          }
        }
        SudokuEngine.applyStep(board, options, hint);
        steps++;
      }
    }
    scores.sort();
    print(
      '${Difficulty.values[d].name}: $samples unique puzzles, $matched within target, score ${scores.first} / ${scores[scores.length ~/ 2]} / ${scores.last}',
    );
  }
  for (final d in Difficulty.values) {
    final (min, max) = d.scoreRange;
    for (var i = 0; i < 24; i++) {
      final puzzle = SudokuEngine.generate(
        seed: i + 20261129,
        clues: d.clues,
        minimumScore: min,
        maximumScore: max,
        maxAttempts: 1,
      );
      final score = SudokuEngine.rateDifficulty(puzzle);
      check(puzzle.where((n) => n != 0).length == d.clues, 'fallback clues');
      check(
        SudokuEngine.countSolutions(puzzle) == 1,
        'fallback unique solution',
      );
      check(score >= min && score <= max, 'fallback rating');
    }
  }
  final puzzle = SudokuEngine.generate(seed: 42, clues: 36);
  final same = SudokuEngine.generate(seed: 42, clues: 36);
  check(puzzle.join() == same.join(), 'determinism');
  final answer = SudokuEngine.solveCopy(puzzle);
  final invalid = [...answer]..[0] = answer[1];
  check(!SudokuEngine.isComplete(invalid), 'bad full board');
  check(SudokuEngine.countSolutions(invalid) == 0, 'invalid full board count');
  check(SudokuEngine.solveCopy(invalid).isEmpty, 'reject invalid board');
  final state = GameState(
    puzzle: puzzle,
    solution: answer,
    board: puzzle,
    notes: List.generate(81, (_) => <int>[]),
    difficulty: Difficulty.medium,
    mistakes: 0,
    hints: 0,
    elapsedSeconds: 4,
    logicScore: 1,
    undoStack: [],
    redoStack: [],
    actionHistory: [],
    status: 'playing',
    startedAt: DateTime.utc(2026, 11, 26),
    dailyDate: '2026-11-26',
    selected: 7,
    noteMode: true,
    bonusHints: 2,
  );
  state.excluded[7].add(3);
  final restored = GameState.fromJson(
    jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>,
  );
  check(
    restored.selected == 7 &&
        restored.noteMode &&
        restored.bonusHints == 2 &&
        restored.excluded[7].single == 3 &&
        restored.dailyDate == '2026-11-26',
    'model round trip',
  );
  check(
    dailyStreak([
          {'won': true, 'dailyDate': '2026-11-25'},
          {'won': true, 'dailyDate': '2026-11-24'},
          {'won': false, 'dailyDate': '2026-11-26'},
          {'won': true, 'date': '2026-11-23T00:00:00Z'},
        ], now: DateTime.utc(2026, 11, 26)) ==
        2,
    'UTC daily streak',
  );
  final frame = restored.captureBoard(autoNotes: true);
  restored.recordMistake();
  check(restored.consumeHint(), 'consume hint');
  final used = restored.hints;
  restored.restoreBoard({
    ...frame,
    'mistakes': 0,
    'hints': 0,
  }, autoNotes: false);
  check(
    restored.hints == used &&
        restored.mistakes == 1 &&
        restored.bonusHints == 2,
    'undo cannot refund hint or mistake',
  );
  while (restored.canRevealHint) {
    check(restored.consumeHint(), 'consume remaining');
  }
  check(!restored.consumeHint(), 'hint limit');
  restored.grantRewardHint();
  check(
    restored.consumeHint() && !restored.consumeHint(),
    'one reward gives one hint',
  );
  print(
    'PASS: $steps logical steps, including $removals candidate removal steps; model/code/daily tests.',
  );
}
