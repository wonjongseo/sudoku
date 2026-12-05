import 'package:daily_sudoku/app/features/specialist_puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final kind in SpecialistKind.values) {
    test('${kind.name}: valid unique solution, givens, regions and cages', () {
      for (final seed in [3, 29, 701]) {
        final p = SpecialistPuzzle.generate(kind, seed);
        expect(p.countSolutions(p.givens, budget: 500000), 1);
        expect(p.countSolutions(p.solution), 1);
        expect(p.givens.where((n) => n == 0), isNotEmpty);
        for (final unit in p.units) {
          expect(unit.length, p.digits);
          expect(unit.map((i) => p.solution[i]).toSet().length, p.digits);
        }
        for (final cage in p.cages) {
          expect(
            cage.cells.map((i) => p.solution[i]).toSet().length,
            cage.cells.length,
          );
          expect(
            cage.cells.fold<int>(0, (s, i) => s + p.solution[i]),
            cage.total,
          );
        }
        if (kind == SpecialistKind.samurai) {
          expect(p.solution.where((n) => n > 0).length, 369);
        }
        if (kind == SpecialistKind.jigsaw) {
          for (final id in p.regions.toSet()) {
            final cells = {
              for (var i = 0; i < 81; i++)
                if (p.regions[i] == id) i,
            };
            expect(cells.length, 9);
            final visited = {cells.first};
            while (true) {
              final next = cells
                  .where(
                    (i) => visited.any(
                      (j) =>
                          (i ~/ 9 - j ~/ 9).abs() + (i % 9 - j % 9).abs() == 1,
                    ),
                  )
                  .toSet();
              final old = visited.length;
              visited.addAll(next);
              if (old == visited.length) break;
            }
            expect(visited.length, 9);
          }
        }
      }
    });
  }
}
