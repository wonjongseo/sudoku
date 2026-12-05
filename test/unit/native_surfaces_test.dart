import 'package:flutter_test/flutter_test.dart';
import 'package:daily_sudoku/app/features/native_surfaces.dart';
import 'package:daily_sudoku/app/features/puzzle_features.dart';

void main() {
  test(
    'mini puzzles are UTC stable and have one blank and valid rows/boxes',
    () {
      for (var i = 0; i < 366; i++) {
        final date = DateTime.utc(2026, 1, 1).add(Duration(days: i));
        final quiz = MicroPuzzle.forDay(date);
        expect(
          quiz.board,
          MicroPuzzle.forDay(date.add(const Duration(hours: 23))).board,
        );
        expect(quiz.board.where((n) => n == 0), hasLength(1));
        final solved = quiz.board.map((n) => n == 0 ? quiz.answer : n).toList();
        for (var row = 0; row < 4; row++) {
          expect(solved.sublist(row * 4, row * 4 + 4).toSet(), {1, 2, 3, 4});
          expect(
            {for (var r = 0; r < 4; r++) solved[r * 4 + row]},
            {1, 2, 3, 4},
          );
          final start = row ~/ 2 * 8 + row % 2 * 2;
          expect(
            {
              solved[start],
              solved[start + 1],
              solved[start + 4],
              solved[start + 5],
            },
            {1, 2, 3, 4},
          );
        }
      }
    },
  );
  test('external code and editable rows require unique valid puzzle', () {
    const grid =
        '530070000600195000098000060800060003400803001700020006060000280000419005000080079';
    final rows = [
      for (var i = 0; i < 9; i++) grid.substring(i * 9, i * 9 + 9),
    ].join('\n').replaceAll('0', '.');
    expect(normalizeExternalPuzzle(rows), 'SDK1:medium:$grid');
    expect(PuzzleCode.decode(normalizeExternalPuzzle(rows)).$1.join(), grid);
    expect(
      () => normalizeExternalPuzzle('https://example.com'),
      throwsFormatException,
    );
    expect(
      () => PuzzleCode.decode(
        normalizeExternalPuzzle(List.filled(81, '0').join()),
      ),
      throwsFormatException,
    );
  });
}
