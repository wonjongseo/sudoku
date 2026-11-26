import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../../data/models/game_state.dart';

/// SQLite is the source of truth. Legacy preferences are imported once.
class LocalStore {
  LocalStore({DatabaseFactory? factory, String? databasePath})
    : _factory = factory ?? databaseFactory,
      _path = databasePath;
  final DatabaseFactory _factory;
  final String? _path;

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening != null) await (await opening).close();
  }

  Future<Database>? _opening;
  Future<Database> get _db => _opening ??= _open();

  Future<Database> _open() async {
    final db = await _factory.openDatabase(
      _path ?? p.join(await _factory.getDatabasesPath(), 'daily_sudoku.db'),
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
    final prefs = await SharedPreferences.getInstance();
    await db.transaction((txn) async {
      final migrated = await txn.query(
        'kv',
        where: 'key = ?',
        whereArgs: ['migrated'],
      );
      if (migrated.isNotEmpty) return;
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
          if (DateTime.tryParse(record['date'] as String) == null) continue;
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
    });
    return db;
  }

  Future<void> _put(String key, String value) async {
    await (await _db).insert('kv', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> _get(String key) async {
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

  Future<void> saveGame(GameState state) =>
      _put('active', jsonEncode(state.toJson()));

  Future<GameState?> loadGame() async {
    final value = await _get('active');
    if (value == null) return null;
    try {
      final state = GameState.fromJson(
        jsonDecode(value) as Map<String, dynamic>,
      );
      if (state.board.length != 81 ||
          state.puzzle.length != 81 ||
          state.solution.length != 81 ||
          state.notes.length != 81 ||
          state.excluded.length != 81) {
        return null;
      }
      return state;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearGame() async {
    await (await _db).delete('kv', where: 'key = ?', whereArgs: ['active']);
  }

  Future<void> finishGame(GameState state, Map<String, Object?> record) async {
    final payload = jsonEncode(record);
    final id = state.startedAt.toIso8601String();
    final saved = jsonEncode(state.toJson());
    await (await _db).transaction((txn) async {
      await txn.insert('records', {
        'id': id,
        'date': record['date'],
        'payload': payload,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      // Keep the result for next launch, atomically with its history record.
      await txn.insert('kv', {
        'key': 'active',
        'value': saved,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<List<Map<String, dynamic>>> loadRecords() async {
    final rows = await (await _db).query('records', orderBy: 'date DESC');
    final records = <Map<String, dynamic>>[];
    for (final row in rows) {
      try {
        records.add(
          jsonDecode(row['payload'] as String) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
    return records;
  }
}
