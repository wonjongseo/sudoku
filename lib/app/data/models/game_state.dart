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
  }) : notes = notes.map((e) => [...e]).toList(),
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

  Map<String, Object?> toJson() => {
    'puzzle': puzzle,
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
