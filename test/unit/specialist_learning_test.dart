import 'package:daily_sudoku/app/features/specialist_learning.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('personal and seasonal seeds are distinct and UTC stable', () {
    expect(
      personalSeed(DateTime.parse('2026-12-03T09:00:00+09:00'), false),
      personalSeed(DateTime.utc(2026, 12, 3), false),
    );
    expect(
      personalSeed(DateTime.utc(2026, 12, 3), false),
      isNot(personalSeed(DateTime.utc(2026, 12, 3), true)),
    );
  });
  test('actual hint and entry metrics are separated', () {
    final summary = summarizeActions([
      {'type': 'entry', 'wrong': true},
      {'type': 'entry', 'wrong': false},
      {'type': 'hint', 'technique': 'swordfish'},
      {'type': 'undo'},
      {'type': 'hint', 'technique': 'unsupported'},
    ]);
    expect(summary['counts'], {'entry': 2, 'wrong': 1, 'hint': 2, 'undo': 1});
    expect(summary['hints'], {'swordfish': 1});
    expect(
      aggregateProcess([
        {'processSummary': summary},
      ], 'hints'),
      {'swordfish': 1},
    );
  });
  test('winter season crosses year boundary without double counting', () {
    final days = {
      for (var i = 0; i < 5; i++)
        '2026-12-${(i + 1).toString().padLeft(2, '0')}',
      for (var i = 0; i < 5; i++)
        '2027-01-${(i + 1).toString().padLeft(2, '0')}',
    };
    expect(hasSeasonAchievement(days), isTrue);
  });
  test('theme preset parsing refuses unknown font and invalid values', () {
    final data = readThemePresets({
      'valid': {'color': 0x123456, 'font': 'mono', 'grid': 'soft'},
      'invalid': {'color': false, 'font': 'bad', 'grid': 'soft'},
    });
    expect(data, {
      'valid': {'color': 0xff123456, 'font': 'mono', 'grid': 'soft'},
    });
  });
}
