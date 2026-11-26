import 'package:flutter_test/flutter_test.dart';
import '../../tool/verify_engine.dart' as verification;
import 'package:daily_sudoku/app/features/puzzle_features.dart';
import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';

void main() {
  test(
    'sampled puzzle quality, real logical elimination, JSON and UTC day',
    () {
      verification.main(['8']);
    },
  );
  test('reject duplicate or malformed puzzle codes', () {
    expect(() => PuzzleCode.decode('not a code'), throwsFormatException);
    expect(
      () => PuzzleCode.decode('SDK1:medium:${List.filled(81, 1).join()}'),
      throwsFormatException,
    );
    expect(SudokuEngine.countSolutions(List.filled(81, 10)), 0);
  });
}
