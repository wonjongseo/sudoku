import 'dart:convert';
import 'mini_sudoku.dart';
import 'specialist_puzzle.dart';

/// Portable practice saves. Only known game keys are allowed, never settings
/// or purchase entitlements. Seeded givens are checked before importing.
class VariantSave {
  static final keys = <String>{
    for (final size in [4, 6, 9]) 'mini.v1.$size',
    for (final kind in SpecialistKind.values) 'specialist.v1.${kind.name}',
  };

  static void validate(String key, String input) {
    if (!keys.contains(key) || input.length > 65536) {
      throw const FormatException('Invalid variant save');
    }
    final data = jsonDecode(input);
    if (data is! Map<String, dynamic> || data['seed'] is! int) {
      throw const FormatException('Invalid variant seed');
    }
    final seed = data['seed'] as int;
    final List<int> givens;
    final int digits;
    if (key.startsWith('mini.')) {
      digits = int.parse(key.split('.').last);
      givens = MiniSudoku.generate(digits, seed).puzzle;
    } else {
      final kind = SpecialistKind.values.byName(key.split('.').last);
      final puzzle = SpecialistPuzzle.generate(kind, seed);
      digits = puzzle.digits;
      givens = puzzle.givens;
      final notes = data['notes'];
      if (notes is! List ||
          notes.length != givens.length ||
          notes.any(
            (row) =>
                row is! List ||
                row.length > digits ||
                row.any((v) => v is! int || v < 1 || v > digits),
          ) ||
          data['mistakes'] is! int ||
          (data['mistakes'] as int) < 0 ||
          data['showErrors'] is! bool ||
          data['limited'] is! bool) {
        throw const FormatException('Invalid variant notes or rules');
      }
    }
    final board = data['board'];
    if (board is! List || board.length != givens.length) {
      throw const FormatException('Invalid variant board');
    }
    for (var i = 0; i < board.length; i++) {
      final value = board[i];
      if (value is! int ||
          (givens[i] != 0 ? value != givens[i] : value < 0 || value > digits)) {
        throw const FormatException('Invalid variant cell');
      }
    }
    final selected = data['selected'];
    if (selected != null &&
        (selected is! int || selected < 0 || selected >= board.length)) {
      throw const FormatException('Invalid variant selection');
    }
  }
}
