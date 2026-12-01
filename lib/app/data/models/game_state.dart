import '../../core/enums/difficulty.dart';

class GameState {
  GameState({
    required List<int> puzzle,
    required List<int> solution,
    required List<int> board,
    required List<List<int>> notes,
    required this.difficulty,
    required this.mistakes,
    required this.hints,
    required this.elapsedSeconds,
    required this.logicScore,
    required List<Map<String, Object?>> undoStack,
    required List<Map<String, Object?>> redoStack,
    required this.actionHistory,
    required this.status,
    required this.startedAt,
    this.dailyDate,
    this.origin,
    this.selected = 40,
    this.noteMode = false,
    this.bonusHints = 0,
    this.paused = false,
    this.practiceMode,
    List<List<int>>? excluded,
  }) : excluded =
           excluded?.map((e) => [...e]).toList() ??
           List.generate(81, (_) => <int>[]),
       notes = notes.map((e) => [...e]).toList(),
       puzzle = [...puzzle],
       solution = [...solution],
       board = [...board],
       undoStack = undoStack.map(_cloneSnapshot).toList(),
       redoStack = redoStack.map(_cloneSnapshot).toList();

  List<int> puzzle, solution, board;
  List<List<int>> notes;
  Difficulty difficulty;
  int mistakes, hints, elapsedSeconds, logicScore;
  List<Map<String, Object?>> undoStack, redoStack;
  List<Map<String, Object?>> actionHistory;
  String status;
  DateTime startedAt;
  String? dailyDate;
  // Null for older records where import/practice provenance was unavailable.
  String? origin;
  int selected, bonusHints;
  bool noteMode, paused;
  // Null only for games saved by older versions. Resolve from legacy settings.
  bool? practiceMode;

  int get hintLimit => 2 + bonusHints;
  bool get canRevealHint => hints < hintLimit;
  bool get mistakeLimitReached => practiceMode != true && mistakes >= 3;

  void grantRewardHint() => bonusHints++;
  bool consumeHint() {
    if (!canRevealHint) return false;
    hints++;
    return true;
  }

  void recordMistake() => mistakes++;
  void recordAction(Map<String, Object?> action) {
    actionHistory.add(action);
    if (actionHistory.length > 500) actionHistory.removeAt(0);
  }

  /// Board snapshots never refund used hints, mistakes, ad credits or time.
  Map<String, Object?> captureBoard({required bool autoNotes}) => {
    'board': [...board],
    'excluded': excluded.map((n) => [...n]).toList(),
    'notes': notes.map((n) => [...n]).toList(),
    'selected': selected,
    'noteMode': noteMode,
    'autoNotes': autoNotes,
  };

  bool restoreBoard(Map<String, Object?> snapshot, {required bool autoNotes}) {
    final nextBoard = List<int>.from(snapshot['board'] as List);
    final nextNotes = (snapshot['notes'] as List)
        .map((n) => List<int>.from(n as List))
        .toList();
    final nextExcluded =
        (snapshot['excluded'] as List? ?? List.generate(81, (_) => <int>[]))
            .map((n) => List<int>.from(n as List))
            .toList();
    if (nextBoard.length != 81 ||
        nextNotes.length != 81 ||
        nextExcluded.length != 81 ||
        nextBoard.any((n) => n < 0 || n > 9) ||
        nextNotes.any((row) => row.any((n) => n < 1 || n > 9)) ||
        nextExcluded.any((row) => row.any((n) => n < 1 || n > 9)) ||
        List.generate(
          81,
          (i) => i,
        ).any((i) => puzzle[i] != 0 && nextBoard[i] != puzzle[i])) {
      throw const FormatException('Invalid snapshot');
    }
    board = nextBoard;
    excluded = nextExcluded;
    notes = nextNotes;
    selected = (snapshot['selected'] as int? ?? selected).clamp(0, 80);
    noteMode = snapshot['noteMode'] as bool? ?? noteMode;
    return snapshot['autoNotes'] as bool? ?? autoNotes;
  }

  List<List<int>> excluded;

  Map<String, Object?> toJson() => {
    'puzzle': puzzle,
    'dailyDate': dailyDate,
    'selected': selected,
    'noteMode': noteMode,
    'bonusHints': bonusHints,
    'paused': paused,
    'practiceMode': practiceMode,
    'origin': origin,
    'excluded': excluded,
    'solution': solution,
    'board': board,
    'notes': notes,
    'difficulty': difficulty.name,
    'mistakes': mistakes,
    'hints': hints,
    'elapsedSeconds': elapsedSeconds,
    'logicScore': logicScore,
    'undoStack': undoStack,
    'redoStack': redoStack,
    'actionHistory': actionHistory,
    'status': status,
    'startedAt': startedAt.toIso8601String(),
  };

  factory GameState.fromJson(Map<String, dynamic> json) => GameState(
    dailyDate: json['dailyDate'] as String?,
    selected: (json['selected'] as int? ?? 40).clamp(0, 80),
    noteMode: json['noteMode'] as bool? ?? false,
    bonusHints: (json['bonusHints'] as int? ?? 0).clamp(0, 1 << 30),
    paused: json['paused'] as bool? ?? false,
    practiceMode: json['practiceMode'] as bool?,
    origin: json['origin'] as String?,
    excluded: (json['excluded'] as List?)
        ?.map((e) => List<int>.from(e as List))
        .toList(),
    puzzle: List<int>.from(json['puzzle']),
    solution: List<int>.from(json['solution']),
    board: List<int>.from(json['board']),
    notes: (json['notes'] as List).map((e) => List<int>.from(e)).toList(),
    difficulty: Difficulty.values.byName(json['difficulty']),
    mistakes: json['mistakes'],
    hints: json['hints'],
    elapsedSeconds: json['elapsedSeconds'],
    logicScore: json['logicScore'] as int? ?? 0,
    undoStack: (json['undoStack'] as List? ?? [])
        .map((e) => _cloneSnapshot(Map<String, Object?>.from(e as Map)))
        .toList(),
    redoStack: (json['redoStack'] as List? ?? [])
        .map((e) => _cloneSnapshot(Map<String, Object?>.from(e as Map)))
        .toList(),
    actionHistory: (json['actionHistory'] as List? ?? [])
        .map((e) => Map<String, Object?>.from(e as Map))
        .toList(),
    status: json['status'],
    startedAt: DateTime.parse(json['startedAt']),
  );

  static Map<String, Object?> _cloneSnapshot(Map<String, Object?> value) => {
    ...value,
    'excluded':
        (value['excluded'] as List? ?? List.generate(81, (_) => <int>[]))
            .map((e) => List<int>.from(e as List))
            .toList(),
    'board': List<int>.from(value['board'] as List? ?? const []),
    'notes': (value['notes'] as List? ?? const [])
        .map((e) => List<int>.from(e as List))
        .toList(),
    'mistakes': value['mistakes'] as int? ?? 0,
    'hints': value['hints'] as int? ?? 0,
    'selected': value['selected'] as int? ?? 0,
    'noteMode': value['noteMode'] as bool? ?? false,
    'actionHistory': (value['actionHistory'] as List? ?? const [])
        .map((entry) => Map<String, Object?>.from(entry as Map))
        .toList(),
  };
}
