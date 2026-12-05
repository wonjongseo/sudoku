import 'dart:convert';
import 'dart:io';
import 'package:daily_sudoku/app/features/mini_sudoku.dart';
import 'package:daily_sudoku/app/features/specialist_puzzle.dart';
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
      expect((await store.loadSlots())['normal']?.puzzle, puzzle);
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
      expect(await store.loadSlots(), isEmpty);
    },
  );
  test('upgrades SQLite v1 without deleting data, serializes writes', () async {
    final dir = await Directory.systemTemp.createTemp('sudoku-v1-');
    final dbPath = '${dir.path}/upgrade.db';
    final old = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE records (id TEXT PRIMARY KEY, date TEXT NOT NULL, payload TEXT NOT NULL)',
          );
        },
      ),
    );
    final date = '2026-11-25T00:00:00Z';
    final record = {
      'date': date,
      'won': true,
      'difficulty': 'easy',
      'seconds': 23,
      'mistakes': 0,
      'hints': 0,
    };
    await old.insert('kv', {'key': 'migrated', 'value': '1'});
    await old.insert('kv', {
      'key': 'settings',
      'value': jsonEncode({'theme': 'dark'}),
    });
    await old.insert('records', {
      'id': 'old',
      'date': date,
      'payload': jsonEncode(record),
    });
    await old.insert('records', {
      'id': 'malformed',
      'date': date,
      'payload': '{"date":"bad"}',
    });
    await old.close();
    SharedPreferences.setMockInitialValues({
      'game_records_v1': [jsonEncode(record)],
    });
    final store = LocalStore(factory: databaseFactoryFfi, databasePath: dbPath);
    addTearDown(() async {
      await store.close();
      await dir.delete(recursive: true);
    });
    expect((await store.loadSettings())?['theme'], 'dark');
    expect(await store.loadRecords(), hasLength(1));
    await Future.wait([
      store.saveSettings({'theme': 'light'}),
      store.saveSettings({'theme': 'dark'}),
      store.saveSettings({'theme': 'system'}),
    ]);
    expect((await store.loadSettings())?['theme'], 'system');
    await store.close();
    final upgraded = await databaseFactoryFfi.openDatabase(dbPath);
    expect(await upgraded.getVersion(), 3);
    expect(await upgraded.query('records'), hasLength(2));
    expect(
      await upgraded.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='index' AND name='records_date_idx'",
      ),
      hasLength(1),
    );
    await upgraded.close();
  });
  test(
    'normal and multiple UTC dates survive switching and finishing',
    () async {
      SharedPreferences.setMockInitialValues({});
      final dir = await Directory.systemTemp.createTemp('sudoku-slots-');
      final store = LocalStore(
        factory: databaseFactoryFfi,
        databasePath: '${dir.path}/test.db',
      );
      addTearDown(() async {
        await store.close();
        await dir.delete(recursive: true);
      });
      final puzzle = SudokuEngine.generate(seed: 42, clues: 36);
      GameState state(int seconds, String? day) => GameState(
        puzzle: puzzle,
        solution: SudokuEngine.solveCopy(puzzle),
        board: [...puzzle],
        notes: List.generate(81, (_) => <int>[]),
        difficulty: Difficulty.medium,
        mistakes: 0,
        hints: 0,
        elapsedSeconds: seconds,
        logicScore: 45,
        undoStack: [],
        redoStack: [],
        actionHistory: [],
        status: 'playing',
        startedAt: DateTime.utc(2026, 11, 26, 0, 0, seconds),
        dailyDate: day,
      );
      final normal = state(10, null);
      final dayOne = state(20, '2026-11-25');
      final dayTwo = state(30, '2026-11-26');
      await store.saveGame(normal);
      await store.saveGame(dayOne);
      await store.saveGame(dayTwo);
      await store.close();
      final slots = await store.loadSlots();
      expect(slots.keys.toSet(), {
        'normal',
        'daily:2026-11-25',
        'daily:2026-11-26',
      });
      expect(slots['normal']?.elapsedSeconds, 10);
      expect(slots['daily:2026-11-25']?.elapsedSeconds, 20);
      dayOne.status = 'complete';
      await store.finishGame(dayOne, {
        'date': '2026-11-26T12:00:00Z',
        'dailyDate': dayOne.dailyDate,
        'won': true,
        'difficulty': 'medium',
        'seconds': 20,
        'mistakes': 0,
        'hints': 0,
      });
      expect((await store.loadSlots()).keys.toSet(), {
        'normal',
        'daily:2026-11-26',
      });
      await store.markMicroSolved('2026-11-26');
      await store.markMicroSolved('2026-11-26');
      expect(await store.microSolved('2026-11-26'), isTrue);
      expect(await store.loadRecords(), hasLength(1));
    },
  );

  test(
    'backup merge is atomic, idempotent and keeps local slot and settings',
    () async {
      SharedPreferences.setMockInitialValues({});
      final dir = await Directory.systemTemp.createTemp('sudoku-backup-');
      final source = LocalStore(
        factory: databaseFactoryFfi,
        databasePath: '${dir.path}/source.db',
      );
      final target = LocalStore(
        factory: databaseFactoryFfi,
        databasePath: '${dir.path}/target.db',
      );
      addTearDown(() async {
        await source.close();
        await target.close();
        await dir.delete(recursive: true);
      });
      final puzzle = SudokuEngine.generate(seed: 42, clues: 36);
      GameState make(int seconds, String? day) => GameState(
        puzzle: puzzle,
        solution: SudokuEngine.solveCopy(puzzle),
        board: puzzle,
        notes: List.generate(81, (_) => <int>[]),
        difficulty: Difficulty.medium,
        mistakes: 0,
        hints: 0,
        elapsedSeconds: seconds,
        logicScore: 45,
        undoStack: [],
        redoStack: [],
        actionHistory: [],
        status: 'playing',
        startedAt: DateTime.utc(2026, 11, 26, 0, 0, seconds),
        dailyDate: day,
      );
      await source.saveGame(make(10, null));
      await source.saveGame(make(20, '2026-11-26'));
      final finished = make(30, '2026-11-25')..status = 'complete';
      await source.finishGame(finished, {
        'date': '2026-11-25T12:00:00Z',
        'dailyDate': '2026-11-25',
        'won': true,
        'difficulty': 'medium',
        'seconds': 30,
        'mistakes': 0,
        'hints': 0,
      });
      await source.markMicroSolved('2026-11-26');
      final favorite = 'SDK1:medium:${puzzle.join()}';
      await source.saveSettings({
        'favorites': [favorite],
        'theme': 'light',
      });
      await target.saveGame(make(99, null));
      await target.saveSettings({'theme': 'dark'});
      final backup = await source.exportBackup();
      final invalid = jsonDecode(backup) as Map<String, dynamic>;
      invalid['favorites'] = ['invalid'];
      await expectLater(
        target.mergeBackup(jsonEncode(invalid)),
        throwsFormatException,
      );
      expect(await target.loadRecords(), isEmpty);
      expect((await target.loadSlots()).keys, ['normal']);
      await target.mergeBackup(backup);
      await target.mergeBackup(backup);
      expect((await target.loadSlots())['normal']?.elapsedSeconds, 99);
      expect(
        (await target.loadSlots())['daily:2026-11-26']?.elapsedSeconds,
        20,
      );
      expect(await target.loadRecords(), hasLength(1));
      expect(await target.microSolved('2026-11-26'), isTrue);
      final prefs = await target.loadSettings();
      expect(prefs?['theme'], 'dark');
      expect(prefs?['favorites'], [favorite]);
    },
  );
  test(
    'practice migration and v2 backup preserve all variant saves atomically',
    () async {
      final mini = MiniSudoku.generate(4, 19);
      final miniSave = jsonEncode({
        'seed': 19,
        'board': mini.puzzle,
        'selected': 0,
      });
      SharedPreferences.setMockInitialValues({'mini.v1.4': miniSave});
      final dir = await Directory.systemTemp.createTemp('sudoku-variants-');
      final source = LocalStore(
        factory: databaseFactoryFfi,
        databasePath: '${dir.path}/source.db',
      );
      final target = LocalStore(
        factory: databaseFactoryFfi,
        databasePath: '${dir.path}/target.db',
      );
      addTearDown(() async {
        await source.close();
        await target.close();
        await dir.delete(recursive: true);
      });
      expect(await source.loadVariant('mini.v1.4'), miniSave);
      SharedPreferences.setMockInitialValues({});
      for (final kind in SpecialistKind.values) {
        final puzzle = SpecialistPuzzle.generate(kind, 19);
        await source.saveVariant(
          'specialist.v1.${kind.name}',
          jsonEncode({
            'seed': 19,
            'board': puzzle.givens,
            'notes': List.generate(puzzle.givens.length, (_) => <int>[]),
            'mistakes': 0,
            'showErrors': true,
            'limited': false,
          }),
        );
      }
      final backup = await source.exportBackup();
      final invalid = jsonDecode(backup) as Map<String, dynamic>;
      invalid['variants'].add({
        'key': 'store_banner_removed_v1',
        'value': 'true',
      });
      await expectLater(
        target.mergeBackup(jsonEncode(invalid)),
        throwsFormatException,
      );
      expect(await target.loadVariant('mini.v1.4'), isNull);
      await target.mergeBackup(backup);
      await target.mergeBackup(backup);
      expect(await target.loadVariant('mini.v1.4'), miniSave);
      for (final kind in SpecialistKind.values) {
        final key = 'specialist.v1.${kind.name}';
        expect(await target.loadVariant(key), await source.loadVariant(key));
      }
      final legacy = jsonDecode(backup) as Map<String, dynamic>;
      legacy['version'] = 1;
      legacy.remove('variants');
      await target.mergeBackup(jsonEncode(legacy));
      expect(await target.loadVariant('mini.v1.4'), miniSave);
    },
  );
}
