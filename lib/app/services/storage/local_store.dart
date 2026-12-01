import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../../data/models/game_state.dart';
import '../../core/enums/difficulty.dart';
import '../../sudoku/engine/sudoku_engine.dart';

/// SQLite is the source of truth. Legacy preferences are imported once.
class LocalStore {
  LocalStore({DatabaseFactory? factory, String? databasePath})
    : _factory = factory ?? databaseFactory,
      _path = databasePath;
  final DatabaseFactory _factory;
  final String? _path;

  Future<void> close() async {
    await _writes;
    final opening = _opening;
    _opening = null;
    if (opening != null) await (await opening).close();
  }

  Future<Database>? _opening;
  Future<void> _writes = Future.value();
  Future<Database> get _db {
    if (_opening != null) return _opening!;
    return _opening = _open().catchError((Object error, StackTrace trace) {
      _opening = null;
      Error.throwWithStackTrace(error, trace);
    });
  }

  // Queue writes in request order. Snapshots are encoded before enqueuing.
  Future<void> _write(Future<void> Function() action) {
    final next = _writes.then((_) => action());
    _writes = next.catchError((Object _) {});
    return next;
  }

  static bool _validRecord(Map<String, dynamic> record) =>
      record['date'] is String &&
      DateTime.tryParse(record['date'] as String) != null &&
      record['won'] is bool &&
      Difficulty.values.any((d) => d.name == record['difficulty']) &&
      record['seconds'] is int &&
      (record['seconds'] as int) >= 0 &&
      record['mistakes'] is int &&
      (record['mistakes'] as int) >= 0 &&
      record['hints'] is int &&
      (record['hints'] as int) >= 0;

  static Map<String, dynamic> _safeReplay(Map<String, dynamic> record) {
    bool boardIsValid(Object? value) =>
        value is List &&
        value.length == 81 &&
        value.every((n) => n is int && n >= 0 && n <= 9);
    final frames = record['frames'];
    final puzzle = record['puzzle'];
    if (!boardIsValid(puzzle) ||
        frames is! List ||
        frames.isEmpty ||
        !frames.every(boardIsValid)) {
      return {...record}
        ..remove('frames')
        ..remove('noteFrames');
    }
    final notes = record['noteFrames'];
    if (notes is List &&
        notes.length == frames.length &&
        notes.every(
          (frame) =>
              frame is List &&
              frame.length == 81 &&
              frame.every(
                (row) =>
                    row is List &&
                    row.every((n) => n is int && n >= 1 && n <= 9),
              ),
        )) {
      return record;
    }
    return {...record}..remove('noteFrames');
  }

  Future<Database> _open() async {
    final db = await _factory.openDatabase(
      _path ?? p.join(await _factory.getDatabasesPath(), 'daily_sudoku.db'),
      options: OpenDatabaseOptions(
        version: 3,
        // v1 already has the same data tables; add an order index non-destructively.
        onUpgrade: (db, oldVersion, _) async {
          if (oldVersion < 2) {
            await db.execute(
              'CREATE INDEX IF NOT EXISTS records_date_idx ON records(date DESC)',
            );
          }
        },
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE records (id TEXT PRIMARY KEY, date TEXT NOT NULL, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE INDEX records_date_idx ON records(date DESC)',
          );
        },
      ),
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await db.transaction((txn) async {
        final migrated = await txn.query(
          'kv',
          where: 'key = ?',
          whereArgs: ['migrated'],
        );
        if (migrated.isEmpty) {
        for (final entry in {
          'active': 'active_game_v1',
          'settings': 'user_settings_v1',
        }.entries) {
          final value = prefs.getString(entry.value);
          if (value != null) {
            await txn.insert('kv', {
              'key': entry.key,
              'value': value,
            }, conflictAlgorithm: ConflictAlgorithm.ignore);
          }
        }
        final legacy = prefs.getStringList('game_records_v1') ?? [];
        for (var i = 0; i < legacy.length; i++) {
          Map<String, dynamic> record;
          try {
            record = jsonDecode(legacy[i]) as Map<String, dynamic>;
            if (!_validRecord(record)) continue;
          } catch (_) {
            // Retain the original preferences for recovery.
            continue;
          }
          await txn.insert('records', {
            'id': 'legacy-$i',
            'date': record['date'] as String,
            'payload': legacy[i],
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        await txn.insert('kv', {'key': 'migrated', 'value': '1'});
        }
        // Preserve the legacy last-active value and copy the ongoing game once.
        final slotMigration = await txn.query('kv', where: 'key = ?', whereArgs: ['slot_migration']);
        if (slotMigration.isEmpty) {
          final legacy = await txn.query('kv', where: 'key = ?', whereArgs: ['active']);
          if (legacy.isNotEmpty) {
            try {
              final raw = legacy.first['value'] as String;
              final game = GameState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
              if (game.status == 'playing') {
                await txn.insert('kv', {'key': 'slot:${slotFor(game)}', 'value': raw}, conflictAlgorithm: ConflictAlgorithm.ignore);
              }
            } on FormatException { /* Original is retained. */ }
              on TypeError { /* Original is retained. */ }
              on ArgumentError { /* Original is retained. */ }
          }
          await txn.insert('kv', {'key': 'slot_migration', 'value': '1'});
        }
      });
      return db;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<void> _put(String key, String value) => _write(() async {
    await (await _db).insert('kv', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  });

  Future<String?> _get(String key) async {
    await _writes;
    final rows = await (await _db).query(
      'kv',
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> saveSettings(Map<String, Object?> settings) =>
      _put('settings', jsonEncode(settings));
  Future<Map<String, dynamic>?> loadSettings() async {
    final value = await _get('settings');
    if (value == null) return null;
    try {
      return jsonDecode(value) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<bool> microSolved(String day) async => await _get('micro:$day') == '1';

  Future<void> markMicroSolved(String day) => _put('micro:$day', '1');

  static String slotFor(GameState state) => state.dailyDate != null
      ? 'daily:${state.dailyDate}'
      : state.origin == 'quick' ? 'quick' : 'normal';

  Future<void> saveGame(GameState state) {
    final saved = jsonEncode(state.toJson());
    final key = 'slot:${slotFor(state)}';
    final playing = state.status == 'playing';
    return _write(() async {
      await (await _db).transaction((txn) async {
        await txn.insert('kv', {'key': 'active', 'value': saved}, conflictAlgorithm: ConflictAlgorithm.replace);
        if (playing) {
          await txn.insert('kv', {'key': key, 'value': saved}, conflictAlgorithm: ConflictAlgorithm.replace);
        } else {
          await txn.delete('kv', where: 'key = ?', whereArgs: [key]);
        }
      });
    });
  }

  Future<GameState?> loadGame() async => _decodeGame(await _get('active'), 'active');

  Future<Map<String, GameState>> loadSlots() async {
    await _writes;
    final rows = await (await _db).query('kv', where: 'key LIKE ?', whereArgs: ['slot:%']);
    final slots = <String, GameState>{};
    for (final row in rows) {
      final key = row['key'] as String;
      final state = await _decodeGame(row['value'] as String, key);
      if (state != null && state.status == 'playing' && key == 'slot:${slotFor(state)}') {
        slots[slotFor(state)] = state;
      }
    }
    return slots;
  }

  Future<GameState?> _decodeGame(String? value, String key) async {
    if (value == null) return null;
    try {
      final state = GameState.fromJson(
        jsonDecode(value) as Map<String, dynamic>,
      );
      if (state.board.length != 81 ||
          state.puzzle.length != 81 ||
          state.solution.length != 81 ||
          state.notes.length != 81 ||
          state.excluded.length != 81 ||
          !SudokuEngine.isValidPartial(state.puzzle) ||
          !SudokuEngine.isComplete(state.solution) ||
          state.board.any((v) => v < 0 || v > 9) ||
          state.notes.any((r) => r.any((v) => v < 1 || v > 9)) ||
          state.excluded.any((r) => r.any((v) => v < 1 || v > 9)) ||
          List.generate(81, (i) => i).any(
            (i) =>
                state.puzzle[i] != 0 &&
                (state.puzzle[i] != state.board[i] ||
                    state.puzzle[i] != state.solution[i]),
          ) ||
          !['playing', 'over', 'complete'].contains(state.status) ||
          state.mistakes < 0 ||
          state.hints < 0 ||
          state.elapsedSeconds < 0) {
        await _put((key == 'active' ? 'active_recovery' : 'recovery:$key'), value);
        return null;
      }
      // Prune malformed old snapshots without discarding a valid active game.
      bool validSnapshot(Map<String, Object?> item) {
        try {
          final copy = GameState.fromJson({
            ...state.toJson(),
            'undoStack': [],
            'redoStack': [],
            'actionHistory': [],
          });
          copy.restoreBoard(item, autoNotes: false);
          return true;
        } catch (_) {
          return false;
        }
      }

      state.undoStack = state.undoStack.where(validSnapshot).toList();
      state.redoStack = state.redoStack.where(validSnapshot).toList();
      return state;
    } catch (_) {
      await _put((key == 'active' ? 'active_recovery' : 'recovery:$key'), value);
      return null;
    }
  }

  Future<void> clearGame() => _write(() async {
    await (await _db).delete('kv', where: 'key = ? OR key LIKE ?', whereArgs: ['active', 'slot:%']);
  });

  Future<void> finishGame(GameState state, Map<String, Object?> record) async {
    final payload = jsonEncode(record);
    final id = state.startedAt.toIso8601String();
    final saved = jsonEncode(state.toJson());
    await _write(() async {
      await (await _db).transaction((txn) async {
        await txn.insert('records', {
          'id': id,
          'date': record['date'],
          'payload': payload,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.delete('kv', where: 'key = ?', whereArgs: ['slot:${slotFor(state)}']);
        // Keep the result for next launch, atomically with its history record.
        await txn.insert('kv', {
          'key': 'active',
          'value': saved,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      });
    });
  }

  Future<List<Map<String, dynamic>>> loadRecords() async {
    await _writes;
    final rows = await (await _db).query('records', orderBy: 'date DESC');
    final records = <Map<String, dynamic>>[];
    for (final row in rows) {
      try {
        final record =
            jsonDecode(row['payload'] as String) as Map<String, dynamic>;
        if (_validRecord(record)) records.add(_safeReplay(record));
      } catch (_) {}
    }
    records.sort(
      (a, b) => DateTime.parse(
        b['date'] as String,
      ).compareTo(DateTime.parse(a['date'] as String)),
    );
    return records;
  }
}
