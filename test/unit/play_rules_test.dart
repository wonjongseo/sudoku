import 'dart:convert';
import 'package:daily_sudoku/app/core/enums/difficulty.dart';
import 'package:daily_sudoku/app/data/models/game_state.dart';
import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';
import 'package:flutter_test/flutter_test.dart';

GameState makeGame({bool practice = false}) {
  final puzzle = SudokuEngine.generate(seed: 101, clues: 36);
  return GameState(
    puzzle: puzzle,
    solution: SudokuEngine.solveCopy(puzzle),
    board: puzzle,
    notes: List.generate(81, (_) => <int>[]),
    difficulty: Difficulty.medium,
    mistakes: 0,
    hints: 0,
    elapsedSeconds: 0,
    logicScore: 45,
    undoStack: [],
    redoStack: [],
    actionHistory: [],
    status: 'playing',
    startedAt: DateTime.utc(2026, 11, 29),
    practiceMode: practice,
    selected: puzzle.indexOf(0),
  );
}

void main() {
  test(
    'undo / time machine restore board without refunding mistakes or hints',
    () {
      final game = makeGame();
      final before = game.captureBoard(autoNotes: false);
      game.board[game.selected] = game.solution[game.selected];
      game.recordMistake();
      expect(game.consumeHint(), isTrue);
      expect(game.consumeHint(), isTrue);
      expect(game.consumeHint(), isFalse);
      game.grantRewardHint();
      expect(game.consumeHint(), isTrue);
      final after = game.captureBoard(autoNotes: true);
      game.elapsedSeconds = 42;
      game.restoreBoard({
        ...before,
        'hints': 0,
        'mistakes': 0,
      }, autoNotes: true);
      expect(game.board[game.selected], 0);
      expect(game.hints, 3);
      expect(game.mistakes, 1);
      expect(game.bonusHints, 1);
      expect(game.elapsedSeconds, 42);
      expect(game.consumeHint(), isFalse);
      game.restoreBoard(after, autoNotes: false);
      expect(game.board[game.selected], game.solution[game.selected]);
      expect(game.consumeHint(), isFalse);
      game.recordMistake();
      game.recordMistake();
      expect(game.mistakeLimitReached, isTrue);
    },
  );

  test(
    'reward credit, pause and practice persist; legacy data remains compatible',
    () {
      final game = makeGame(practice: true);
      game.paused = true;
      game.grantRewardHint();
      for (var i = 0; i < 4; i++) {
        game.recordMistake();
      }
      final parsed = GameState.fromJson(jsonDecode(jsonEncode(game.toJson())));
      expect(parsed.paused, isTrue);
      expect(parsed.practiceMode, isTrue);
      expect(parsed.hintLimit, 3);
      expect(parsed.mistakeLimitReached, isFalse);
      final old = game.toJson()
        ..remove('practiceMode')
        ..remove('paused');
      expect(GameState.fromJson(old).practiceMode, isNull);
      expect(GameState.fromJson(old).paused, isFalse);
    },
  );

  test('bad snapshot is rejected without changing the board', () {
    final game = makeGame();
    final before = [...game.board];
    expect(
      () => game.restoreBoard({
        'board': [0],
        'notes': [],
      }, autoNotes: false),
      throwsFormatException,
    );
    expect(game.board, before);
  });
}
