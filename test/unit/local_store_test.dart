import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:daily_sudoku/app/data/models/game_state.dart';
import 'package:daily_sudoku/app/core/enums/difficulty.dart';
import 'package:daily_sudoku/app/services/storage/local_store.dart';
import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test(
    'migrate old preferences once, save game and atomically record results',
    () async {
      final dir = await Directory.systemTemp.createTemp('sudoku-db-test-');
      final dbPath = '${dir.path}/test.db';
      final puzzle = SudokuEngine.generate(seed: 42, clues: 36);
      final game = GameState(
        puzzle: puzzle,
        solution: SudokuEngine.solveCopy(puzzle),
        board: puzzle,
        notes: List.generate(81, (_) => <int>[]),
        difficulty: Difficulty.medium,
        mistakes: 0,
        hints: 0,
        elapsedSeconds: 3,
        logicScore: 45,
        undoStack: [],
        redoStack: [],
        actionHistory: [],
        status: 'playing',
        startedAt: DateTime.utc(2026, 11, 26),
      );
      final record = <String, Object?>{
        'date': '2026-11-25T00:00:00Z',
        'won': true,
        'difficulty': 'medium',
        'seconds': 60,
        'mistakes': 0,
        'hints': 0,
      };
      SharedPreferences.setMockInitialValues({
        'active_game_v1': jsonEncode(game.toJson()),
        'user_settings_v1': jsonEncode({'theme': 'dark'}),
        'game_records_v1': [jsonEncode(record)],
      });
      final store = LocalStore(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(() async {
        await store.close();
        await dir.delete(recursive: true);
      });
      expect((await store.loadSettings())?['theme'], 'dark');
      expect((await store.loadGame())?.puzzle, puzzle);
      expect(await store.loadRecords(), hasLength(1));
      game.elapsedSeconds = 100;
      await store.saveGame(game);
      game.status = 'complete';
      final newRecord = {...record, 'date': '2026-11-26T00:00:00Z'};
      await store.finishGame(game, newRecord);
      await store.finishGame(game, newRecord);
      await store.close();
      expect((await store.loadGame())?.elapsedSeconds, 100);
      expect((await store.loadGame())?.status, 'complete');
      expect(await store.loadRecords(), hasLength(2));
    },
  );
}
