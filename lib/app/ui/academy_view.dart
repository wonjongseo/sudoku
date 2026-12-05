import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import '../core/enums/difficulty.dart';
import '../features/native_surfaces.dart';
import '../sudoku/engine/sudoku_engine.dart';

(Difficulty, List<int>, List<List<int>>, int)? _lessonExample(
  HintTechnique wanted,
) {
  for (final level in Difficulty.values) {
    for (var seed = 0; seed < 20; seed++) {
      final board = SudokuDifficultyGenerator.generate(
        seed: seed,
        difficulty: level,
        freshAttempts: 0,
      );
      final removed = List.generate(81, (_) => <int>[]);
      for (var i = 0; i < 810; i++) {
        if (wanted == HintTechnique.swordfish &&
            SudokuEngine.findSwordfish(
                  SudokuEngine.candidateGrid(board, removed),
                ) !=
                null) {
          return (level, board, removed, i);
        }
        final hint = SudokuEngine.findExtendedHint(board, excluded: removed);
        if (hint == null) break;
        if (hint.technique == wanted) return (level, board, removed, i);
        if (hint.isPlacement) {
          board[hint.cells.single] = hint.value;
        } else {
          for (final e in hint.eliminations.entries) {
            removed[e.key].addAll(e.value);
          }
        }
      }
    }
  }
  return null;
}

class AcademyView extends StatefulWidget {
  const AcademyView({super.key, this.initialDifficulty = Difficulty.easy});
  final Difficulty initialDifficulty;

  @override
  State<AcademyView> createState() => _AcademyViewState();
}

class _AcademyViewState extends State<AcademyView> {
  Difficulty difficulty = Difficulty.easy;
  late List<int> board;
  late List<List<int>> excluded;
  SudokuHint? step;
  int count = 0;
  HintTechnique? target;
  bool notFound = false;
  int? attemptedDigit;

  @override
  void initState() {
    super.initState();
    difficulty = widget.initialDifficulty;
    _reset();
  }

  void _reset() {
    // Use the real engine's validated offline puzzle bank.
    board = SudokuDifficultyGenerator.generate(
      seed: 17,
      difficulty: difficulty,
      freshAttempts: 0,
    );
    excluded = List.generate(81, (_) => <int>[]);
    count = 0;
    attemptedDigit = null;
    step = SudokuEngine.findExtendedHint(board, excluded: excluded);
  }

  bool searching = false;

  Future<void> _findExample() async {
    final wanted = target;
    if (wanted == null || searching) return;
    setState(() {
      searching = true;
      notFound = false;
    });
    try {
      final result = await compute(_lessonExample, wanted);
      if (!mounted) return;
      setState(() {
        if (result == null) {
          notFound = true;
        } else {
          difficulty = result.$1;
          board = result.$2;
          excluded = result.$3;
          count = result.$4;
          step = wanted == HintTechnique.swordfish
              ? SudokuEngine.findSwordfish(
                  SudokuEngine.candidateGrid(board, excluded),
                )
              : SudokuEngine.findExtendedHint(board, excluded: excluded);
        }
      });
    } catch (_) {
      if (mounted) setState(() => notFound = true);
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  void _advance() {
    final hint = step;
    if (hint == null) return;
    setState(() {
      if (hint.isPlacement) {
        board[hint.cells.single] = hint.value;
      } else {
        for (final entry in hint.eliminations.entries) {
          excluded[entry.key].addAll(entry.value);
        }
      }
      count++;
      attemptedDigit = null;
      step = SudokuEngine.findExtendedHint(board, excluded: excluded);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hint = step;
    final message = hint == null
        ? (board.contains(0) ? 'surface_no_step'.tr : 'surface_solved'.tr)
        : hint.explanationKey.tr;
    return Scaffold(
      appBar: AppBar(title: Text('surface_academy_title'.tr)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('surface_academy_intro'.tr),
            Text(
              '${'surface_recommend'.tr}: ${widget.initialDifficulty.translationKey.tr}',
            ),
            DropdownButtonFormField<HintTechnique>(
              decoration: InputDecoration(labelText: 'surface_technique'.tr),
              items: [
                for (final technique in HintTechnique.values)
                  DropdownMenuItem(
                    value: technique,
                    child: Text(technique.name),
                  ),
              ],
              onChanged: searching
                  ? null
                  : (v) => setState(() {
                      target = v;
                      notFound = false;
                    }),
            ),
            if (searching) const LinearProgressIndicator(),
            TextButton(
              onPressed: target == null || searching ? null : _findExample,
              child: Text('surface_find_example'.tr),
            ),
            if (notFound) Text('surface_no_example'.tr),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final d in Difficulty.values)
                  ChoiceChip(
                    label: Text(d.translationKey.tr),
                    selected: difficulty == d,
                    onSelected: searching
                        ? null
                        : (_) => setState(() {
                            difficulty = d;
                            _reset();
                          }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 9,
                        ),
                    itemCount: 81,
                    itemBuilder: (context, i) => Container(
                      decoration: BoxDecoration(
                        color: hint?.eliminations.containsKey(i) == true
                            ? scheme.errorContainer
                            : hint?.cells.contains(i) == true
                            ? scheme.primaryContainer
                            : scheme.surface,
                        border: Border(
                          top: BorderSide(
                            color: scheme.outline,
                            width: i ~/ 9 % 3 == 0 ? 1.5 : .35,
                          ),
                          left: BorderSide(
                            color: scheme.outline,
                            width: i % 3 == 0 ? 1.5 : .35,
                          ),
                          right: BorderSide(
                            color: scheme.outline,
                            width: i % 9 == 8 ? 1.5 : 0,
                          ),
                          bottom: BorderSide(
                            color: scheme.outline,
                            width: i ~/ 9 == 8 ? 1.5 : 0,
                          ),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          board[i] == 0
                              ? (hint?.eliminations[i]?.join(',') ?? '')
                              : '${board[i]}',
                          style: TextStyle(
                            fontSize: board[i] == 0 ? 10 : 19,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${'surface_step'.tr} ${count + 1}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(message),
            if (hint != null && hint.isPlacement)
              Text(
                'R${hint.cells.single ~/ 9 + 1} C${hint.cells.single % 9 + 1}',
              ),
            if (hint != null && !hint.isPlacement)
              Text(
                hint.eliminations.entries
                    .map(
                      (e) =>
                          'R${e.key ~/ 9 + 1} C${e.key % 9 + 1}: −${e.value.join(',')}',
                    )
                    .join(' · '),
              ),
            const SizedBox(height: 12),
            if (hint != null && hint.isPlacement) ...[
              Text('surface_try_digit'.tr),
              Wrap(
                spacing: 4,
                children: [
                  for (var n = 1; n <= 9; n++)
                    OutlinedButton(
                      onPressed: searching
                          ? null
                          : () {
                              if (n == hint.value) {
                                _advance();
                              } else {
                                setState(() => attemptedDigit = n);
                              }
                            },
                      child: Text('$n'),
                    ),
                ],
              ),
              if (attemptedDigit != null)
                Text(
                  'surface_mini_wrong'.tr,
                  style: TextStyle(color: scheme.error),
                ),
            ],
            FilledButton(
              onPressed: hint == null || searching ? null : _advance,
              child: Text('surface_apply_step'.tr),
            ),
            TextButton(
              onPressed: () => setState(_reset),
              child: Text('surface_restart_lesson'.tr),
            ),
          ],
        ),
      ),
    );
  }
}

class MicroQuizView extends StatefulWidget {
  const MicroQuizView({
    super.key,
    required this.quiz,
    required this.solved,
    required this.onSolved,
  });
  final MicroPuzzle quiz;
  final bool solved;
  final VoidCallback onSolved;
  @override
  State<MicroQuizView> createState() => _MicroQuizViewState();
}

class _MicroQuizViewState extends State<MicroQuizView> {
  int? guess;
  bool get success => widget.solved || guess == widget.quiz.answer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('surface_mini_title'.tr)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('${widget.quiz.day} · UTC'),
            Text('surface_mini_intro'.tr),
            const SizedBox(height: 16),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GridView.count(
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 4,
                    children: [
                      for (var i = 0; i < 16; i++)
                        Container(
                          decoration: BoxDecoration(
                            color: widget.quiz.board[i] == 0
                                ? scheme.primaryContainer
                                : scheme.surface,
                            border: Border.all(
                              color: scheme.outline,
                              width: .7,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              widget.quiz.board[i] == 0
                                  ? (success ? '${widget.quiz.answer}' : '?')
                                  : '${widget.quiz.board[i]}',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (var n = 1; n <= 4; n++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: FilledButton(
                        onPressed: success
                            ? null
                            : () {
                                setState(() => guess = n);
                                if (n == widget.quiz.answer) widget.onSolved();
                              },
                        child: Text('$n'),
                      ),
                    ),
                  ),
              ],
            ),
            if (success) Text('surface_mini_done'.tr),
            if (guess != null && !success)
              Text(
                'surface_mini_wrong'.tr,
                style: TextStyle(color: scheme.error),
              ),
          ],
        ),
      ),
    );
  }
}
