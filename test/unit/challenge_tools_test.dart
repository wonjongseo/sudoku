import 'package:daily_sudoku/app/features/challenge_tools.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('challenge streak ignores other modes and stops on failure', () {
    expect(
      endlessRun([
        {'origin': 'endless', 'won': true},
        {'origin': 'normal', 'won': false},
        {'origin': 'endless', 'won': false},
        {'origin': 'endless', 'won': true},
      ]),
      1,
    );
  });
  test('best time is isolated by mode and difficulty', () {
    expect(
      personalBest(
        [
          {'origin': 'timed', 'won': true, 'difficulty': 'easy', 'seconds': 1},
          {
            'origin': 'normal',
            'won': true,
            'difficulty': 'easy',
            'seconds': 20,
          },
        ],
        'easy',
        'normal',
      ),
      20,
    );
  });
  test('mistake heat rejects malformed cells', () {
    final heat = mistakeHeat([
      {
        'wrongEntries': [0, 0, 80, -1, 81, '2'],
      },
    ]);
    expect(heat[0], 2);
    expect(heat[80], 1);
    expect(heat.reduce((a, b) => a + b), 3);
  });
}
