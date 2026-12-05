import 'dart:math';

import '../../core/enums/difficulty.dart';

part 'human_difficulty.dart';

enum HintTechnique {
  nakedSingle,
  hiddenSingle,
  lockedCandidates,
  nakedPair,
  hiddenPair,
  xWing,
  xyWing,
  swordfish,
}

class SudokuHint {
  const SudokuHint({
    required this.technique,
    required this.cells,
    required this.value,
    required this.explanationKey,
    this.eliminations = const {},
  });
  final HintTechnique technique;
  final List<int> cells;
  final int value;
  final String explanationKey;
  final Map<int, Set<int>> eliminations;
  bool get isPlacement => eliminations.isEmpty;
}

/// 순수 Dart로 동작하는 스도쿠 보드, 검증, 생성 엔진.
class SudokuEngine {
  static const int size = 9;
  static const int empty = 0;

  static List<int> generate({
    required int seed,
    required int clues,
    int? minimumScore,
    int? maximumScore,
    int maxAttempts = 64,
  }) {
    if (clues < 17 || clues > 81) throw ArgumentError.value(clues);
    if (maxAttempts < 1 ||
        (minimumScore != null &&
            maximumScore != null &&
            minimumScore > maximumScore)) {
      throw ArgumentError('Invalid puzzle generation limits');
    }
    final random = Random(seed);
    List<int>? best;
    var bestDistance = 1 << 30;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final puzzle = List<int>.filled(81, 0);
      _SearchBoard(puzzle).solve(random: random);
      final positions = List<int>.generate(81, (i) => i)..shuffle(random);
      var remaining = 81;
      for (final index in positions) {
        if (remaining <= clues) break;
        final value = puzzle[index];
        puzzle[index] = 0;
        if (countSolutions(puzzle) != 1) {
          puzzle[index] = value;
        } else {
          remaining--;
        }
      }
      if (minimumScore == null && maximumScore == null && remaining == clues) {
        return puzzle;
      }
      final score = rateDifficulty(puzzle);
      final distance =
          (remaining - clues) * 4 +
          max(0, (minimumScore ?? score) - score) +
          max(0, score - (maximumScore ?? score));
      if (distance < bestDistance) {
        best = puzzle;
        bestDistance = distance.toInt();
      }
      if (distance == 0) return puzzle;
    }
    // A rated puzzle must never silently be displayed as the wrong difficulty.
    if (minimumScore != null || maximumScore != null) {
      final fallback = _ratedFallback(clues, minimumScore, maximumScore, seed);
      if (fallback != null) return fallback;
      throw StateError('No puzzle matches the requested rating');
    }
    return best!;
  }

  static bool isValidPartial(List<int> board) =>
      board.length == 81 &&
      board.every((v) => v >= 0 && v <= 9) &&
      List.generate(81, (i) => i).every(
        (i) => board[i] == 0 || _valid(board, i, board[i], ignoreSelf: true),
      );

  static List<int> solveCopy(List<int> board) {
    if (!isValidPartial(board)) return [];
    final copy = [...board];
    return _SearchBoard(copy).solve() ? copy : <int>[];
  }

  static int countSolutions(List<int> board, {int limit = 2}) {
    if (limit < 1 || !isValidPartial(board)) return 0;
    final copy = [...board];
    return _SearchBoard(copy).count(limit);
  }

  static Set<int> candidates(List<int> board, int index) => {
    for (var value = 1; value <= 9; value++)
      if (_valid(board, index, value)) value,
  };

  /// 보드에서 적용 가능한 실제 논리 풀이 단계를 우선순위대로 찾는다.
  static List<Set<int>> candidateGrid(
    List<int> board, [
    List<List<int>>? excluded,
  ]) => List.generate(
    81,
    (i) => board[i] == 0
        ? candidates(board, i).difference(excluded?[i].toSet() ?? {})
        : <int>{},
  );

  static SudokuHint? findHint(List<int> board, {List<List<int>>? excluded}) {
    if (!isValidPartial(board)) return null;
    return _findStep(board, candidateGrid(board, excluded), advanced: true);
  }

  /// Extended hints do not change the legacy rating/generation trace.
  static SudokuHint? findExtendedHint(
    List<int> board, {
    List<List<int>>? excluded,
  }) {
    if (!isValidPartial(board)) return null;
    final options = candidateGrid(board, excluded);
    return _findStep(board, options, advanced: true) ?? findSwordfish(options);
  }

  /// Swordfish: three base rows/columns restrict a digit to three cover lines.
  /// Only remove candidates outside those base lines. The candidate grid must
  /// contain sound eliminations; this method never consults the answer.
  static SudokuHint? findSwordfish(List<Set<int>> options) {
    if (options.length != 81) return null;
    for (final transpose in [false, true]) {
      int cell(int row, int col) => transpose ? col * 9 + row : row * 9 + col;
      for (var digit = 1; digit <= 9; digit++) {
        final lines = List.generate(
          9,
          (r) => <int>{
            for (var c = 0; c < 9; c++)
              if (options[cell(r, c)].contains(digit)) c,
          },
        );
        for (var a = 0; a < 7; a++) {
          if (lines[a].length < 2 || lines[a].length > 3) continue;
          for (var b = a + 1; b < 8; b++) {
            if (lines[b].length < 2 || lines[b].length > 3) continue;
            for (var c = b + 1; c < 9; c++) {
              if (lines[c].length < 2 || lines[c].length > 3) continue;
              final base = {a, b, c};
              final cover = {...lines[a], ...lines[b], ...lines[c]};
              if (cover.length != 3) continue;
              final changes = <int, Set<int>>{
                for (var row = 0; row < 9; row++)
                  if (!base.contains(row))
                    for (final col in cover)
                      if (options[cell(row, col)].contains(digit))
                        cell(row, col): {digit},
              };
              if (changes.isNotEmpty) {
                return SudokuHint(
                  technique: HintTechnique.swordfish,
                  cells: [
                    for (final row in base)
                      for (final col in lines[row]) cell(row, col),
                  ],
                  value: digit,
                  explanationKey: 'surface_swordfish',
                  eliminations: changes,
                );
              }
            }
          }
        }
      }
    }
    return null;
  }

  /// Finds a placement on exactly the requested empty cell. A null result
  /// means no immediate naked/hidden single was found for that cell.
  /// Never substitutes a logical move somewhere else on the board.
  static SudokuHint? findHintForCell(
    List<int> board,
    int target, {
    List<List<int>>? excluded,
  }) {
    if (!isValidPartial(board) ||
        target < 0 ||
        target >= 81 ||
        board[target] != 0) {
      return null;
    }
    final options = candidateGrid(board, excluded);
    for (var i = 0; i < 81; i++) {
      if (board[i] == 0 && options[i].isEmpty) return null;
    }
    final candidates = options[target];
    if (candidates.length == 1) {
      return SudokuHint(
        technique: HintTechnique.nakedSingle,
        cells: [target],
        value: candidates.single,
        explanationKey: 'hintNakedSingle',
      );
    }
    for (var u = 0; u < 27; u++) {
      final unit = _unitCells(u);
      if (!unit.contains(target)) continue;
      for (final digit in candidates) {
        if (unit.every((i) => i == target || !options[i].contains(digit))) {
          return SudokuHint(
            technique: HintTechnique.hiddenSingle,
            cells: [target],
            value: digit,
            explanationKey: 'hintHiddenSingle',
          );
        }
      }
    }
    return null;
  }

  static SudokuHint? _findStep(
    List<int> board,
    List<Set<int>> options, {
    bool advanced = false,
  }) {
    SudokuHint placement(
      HintTechnique technique,
      int i,
      int value,
      String key,
    ) => SudokuHint(
      technique: technique,
      cells: [i],
      value: value,
      explanationKey: key,
    );
    SudokuHint? removal(
      HintTechnique technique,
      List<int> sources,
      int value,
      String key,
      Map<int, Set<int>> changes,
    ) {
      changes.removeWhere((i, values) => values.isEmpty);
      if (changes.isEmpty) return null;
      return SudokuHint(
        technique: technique,
        cells: sources,
        value: value,
        explanationKey: key,
        eliminations: changes,
      );
    }

    for (var i = 0; i < 81; i++) {
      if (board[i] == 0 && options[i].isEmpty) return null;
      if (options[i].length == 1) {
        return placement(
          HintTechnique.nakedSingle,
          i,
          options[i].first,
          'hintNakedSingle',
        );
      }
    }
    for (var u = 0; u < 27; u++) {
      final unit = _unitCells(u);
      for (var n = 1; n <= 9; n++) {
        final spots = unit.where((i) => options[i].contains(n)).toList();
        if (spots.length == 1) {
          return placement(
            HintTechnique.hiddenSingle,
            spots.single,
            n,
            'hintHiddenSingle',
          );
        }
      }
    }
    // Pointing and claiming: intersect any line with a box.
    for (var u = 0; u < 27; u++) {
      final unit = _unitCells(u);
      for (var n = 1; n <= 9; n++) {
        final spots = unit.where((i) => options[i].contains(n)).toList();
        if (spots.length < 2) continue;
        for (var v = 0; v < 27; v++) {
          if ((u < 18) == (v < 18)) continue;
          final other = _unitCells(v);
          if (!spots.every(other.contains)) continue;
          final hint = removal(
            HintTechnique.lockedCandidates,
            spots,
            n,
            'hintLockedCandidates',
            {
              for (final i in other)
                if (!unit.contains(i) && options[i].contains(n)) i: {n},
            },
          );
          if (hint != null) return hint;
        }
      }
    }
    for (var u = 0; u < 27; u++) {
      final cells = _unitCells(u).where((i) => board[i] == 0).toList();
      for (final a in cells) {
        final pair = options[a];
        if (pair.length != 2) continue;
        final spots = cells
            .where(
              (i) => options[i].length == 2 && options[i].containsAll(pair),
            )
            .toList();
        if (spots.length != 2) continue;
        final hint = removal(
          HintTechnique.nakedPair,
          spots,
          pair.first,
          'hintNakedPair',
          {
            for (final i in cells)
              if (!spots.contains(i)) i: options[i].intersection(pair),
          },
        );
        if (hint != null) return hint;
      }
      for (var a = 1; a <= 8; a++) {
        for (var b = a + 1; b <= 9; b++) {
          final spots = cells
              .where((i) => options[i].contains(a) || options[i].contains(b))
              .toList();
          if (spots.length != 2 ||
              !spots.every((i) => options[i].containsAll({a, b}))) {
            continue;
          }
          final hint = removal(
            HintTechnique.hiddenPair,
            spots,
            a,
            'hintHiddenPair',
            {
              for (final i in spots) i: options[i].difference({a, b}),
            },
          );
          if (hint != null) return hint;
        }
      }
    }
    return advanced ? _advancedStep(options) : null;
  }

  /// Applies one real logical step without consulting the answer.
  static void applyStep(
    List<int> board,
    List<Set<int>> options,
    SudokuHint hint,
  ) {
    if (hint.isPlacement) {
      final target = hint.cells.first;
      board[target] = hint.value;
      options[target].clear();
      for (var i = 0; i < 81; i++) {
        if (board[i] == 0 && arePeers(i, target)) {
          options[i].remove(hint.value);
        }
      }
    } else {
      for (final entry in hint.eliminations.entries) {
        options[entry.key].removeAll(entry.value);
      }
    }
  }

  static bool arePeers(int a, int b) =>
      a ~/ 9 == b ~/ 9 ||
      a % 9 == b % 9 ||
      (a ~/ 27 == b ~/ 27 && a % 9 ~/ 3 == b % 9 ~/ 3);

  static List<int> _unitCells(int unit) {
    if (unit < 9) return List.generate(9, (i) => unit * 9 + i);
    if (unit < 18) return List.generate(9, (i) => i * 9 + unit - 9);
    final box = unit - 18, row = box ~/ 3 * 3, col = box % 3 * 3;
    return [
      for (var r = row; r < row + 3; r++)
        for (var c = col; c < col + 3; c++) r * 9 + c,
    ];
  }

  /// 후보 수와 필요한 논리 전략으로 난이도를 평가한다.
  static int rateDifficulty(List<int> puzzle) {
    if (solveCopy(puzzle).isEmpty) return 10000;
    final board = [...puzzle];
    final options = candidateGrid(board);
    var score = 0;
    for (var step = 0; step < 810 && board.contains(0); step++) {
      final hint = _findStep(board, options);
      if (hint == null) return score + 1000;
      score += switch (hint.technique) {
        HintTechnique.nakedSingle => 1,
        HintTechnique.hiddenSingle => 3,
        HintTechnique.lockedCandidates => 8,
        HintTechnique.nakedPair => 12,
        HintTechnique.hiddenPair => 16,
        HintTechnique.xWing => 30,
        HintTechnique.xyWing => 40,
        HintTechnique.swordfish => 50,
      };
      applyStep(board, options, hint);
    }
    return isComplete(board) ? score : score + 1000;
  }

  static bool isComplete(List<int> board) =>
      isValidPartial(board) && !board.contains(0);

  static List<int>? _ratedFallback(int clues, int? min, int? max, int seed) {
    final bank = _ratedPuzzleBank[clues];
    if (bank == null) return null;
    // Rotation within the locally verified bank is deterministic.
    final offset = Random(seed).nextInt(bank.length);
    for (var i = 0; i < bank.length; i++) {
      final board = bank[(i + offset) % bank.length]
          .split('')
          .map(int.parse)
          .toList();
      final score = rateDifficulty(board);
      if (board.where((v) => v != 0).length == clues &&
          (min == null || score >= min) &&
          (max == null || score <= max) &&
          countSolutions(board) == 1) {
        return board;
      }
    }
    return null;
  }

  static bool _valid(
    List<int> board,
    int index,
    int value, {
    bool ignoreSelf = false,
  }) {
    final row = index ~/ 9, column = index % 9;
    for (var i = 0; i < 9; i++) {
      final rowIndex = row * 9 + i, columnIndex = i * 9 + column;
      if ((!ignoreSelf || rowIndex != index) && board[rowIndex] == value) {
        return false;
      }
      if ((!ignoreSelf || columnIndex != index) &&
          board[columnIndex] == value) {
        return false;
      }
    }
    final boxRow = row ~/ 3 * 3, boxColumn = column ~/ 3 * 3;
    for (var r = boxRow; r < boxRow + 3; r++) {
      for (var c = boxColumn; c < boxColumn + 3; c++) {
        final boxIndex = r * 9 + c;
        if ((!ignoreSelf || boxIndex != index) && board[boxIndex] == value) {
          return false;
        }
      }
    }
    return true;
  }
}

// Bit masks make generation / uniqueness checks fast without depending on UI.
class _SearchBoard {
  _SearchBoard(this.board) {
    for (var i = 0; i < 81; i++) {
      if (board[i] != 0) _mark(i, board[i]);
    }
  }
  final List<int> board;
  final rows = List<int>.filled(9, 0);
  final columns = List<int>.filled(9, 0);
  final boxes = List<int>.filled(9, 0);
  int _box(int i) => i ~/ 27 * 3 + i % 9 ~/ 3;
  int _mask(int i) => 0x1ff & ~(rows[i ~/ 9] | columns[i % 9] | boxes[_box(i)]);
  void _mark(int i, int value) {
    final bit = 1 << (value - 1);
    rows[i ~/ 9] |= bit;
    columns[i % 9] |= bit;
    boxes[_box(i)] |= bit;
  }

  void _set(int i, int value) {
    board[i] = value;
    _mark(i, value);
  }

  void _clear(int i, int value) {
    final mask = ~(1 << (value - 1));
    rows[i ~/ 9] &= mask;
    columns[i % 9] &= mask;
    boxes[_box(i)] &= mask;
    board[i] = 0;
  }

  int _bestEmpty() {
    var best = -1, fewest = 10;
    for (var i = 0; i < 81; i++) {
      if (board[i] != 0) continue;
      var mask = _mask(i), count = 0;
      while (mask != 0) {
        mask &= mask - 1;
        count++;
      }
      if (count < fewest) {
        best = i;
        fewest = count;
        if (count <= 1) break;
      }
    }
    return best;
  }

  bool solve({Random? random}) {
    final i = _bestEmpty();
    if (i == -1) return true;
    final mask = _mask(i);
    final values = List<int>.generate(9, (i) => i + 1);
    if (random != null) values.shuffle(random);
    for (final v in values) {
      if (mask & (1 << (v - 1)) == 0) continue;
      _set(i, v);
      if (solve(random: random)) return true;
      _clear(i, v);
    }
    return false;
  }

  int count(int limit) {
    final i = _bestEmpty();
    if (i == -1) return 1;
    final mask = _mask(i);
    var found = 0;
    for (var v = 1; v <= 9 && found < limit; v++) {
      if (mask & (1 << (v - 1)) == 0) continue;
      _set(i, v);
      found += count(limit - found);
      _clear(i, v);
    }
    return found;
  }
}

const _ratedPuzzleBank = <int, List<String>>{
  42: [
    '601000008728000695304008100000080430286004051140020876005960003802453009007010064',
    '300080026020300105050192340431075200209068531008010794600024003040809002700000400',
    '100045720420867100005010608000402000570193480940608003007001060603000007204086391',
    '001200050052600380903480601086040003000761948700308000010820495504003000098070132',
    '005023874074560201020040500006002453000635900358700002000200045530080600209056710',
    '000700301105809600967010540800430067071020800009670105400187206500000010716500480',
    '600010542100634000804290301500040010041580600308127004085070006403809005090052008',
    '004926050120875004597301802061080003300607040000090780900418600245069000010000409',
    '030400091507093086906082340090200810008041650000530974003070029000629008009004067',
    '300000700700036800500987410020049000080350920050760104001004608006128579805670201',
    '008020094039800020020600703893100567040086902002030010006490051905003246304200800',
    '600471053070200004000065071000649000060002005410507962036004519752008430190050008',
    '005040000903050470600030018000185394439672850008093007360000005500320906290504080',
    '897054623524390087036002549065710200000249006040600901600003000300001095000080300',
    '090062400800040695064000000389056041040009003001408906032014507600097280008620019',
    '400098100010500300058341700800902000102685439900000005080203970360059824201070500',
  ],
  36: [
    '601000000728000695300008100000000430286004051140020806005960003802050009007010064',
    '300000026020300100000192340431075200209060530008010790600024003040809002700000400',
    '100045020420867100005010600000402000570190480900600003007001060603000007204086091',
    '000200050052600380903480601086040003000761948700308000000800095504003000090000132',
    '005023874074560201000040500006002450000630900358700002000200005530000600209006710',
    '000700301105809600007010540800430067071020800000670105400187206500000000700500480',
    '500078400000600578907000230005701080108006057079805142050002000003087000000510700',
    '000926050120875004597300802061080000300600040000090700900418600245069000010000400',
    '030400091507093086906082340090200800008041600000530074000070029000029008000004067',
    '300000000000036800500987010020049000080350920050760104001004608006120579005670001',
    '008020094009800020000600703893100060040086902002030010006490051005003246304000800',
    '600001053070200004000065070000600000060002005410507962036004510752008430190050008',
    '005040000903050070600030018000185094039672000008093007360000005500020906290504080',
    '807054623524390007036000049065710200000209006040600001600003000300001095000080300',
    '000062400000000095064000000389056041040009003001408900002014507600097280008620019',
    '400098100010500000000341700800902000102680439900000005080203970360059824201000000',
  ],
  31: [
    '097100054005700000201030096030002000072800000900307010060081500500000460003070009',
    '000500032090032000000849007000007201210000300369000705400120050050076003020000004',
    '000000807000759310000100200080500490010000602046010508065830000408002160000040000',
    '200005000430000200070000800000506142001048370043007000064080050310000008802060001',
    '600080000000900650001360024006000000005000317089070040000000091004030068058700432',
    '801002000420500030005000029006039000039004170584070002000000000903700008740980000',
    '040302019010090400309004000500039001006005207003600000080050000230006508007400100',
    '000926050120070004007300802061080000300600040000090700900418000245069000010000400',
    '020600000009000120856040009035001207010000304200000510100003002060800400000026970',
    '300000000000036800500987010020040000080350920050060104001004600006120570000670001',
    '058007009003040807000950002000065700461000008000000436000700013240800970300000080',
    '600001000070200004000065070000600000060000005410507962036004010752008430090050008',
    '007020104000005090015630007003000400029000030006082015001200000208060001630008700',
    '080709020604528003000600050010406200000300004060052000826070000030005000507960000',
    '763000540500030900490000837670043090000800050000600000006000070940000280800910400',
    '700000008000008210802001695030000070900800004000023000583400020200600050460005081',
  ],
  27: [
    '000300001750010000020000074970000000000000807300908020002030600610540008007600040',
    '000500002090032000000849000000007201210000300369000705400100050050076000020000004',
    '000000000007080034059740001500019068608000042040000300036004000004502000000100000',
    '041000003009000020020800009064000030502900100000080260070100000203000071900003080',
    '000070000000420000040100062400000500007800630008094000702908006580000900014000070',
    '007000050054000103009405008005010200020800900400003086000000002300002810000090060',
    '000078400000600008907000230005701080100006050009005142050002000003080000000500700',
    '000006050120070004007300802061080000300600040000090700900400000245069000010000400',
    '000000009500060000804000760053200870480600000009080050930100000000500000170003420',
    '600004890015000400000007013008510070702003000060000000000070030200000086040809050',
    '067000008000090010300700000000000070608005900000000030030508029040003657702400080',
    '600001000070200004000065070000600000060000005410000962036004010002008430090050008',
    '708600300000900008010300000005000102876402050200000000000290860040706005000005000',
    '807050600524390007036000040005710200000209006040000000000003000300001095000080000',
    '000020006230900000510073089860004002050097000000000100000000020400052800700060005',
    '400098100000000000000341700800002000102680409900000005080003070360050024001000000',
  ],
};
