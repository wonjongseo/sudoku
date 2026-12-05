// ignore_for_file: avoid_print
import 'package:daily_sudoku/app/features/specialist_puzzle.dart';

void main(List<String> args) {
  final samples = args.isEmpty ? 100 : int.parse(args.first);
  if (samples < 1) throw ArgumentError('Sample count must be positive');
  for (final kind in SpecialistKind.values) {
    final watch = Stopwatch()..start();
    final seen = <String>{};
    for (var seed = 0; seed < samples; seed++) {
      final p = SpecialistPuzzle.generate(kind, 20261205 + seed);
      if (p.countSolutions(p.givens, budget: 500000) != 1 ||
          p.countSolutions(p.solution) != 1 ||
          !p.givens.contains(0)) {
        throw StateError('${kind.name}: invalid or nonunique puzzle at $seed');
      }
      for (final unit in p.units) {
        if (unit.length != p.digits ||
            unit.map((i) => p.solution[i]).toSet().length != p.digits) {
          throw StateError('${kind.name}: invalid unit at $seed');
        }
      }
      for (final cage in p.cages) {
        if (cage.cells.fold<int>(0, (sum, i) => sum + p.solution[i]) !=
                cage.total ||
            cage.cells.map((i) => p.solution[i]).toSet().length !=
                cage.cells.length) {
          throw StateError('Invalid cage at $seed');
        }
      }
      seen.add(p.givens.join(','));
    }
    print(
      '${kind.name}: $samples unique-solution puzzles, ${seen.length} distinct, ${watch.elapsedMilliseconds} ms',
    );
  }
}
