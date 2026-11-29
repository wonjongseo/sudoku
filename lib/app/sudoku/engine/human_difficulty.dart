part of 'sudoku_engine.dart';

/// A trace of actual placements and candidate removals, never backtracking.
class HumanSolveReport {
  HumanSolveReport({
    required this.solved,
    required this.clues,
    required Map<HintTechnique, int> steps,
  }) : steps = Map.unmodifiable(steps);

  final bool solved;
  final int clues;
  final Map<HintTechnique, int> steps;

  int count(HintTechnique technique) => steps[technique] ?? 0;
  int get pairSteps =>
      count(HintTechnique.nakedPair) + count(HintTechnique.hiddenPair);
  int get basicEliminations =>
      count(HintTechnique.lockedCandidates) + pairSteps;
  int get advancedSteps =>
      count(HintTechnique.xWing) + count(HintTechnique.xyWing);

  /// Deliberately leave ambiguous or unsolved puzzles unclassified.
  /// A high numerical score alone can never promote a puzzle.
  Difficulty? get difficulty {
    if (!solved || clues == 81) return null;
    if (advancedSteps > 0) return Difficulty.expert;
    if (basicEliminations >= 2 && pairSteps >= 1) return Difficulty.hard;
    if (basicEliminations == 0 && count(HintTechnique.hiddenSingle) > 0) {
      return Difficulty.medium;
    }
    if (basicEliminations == 0 && count(HintTechnique.hiddenSingle) == 0) {
      return Difficulty.easy;
    }
    return null;
  }

  int get score => steps.entries.fold<int>(
    0,
    (sum, entry) =>
        sum +
        entry.value *
            (switch (entry.key) {
              HintTechnique.nakedSingle => 1,
              HintTechnique.hiddenSingle => 3,
              HintTechnique.lockedCandidates => 8,
              HintTechnique.nakedPair => 12,
              HintTechnique.hiddenPair => 16,
              HintTechnique.xWing => 30,
              HintTechnique.xyWing => 40,
            }),
  );
}

/// Human-style rating and generation for new, regular games.
/// The legacy generator remains intact for cross-version UTC daily puzzles.
class SudokuDifficultyGenerator {
  static (int, int) clueRange(Difficulty difficulty) => switch (difficulty) {
    Difficulty.easy => (40, 42),
    Difficulty.medium => (34, 36),
    Difficulty.hard => (28, 30),
    Difficulty.expert => (25, 27),
  };

  static HumanSolveReport analyze(List<int> puzzle) {
    final clues = puzzle.where((v) => v != 0).length;
    final steps = <HintTechnique, int>{};
    if (!SudokuEngine.isValidPartial(puzzle)) {
      return HumanSolveReport(solved: false, clues: clues, steps: steps);
    }
    final board = [...puzzle];
    final options = SudokuEngine.candidateGrid(board);
    // Each successful step either places a value or deletes a candidate.
    // There are at most 81*9 candidates and 81 placements.
    for (var i = 0; i < 810 && board.contains(0); i++) {
      final hint = SudokuEngine._findStep(board, options, advanced: true);
      if (hint == null) break;
      steps.update(hint.technique, (n) => n + 1, ifAbsent: () => 1);
      SudokuEngine.applyStep(board, options, hint);
    }
    return HumanSolveReport(
      solved: SudokuEngine.isComplete(board),
      clues: clues,
      steps: steps,
    );
  }

  static bool matches(List<int> puzzle, Difficulty difficulty) {
    final report = analyze(puzzle);
    final (minClues, maxClues) = clueRange(difficulty);
    return report.difficulty == difficulty &&
        report.clues >= minClues &&
        report.clues <= maxClues &&
        SudokuEngine.countSolutions(puzzle) == 1;
  }

  /// Try fresh puzzles for variety, then a validated local bank. Every
  /// transformed fallback is re-rated because solver scan order can change.
  /// Never return a puzzle belonging to a different difficulty.
  static List<int> generate({
    required int seed,
    required Difficulty difficulty,
    int freshAttempts = 8,
  }) {
    if (freshAttempts < 0) throw ArgumentError.value(freshAttempts);
    final random = Random(seed);
    final (minClues, maxClues) = clueRange(difficulty);
    for (var i = 0; i < freshAttempts; i++) {
      final puzzle = SudokuEngine.generate(
        seed: random.nextInt(1 << 31),
        clues: minClues + random.nextInt(maxClues - minClues + 1),
        maxAttempts: 1,
      );
      if (matches(puzzle, difficulty)) return puzzle;
    }
    final bank = _humanPuzzleBank[difficulty]!;
    final offset = random.nextInt(bank.length);
    for (var i = 0; i < bank.length; i++) {
      final original = bank[(offset + i) % bank.length]
          .split('')
          .map(int.parse)
          .toList();
      final variant = _permute(original, random);
      if (matches(variant, difficulty)) return variant;
      if (matches(original, difficulty)) return original;
    }
    throw StateError('No verified puzzle matches the requested difficulty');
  }

  static List<int> _permute(List<int> original, Random random) {
    List<int> axis() {
      final groups = [0, 1, 2]..shuffle(random);
      return [
        for (final group in groups)
          for (final offset in ([0, 1, 2]..shuffle(random)))
            group * 3 + offset,
      ];
    }

    final rows = axis(), cols = axis();
    final digits = [1, 2, 3, 4, 5, 6, 7, 8, 9]..shuffle(random);
    final transpose = random.nextBool();
    return List.generate(81, (i) {
      final row = rows[i ~/ 9], col = cols[i % 9];
      final value = original[transpose ? col * 9 + row : row * 9 + col];
      return value == 0 ? 0 : digits[value - 1];
    });
  }
}

SudokuHint? _advancedStep(List<Set<int>> options) {
  // X-Wing: exactly two matching candidate columns in two rows (or vice
  // versa). The other rows/columns cannot contain that candidate there.
  for (final transpose in [false, true]) {
    int index(int a, int b) => transpose ? b * 9 + a : a * 9 + b;
    for (var n = 1; n <= 9; n++) {
      final lines = List.generate(
        9,
        (a) => [
          for (var b = 0; b < 9; b++)
            if (options[index(a, b)].contains(n)) b,
        ],
      );
      for (var a = 0; a < 8; a++) {
        final covers = lines[a];
        if (covers.length != 2) continue;
        for (var b = a + 1; b < 9; b++) {
          if (lines[b].length != 2 ||
              lines[b][0] != covers[0] ||
              lines[b][1] != covers[1]) {
            continue;
          }
          final changes = <int, Set<int>>{
            for (var r = 0; r < 9; r++)
              if (r != a && r != b)
                for (final c in covers)
                  if (options[index(r, c)].contains(n)) index(r, c): {n},
          };
          if (changes.isNotEmpty) {
            return SudokuHint(
              technique: HintTechnique.xWing,
              cells: [for (final r in [a, b]) for (final c in covers) index(r, c)],
              value: n,
              explanationKey: 'hintXWing',
              eliminations: changes,
            );
          }
        }
      }
    }
  }

  // XY-Wing: pivot {x,y} sees wings {x,z} and {y,z}. One wing must be z;
  // any other cell that sees both wings can eliminate z.
  final bivalue = [
    for (var i = 0; i < 81; i++)
      if (options[i].length == 2) i,
  ];
  for (final pivot in bivalue) {
    final wings = bivalue
        .where((i) => i != pivot && SudokuEngine.arePeers(i, pivot))
        .toList();
    for (var a = 0; a < wings.length; a++) {
      final first = wings[a];
      for (var b = a + 1; b < wings.length; b++) {
        final second = wings[b];
        final x = options[pivot].intersection(options[first]);
        final y = options[pivot].intersection(options[second]);
        final z = options[first].intersection(options[second]);
        if (x.length != 1 ||
            y.length != 1 ||
            x.single == y.single ||
            z.length != 1 ||
            options[pivot].contains(z.single)) {
          continue;
        }
        final digit = z.single;
        final changes = <int, Set<int>>{
          for (var i = 0; i < 81; i++)
            if (i != pivot &&
                i != first &&
                i != second &&
                options[i].contains(digit) &&
                SudokuEngine.arePeers(i, first) &&
                SudokuEngine.arePeers(i, second))
              i: {digit},
        };
        if (changes.isNotEmpty) {
          return SudokuHint(
            technique: HintTechnique.xyWing,
            cells: [pivot, first, second],
            value: digit,
            explanationKey: 'hintXYWing',
            eliminations: changes,
          );
        }
      }
    }
  }
  return null;
}

// Offline-generated independent puzzles. All have one solution and meet
// the exact human-logic profile. They are checked again at selection time.
const _humanPuzzleBank = <Difficulty, List<String>>{
  Difficulty.easy: [
    '060007502034502900000910030052103060690700021040080009306020195410000083209300607',
    '405300872300710605000054010620170094070900086049836120050093060086007001000600750',
    '400070302018342569902500080200406093007093000090000801000709104100030625020005970',
    '000407000000106008001000402790050800058200397203708005079000034042079506086542019',
    '605400290009000843001300050000100082140035600006097100098601307217050008360082005',
    '320000905750300120104005830010053002000896300000001007800560749070100263400930508',
    '060803000300402100070061893081007020006000040004035780640350910009704638000906057',
    '009004807230000005600070310800207000060090478743010259008069023071402080306150700',
    '200905040300000705750301060680030007420000306039007028570840001846200000003750284',
    '031090070090730000765000030020001083003640007910382500350020041849000725170050096',
    '523000071804500090607304500348200000079680054060000023950470630006130009402090010',
    '009402853042003000015900724936040008408370015150020406091600580070001000080007100',
  ],
  Difficulty.medium: [
    '026000380005000674800000210970600000658310900003009000400076023500201008060040097',
    '009004780000060000004305006400003000000000163021000478000039851090452607703680042',
    '719040260300207900852196437091503000000010000400000000007800090000452870008709000',
    '001602030000000904004938020020309500040050672580020003010003006200000300460087050',
    '900700042003000800410089030290847000000102470040600090009006000100900360350021087',
    '300000190090002070761003008900300200020000360510620900000006814180050630630008000',
    '000000809052410703930006010000740680000000500004180907018270396209038000370000008',
    '000962450000030000095407300208003040004008635009100007006010903041059060000020004',
    '000710008000006200200800704004200379720090006396170805400000680180040007005007410',
    '600150003009600850083049061020080136038500000700301000800006400290800000040910080',
    '742108006801000900650234008000076081000300070006002000490010005210040060065809000',
    '450000000003600007072000690607230080580167320001000570769803000020706010000520060',
    '035961870090082050000000000907020310102409086304800900809046200200100000500200009',
    '409508710030010060100002000010006000260890530000327100600070480041085670500040020',
    '050400080008367009013900046029000008500806032030725690302000900160049000000603000',
    '000092604604000009002008050270800000540900800009200006021485307000070025000300918',
  ],
  Difficulty.hard: [
    '090003100301050060000000090060008010000240300100030480000079005076010000009405021',
    '002000009090230600075001000006003001957000008200800700008300500000976180000008004',
    '056804370000500891800709040300600000097020000020000700000000180000480006008900037',
    '008305000000007000000290010000920050049060008500070060700000109600700003403002605',
    '000090104000080900100004060005000400000400006007010530300001002024500070801026040',
    '090520003064000500021300070600702900075800000000030680000000050200000300038000120',
    '000130600410090003000042170700905000000200009028004000064700038003000000280060000',
    '000278094725000806000000000900741302070009000000020080100007005047090000500060900',
    '002700060500204000400068000750000006843000070000000010200083051085000030300010002',
    '000004008200510000037602005400950080080140000501000040904800073000000024006403000',
    '800000106000500090000200007000105002102000070040070000703056200400320080028041030',
    '000065000000130000607400800723006090090200050060094700040700980002903000005008003',
    '003080052000300400600204001001000940040000000500000236005002064000010000084967000',
    '001900000000002965000060700016240800030018000084076000000021000042690007000700300',
    '000000045000200309800000020030500180102840000500007090000008913006901400300000600',
    '000700000062508030089006005010800200000600000825003700294000600000000100006280050',
    '000500300900001080000020046009670450400209003076000000007006100001050030600030900',
    '801000096409000000020008000000020710000000009100457080040005860070001034610004920',
    '032896050000500082100300600800050000000704190000030200000080906900000010301009007',
    '000021600060580200500000000000730005090005002000800730050007010004006800900010526',
  ],
  Difficulty.expert: [
    '008025000000000240400083700000000890000200670040007010300900160007012000601000000',
    '400900586000010007000000020090003000000600070250700004500020000840030002100086400',
    '000000052680300004000000836060290407007010000004000000000420573501000000400008001',
    '000000000059007020307000800003058007000190300040000500002010064708005000006009050',
    '000001004304708000620000000000020000800079005000006407000002009096000051002100706',
    '000000108050706490300000070530060000100340000060058000000001940080000060910002500',
    '000000200900030045502000760100305400700080000005000609300200007078000000000900500',
    '003080006090700000700001000008004090634000010020856070810070005000000900000908007',
    '004001000900504000700890050040000200070340008013200000405070039030000000000002006',
    '000000000300000540120006007001204050087100020000095070000010060000000032060080791',
    '000000000004060082005800006000027009400600000160500300008000960006003005900000074',
    '300000070800056000009002506000000002650308097000070005103094000000000000580000100',
    '401007030000035140500800000000906500000053002000002080008000901000000020905060003',
    '104005000065400078000001000030082050070000002002060009800000903000000004200500010',
    '000002000008905130060003400080300000703000040005004200004009870002050390070200000',
    '001400000900071020600098001000000750200080400030000016090605000000010000003820970',
    '304100850820600070100400300000000100000520030430010090040000000900006000005090010',
    '002070300005000000970020000009600000006010007700800002097000020503040000060003519',
    '200000700010000000087500029070001000000358600000000901304000008100874000000900050',
    '830006200060080001000701000520109008098000050000820010000000000004063700000907006',
  ],
};
