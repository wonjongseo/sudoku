import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final transpose in [false, true]) {
    test(
      'Swordfish removes only candidates outside three base lines ($transpose)',
      () {
        int cell(int r, int c) => transpose ? c * 9 + r : r * 9 + c;
        final options = List.generate(81, (_) => <int>{});
        for (final (r, c) in [
          (0, 1),
          (0, 4),
          (3, 4),
          (3, 7),
          (6, 1),
          (6, 7),
          (1, 1),
          (4, 4),
          (8, 7),
          (8, 8),
        ]) {
          options[cell(r, c)].add(5);
        }
        final hint = SudokuEngine.findSwordfish(options);
        expect(hint?.technique, HintTechnique.swordfish);
        expect(hint?.eliminations.keys.toSet(), {
          cell(1, 1),
          cell(4, 4),
          cell(8, 7),
        });
        expect(hint?.cells.toSet(), {
          cell(0, 1),
          cell(0, 4),
          cell(3, 4),
          cell(3, 7),
          cell(6, 1),
          cell(6, 7),
        });
        expect(options[cell(8, 8)], {5});
      },
    );
  }
  test('does not invent an elimination when cover set is too large', () {
    final grid = List.generate(81, (_) => <int>{});
    for (final i in [0, 1, 12, 13, 24, 25]) {
      grid[i].add(4);
    }
    expect(SudokuEngine.findSwordfish(grid), isNull);
  });
}
