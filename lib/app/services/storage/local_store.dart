import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/game_state.dart';

/// 초기 버전용 로컬 저장소. 게임 저장/설정은 SQLite 전환 전까지 기기에 보관한다.
class LocalStore {
  static const _activeKey = 'active_game_v1';
  static const _recordsKey = 'game_records_v1';
  static const _settingsKey = 'user_settings_v1';

  Future<void> saveSettings(Map<String, Object?> settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings));
  }

  Future<Map<String, dynamic>?> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_settingsKey);
    return value == null ? null : jsonDecode(value) as Map<String, dynamic>;
  }

  Future<void> saveGame(GameState state) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_activeKey, jsonEncode(state.toJson()));
  }

  Future<GameState?> loadGame() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_activeKey);
    if (value == null) return null;
    try {
      return GameState.fromJson(jsonDecode(value) as Map<String, dynamic>);
    } catch (_) {
      await prefs.remove(_activeKey);
      return null;
    }
  }

  Future<void> clearGame() async =>
      (await SharedPreferences.getInstance()).remove(_activeKey);
  Future<void> saveRecord(Map<String, Object?> record) async {
    final prefs = await SharedPreferences.getInstance();
    final records = prefs.getStringList(_recordsKey) ?? [];
    records.insert(0, jsonEncode(record));
    await prefs.setStringList(_recordsKey, records.take(500).toList());
  }

  Future<List<Map<String, dynamic>>> loadRecords() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_recordsKey) ?? [])
        .map((e) => jsonDecode(e) as Map<String, dynamic>)
        .toList();
  }
}
