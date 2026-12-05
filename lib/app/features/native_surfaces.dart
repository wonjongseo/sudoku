import 'package:flutter/services.dart';

/// Only these routes are accepted from native system surfaces.
class NativeSurfaces {
  static const _channel = MethodChannel('daily_sudoku/surface');
  static const routes = {
    'home',
    'daily',
    'resumeNormal',
    'records',
    'academy',
    'micro',
    'microAnswer',
    'import',
  };
  String? _lastSnapshot;

  void listen(void Function() actionReady) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'actionsReady') actionReady();
    });
  }

  void dispose() => _channel.setMethodCallHandler(null);

  Future<void> publish(Map<String, Object?> snapshot) async {
    final fingerprint = snapshot.toString();
    if (_lastSnapshot == fingerprint) return;
    try {
      await _channel.invokeMethod<void>('publish', snapshot);
      _lastSnapshot = fingerprint;
    } on MissingPluginException {
      // Desktop/web and widget tests need no native integration.
      _lastSnapshot = fingerprint;
    } on PlatformException {
      // Retry when the next snapshot is requested.
    }
  }

  Future<bool> setReminder(int? minutes) async {
    try {
      return await _channel.invokeMethod<bool>('setReminder', minutes) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<Map<String, Object?>?> takeAction() async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('takeAction');
      if (raw == null || !routes.contains(raw['route'])) return null;
      final payload = raw['payload'];
      if (payload != null && (payload is! String || payload.length > 4096)) {
        return null;
      }
      return raw;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

/// A deterministic one-blank 4×4 Sudoku, independent of 9×9 play.
class MicroPuzzle {
  const MicroPuzzle(this.day, this.board, this.answer);
  final String day;
  final List<int> board;
  final int answer;

  factory MicroPuzzle.forDay(DateTime value) {
    final utc = value.toUtc();
    final day = DateTime.utc(utc.year, utc.month, utc.day);
    final seed = day.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    final offset = seed % 4;
    final board = List.generate(16, (i) {
      final row = i ~/ 4;
      return (row * 2 + row ~/ 2 + i % 4 + offset) % 4 + 1;
    });
    final hole = seed % 16;
    final answer = board[hole];
    board[hole] = 0;
    return MicroPuzzle(day.toIso8601String().substring(0, 10), board, answer);
  }
}

/// Accept explicit SDK1 codes or an editable grid of 81 digits (dot = blank).
/// The existing PuzzleCode decoder still verifies uniqueness before starting.
String normalizeExternalPuzzle(String text) {
  final input = text.trim();
  if (input.startsWith('SDK1:')) return input;
  // Preserve dots as blank cells rather than dropping them.
  final digits = input
      .replaceAll(RegExp(r'[\s|+\-,]'), '')
      .replaceAll('.', '0');
  if (RegExp(r'^[0-9]{81}$').hasMatch(digits)) {
    return 'SDK1:medium:$digits';
  }
  throw const FormatException('Invalid puzzle grid');
}
