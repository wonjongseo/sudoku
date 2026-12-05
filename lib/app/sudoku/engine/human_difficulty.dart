part of 'sudoku_engine.dart';

/// A trace of actual placements and candidate removals, never backtracking.
class HumanSolveReport {
  HumanSolveReport({
    required this.solved,
    required this.clues,
    required Map<HintTechnique, int> steps,
    this.firstLogicStallRemaining = 0,
    this.firstAdvancedStallRemaining = 0,
    this.logicRounds = 0,
    this.advancedRounds = 0,
  }) : steps = Map.unmodifiable(steps);

  final bool solved;
  final int clues;
  final Map<HintTechnique, int> steps;

  // Number of empty cells when singles-only / basic logic first stalls.
  final int firstLogicStallRemaining;
  final int firstAdvancedStallRemaining;

  // Count distinct candidate-elimination runs that unlock a placement.
  // Consecutive eliminations in one stalled position count as one round.
  final int logicRounds;
  final int advancedRounds;

  int count(HintTechnique technique) => steps[technique] ?? 0;
  int get pairSteps =>
      count(HintTechnique.nakedPair) + count(HintTechnique.hiddenPair);
  int get basicEliminations =>
      count(HintTechnique.lockedCandidates) + pairSteps;
  int get advancedSteps =>
      count(HintTechnique.xWing) + count(HintTechnique.xyWing);

  /// An isolated elimination near the end does not make a puzzle hard.
  /// Higher tiers need early and repeated genuine logical bottlenecks.
  /// Unclassified puzzles are rejected instead of silently relabelled.
  Difficulty? get difficulty {
    if (!solved || clues == 81) return null;
    if (advancedSteps >= 3 &&
        advancedRounds >= 2 &&
        firstLogicStallRemaining >= 30 &&
        firstAdvancedStallRemaining >= 24) {
      return Difficulty.expert;
    }
    if (advancedSteps >= 1 &&
        firstLogicStallRemaining >= 26 &&
        firstAdvancedStallRemaining >= 20 &&
        logicRounds >= 2 &&
        basicEliminations + advancedSteps >= 3) {
      return Difficulty.hard;
    }
    if (basicEliminations == 0 && advancedSteps == 0) {
      return count(HintTechnique.hiddenSingle) > 0
          ? Difficulty.medium
          : Difficulty.easy;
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
              HintTechnique.swordfish => 50,
            }),
  );
}

/// Human-style rating and generation for new, regular games.
/// The legacy generator remains intact for cross-version UTC daily puzzles.
class SudokuDifficultyGenerator {
  static (int, int) clueRange(Difficulty difficulty) => switch (difficulty) {
    Difficulty.easy => (40, 42),
    Difficulty.medium => (34, 36),
    Difficulty.hard => (25, 29),
    Difficulty.expert => (23, 27),
  };

  static HumanSolveReport analyze(List<int> puzzle) {
    final clues = puzzle.where((v) => v != 0).length;
    final steps = <HintTechnique, int>{};
    if (!SudokuEngine.isValidPartial(puzzle)) {
      return HumanSolveReport(solved: false, clues: clues, steps: steps);
    }
    final board = [...puzzle];
    final options = SudokuEngine.candidateGrid(board);
    var remaining = 81 - clues;
    var firstLogicStallRemaining = 0;
    var firstAdvancedStallRemaining = 0;
    var logicRounds = 0;
    var advancedRounds = 0;
    var inLogicRound = false;
    var inAdvancedRound = false;
    // The solver always tries all supported simpler methods first.
    // A removal therefore means singles are exhausted; an advanced
    // removal means singles + locked candidates + pairs are exhausted.
    // Count separate stalls only once a new placement becomes possible.
    for (var i = 0; i < 810 && remaining > 0; i++) {
      final hint = SudokuEngine._findStep(board, options, advanced: true);
      if (hint == null) break;
      steps.update(hint.technique, (n) => n + 1, ifAbsent: () => 1);
      if (hint.isPlacement) {
        if (inLogicRound) logicRounds++;
        if (inAdvancedRound) advancedRounds++;
        inLogicRound = false;
        inAdvancedRound = false;
        remaining--;
      } else {
        if (firstLogicStallRemaining == 0) {
          firstLogicStallRemaining = remaining;
        }
        inLogicRound = true;
        if (hint.technique == HintTechnique.xWing ||
            hint.technique == HintTechnique.xyWing) {
          if (firstAdvancedStallRemaining == 0) {
            firstAdvancedStallRemaining = remaining;
          }
          inAdvancedRound = true;
        }
      }
      SudokuEngine.applyStep(board, options, hint);
    }
    return HumanSolveReport(
      solved: SudokuEngine.isComplete(board),
      clues: clues,
      steps: steps,
      firstLogicStallRemaining: firstLogicStallRemaining,
      firstAdvancedStallRemaining: firstAdvancedStallRemaining,
      logicRounds: logicRounds,
      advancedRounds: advancedRounds,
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
      // Try several symmetries before using the original. All versions
      // are re-rated, since scan order can change the logical trace.
      for (var variantAttempt = 0; variantAttempt < 4; variantAttempt++) {
        final variant = _permute(original, random);
        if (matches(variant, difficulty)) return variant;
      }
      if (matches(original, difficulty)) return original;
    }
    throw StateError('No verified puzzle matches the requested difficulty');
  }

  static List<int> _permute(List<int> original, Random random) {
    List<int> axis() {
      final groups = [0, 1, 2]..shuffle(random);
      return [
        for (final group in groups)
          for (final offset in ([0, 1, 2]..shuffle(random))) group * 3 + offset,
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
              cells: [
                for (final r in [a, b])
                  for (final c in covers) index(r, c),
              ],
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
    '000400800000092004050080006090004200081030060300000010600100540000060003000709000',
    '800000510000000209060050070052091080000503900003000045104908300900030000000700004',
    '000000000027965000904001600000020800008600090630000100000010006046283001000500200',
    '090700000008003090000009570050002000006000000910600740670090030100005000000307008',
    '000590007090007000600480010740100008500300000910000500020000690000020080804050100',
    '000900001207048000800500400000000074004000810002890600080205000650007000700009150',
    '900001000040900308083050000300600000060000704004000090000047000075100009000090102',
    '002800000000020074000006030080000001003008706070009800368901000017203060025400000',
    '000006902000030004020700006800690000000100000607058000050970060002300010406001000',
    '095200004070005000210600800804750100000006480000030070006004007000500900047000000',
    '000003870060089200050000003000900582000007000030250000080000000400000029900360018',
    '400030000861020003020005001085000719000209050100000300000000000000690004090503000',
    '083040000000008000040017850000064010000000500001900703470000130030600480020030000',
    '000070581760000002020450703000005000000080406090040850009000200084000070000000394',
    '060000908803009204000305700090030625600002000000910000000570300020000040007020590',
    '517080000030009000090040500000700400000030980000054670060000700800400000009210040',
    '000010580010300400000006020030200800805070203700000040000800000200600098003004000',
    '020050901006020003004080000000008004900046300000910600009000500071490020065002030',
    '000000010007000300125300080004060001050091000903700020000630405048000000060000030',
    '100000000008050007037980104900503000004000900200400805000065000300000402001000600',
    '006000080509001000080709000400000000000090815908506020123904050000300090007800003',
    '000502106905000000000037200074300000002670500600000071090004030080710060200800000',
    '010000000000000148305000006000980010140007280000000000086010053002059000900070002',
    '000400280000810900200090406006003000070000048950000000690000802000020307500009000',
    '082300000040700008900008400007900010020000506490600003000437000300020005000006000',
    '000300709300007260000002043005000000200403005000958630000200910000040080641800000',
    '236000000000000000008000370000000000583270009601083200100306705000800094000905032',
    '048607003000420580201000000100380040000704100030090000860005009000000000004900006',
  ],
  Difficulty.expert: [
    '006007201000050090070300000800001006000000013000200700200005900059070000000100080',
    '010000400007004090000000058065020070000000009200001000000015840040980501500006030',
    '080070000256000400001000205400035000000740001008020090000000010000100908000000670',
    '070600309000301000620000040007000000300800060100060000009103004000050030004976250',
    '530060007007008000680020000200000060003580000060902180000010400400000010020840700',
    '005000300320000490000090000408000000000400100100603500806070050040000010910800200',
    '060750000501300070000014035000140300035000000000000801000009000400670000089000260',
    '030040260000000700000070503750690100100002400008701000876050004000000000010000605',
    '000060040609000300020000700480506200010230056000014070070600500000007000201080000',
    '890100007000920001001400300000096000700200090050000702649000000070000000200000503',
    '104705000030800000050026001400080039000007020000600708020160000000500060900000100',
    '105209080300000400009006023000000630080320007090700800000000360704005008000100000',
    '000000000900003760640002019500070000080650070000000400002500000890030500700090080',
    '040002500050300000180700003000030000405800600070560940008000000500900080791000200',
    '900010000070080900008000610693740500000000030002006000320500009000009001040070800',
    '500020804120000750000041000000260008000090000801004030070800002000935000003000080',
    '000001076006040020097603005050009047402000900800000000000200053700010002000700800',
    '200004091730901000000060304108003000003400060600000000021000007000000530060802000',
    '000603970000007001200000000106502000040080002300100050600800200020000410008000000',
    '000000030009600010406800090013025800800000000000300020600058102000007000020040300',
    '400030000090020030000000705039000000010800300000040091060280500001005070050009600',
    '509000000000600003007103009000040010080000097700090600904070000300004080018000400',
    '007000010900518004010760000008020100006050230000003000800004000000000096002030080',
    '947000000008060000060000500030000000074900020000000695200603780000210006000009050',
    '020000030000000008803060000670002905000004000500700002060040010000008000940520007',
    '000000050000000001360590800200040680000070000008000502809460020400000008000008065',
    '079040000000700030051008000006000009080060204000204300000007820030000067008150000',
    '000005304000000000057001060003010007005800043600009002900208100008100000000040030',
    '025083040079005000400069507080000720002040019000000000000002308060000050000500090',
    '000100040508060000020009003091080030700904000000000000000206590280000360000037104',
  ],
};
