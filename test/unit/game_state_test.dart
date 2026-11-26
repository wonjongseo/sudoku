import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:daily_sudoku/app/core/enums/difficulty.dart';
import 'package:daily_sudoku/app/data/models/game_state.dart';

void main() {
  test('serializes full undo snapshots including notes and action history', () {
    final snapshot = <String, Object?>{
      'board': List<int>.filled(81, 0)..[10] = 4,
      'notes': List.generate(81, (index) => index == 10 ? [2, 7] : <int>[]),
      'mistakes': 1,
      'hints': 1,
      'selected': 10,
      'noteMode': true,
      'actionHistory': [
        <String, Object?>{'type': 'entry', 'index': 10, 'value': 4},
      ],
    };
    final original = GameState(
      puzzle: List<int>.filled(81, 0),
      solution: List<int>.filled(81, 0),
      board: List<int>.filled(81, 0),
      notes: List.generate(81, (_) => <int>[]),
      difficulty: Difficulty.medium,
      mistakes: 0,
      hints: 0,
      elapsedSeconds: 12,
      logicScore: 42,
      undoStack: [snapshot],
      redoStack: [],
      actionHistory: [],
      status: 'playing',
      startedAt: DateTime.utc(2026, 11, 24),
    );

    final json =
        jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>;
    final restored = GameState.fromJson(json);
    final restoredSnapshot = restored.undoStack.single;

    expect(restoredSnapshot['board'], snapshot['board']);
    expect(restoredSnapshot['notes'], snapshot['notes']);
    expect(restoredSnapshot['mistakes'], 1);
    expect(restoredSnapshot['hints'], 1);
    expect(restoredSnapshot['selected'], 10);
    expect(restoredSnapshot['noteMode'], isTrue);
    expect(restoredSnapshot['actionHistory'], snapshot['actionHistory']);
    expect(restored.logicScore, 42);
  });
}
