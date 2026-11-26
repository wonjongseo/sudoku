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
    this.selected = 40,
    this.noteMode = false,
    this.bonusHints = 0,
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
  int selected, bonusHints;
  bool noteMode;
  List<List<int>> excluded;

  Map<String, Object?> toJson() => {
    'puzzle': puzzle,
    'dailyDate': dailyDate,
    'selected': selected,
    'noteMode': noteMode,
    'bonusHints': bonusHints,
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
    bonusHints: json['bonusHints'] as int? ?? 0,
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
