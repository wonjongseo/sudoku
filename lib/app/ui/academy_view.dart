import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../core/enums/difficulty.dart';
import '../features/native_surfaces.dart';
import '../sudoku/engine/sudoku_engine.dart';

String surfaceLabel(BuildContext context, String en, String ko, String ja) =>
    switch (Localizations.localeOf(context).languageCode) {
      'ko' => ko,
      'ja' => ja,
      _ => en,
    };

class AcademyView extends StatefulWidget {
  const AcademyView({super.key});

  @override
  State<AcademyView> createState() => _AcademyViewState();
}

class _AcademyViewState extends State<AcademyView> {
  Difficulty difficulty = Difficulty.easy;
  late List<int> board;
  late List<List<int>> excluded;
  SudokuHint? step;
  int count = 0;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    // Use the real engine's validated offline puzzle bank.
    board = SudokuDifficultyGenerator.generate(
      seed: 17, difficulty: difficulty, freshAttempts: 0,
    );
    excluded = List.generate(81, (_) => <int>[]);
    count = 0;
    step = SudokuEngine.findHint(board, excluded: excluded);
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
      step = SudokuEngine.findHint(board, excluded: excluded);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hint = step;
    final message = hint == null
        ? (board.contains(0)
          ? surfaceLabel(context, 'No further logical step.', '추가 논리 단계 없음', '次の論理ステップなし')
          : surfaceLabel(context, 'Solved! Great work.', '완성! 잘했어요.', '完成！'))
        : hint.explanationKey.tr;
    return Scaffold(
      appBar: AppBar(title: Text(surfaceLabel(context, 'Sudoku Academy', '스도쿠 학습', '数独アカデミー'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(surfaceLabel(context,
              'Follow actual solving techniques one step at a time. This practice never counts toward your game records.',
              '실제 풀이 기법을 한 단계씩 배워 보세요. 연습은 게임 기록에 반영되지 않습니다.',
              '解法を一手ずつ学びましょう。練習は対局記録に含まれません。')),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final d in Difficulty.values)
                ChoiceChip(label: Text(d.translationKey.tr), selected: difficulty == d,
                  onSelected: (_) => setState(() { difficulty = d; _reset(); })),
            ]),
            const SizedBox(height: 12),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 9),
                    itemCount: 81,
                    itemBuilder: (context, i) => Container(
                      decoration: BoxDecoration(
                        color: hint?.eliminations.containsKey(i) == true
                            ? scheme.errorContainer
                            : hint?.cells.contains(i) == true ? scheme.primaryContainer : scheme.surface,
                        border: Border(
                          top: BorderSide(color: scheme.outline, width: i ~/ 9 % 3 == 0 ? 1.5 : .35),
                          left: BorderSide(color: scheme.outline, width: i % 3 == 0 ? 1.5 : .35),
                          right: BorderSide(color: scheme.outline, width: i % 9 == 8 ? 1.5 : 0),
                          bottom: BorderSide(color: scheme.outline, width: i ~/ 9 == 8 ? 1.5 : 0),
                        ),
                      ),
                      child: Center(child: Text(board[i] == 0
                          ? (hint?.eliminations[i]?.join(',') ?? '')
                          : '${board[i]}', style: TextStyle(fontSize: board[i] == 0 ? 10 : 19, fontWeight: FontWeight.w600))),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text('${surfaceLabel(context, 'Step', '단계', '手順')} ${count + 1}', style: Theme.of(context).textTheme.titleLarge),
            Text(message),
            if (hint != null && hint.isPlacement)
              Text('R${hint.cells.single ~/ 9 + 1} C${hint.cells.single % 9 + 1} → ${hint.value}'),
            if (hint != null && !hint.isPlacement)
              Text(hint.eliminations.entries.map((e) => 'R${e.key ~/ 9 + 1} C${e.key % 9 + 1}: −${e.value.join(',')}').join(' · ')),
            const SizedBox(height: 12),
            FilledButton(onPressed: hint == null ? null : _advance,
              child: Text(surfaceLabel(context, 'Apply logical step', '논리 단계 적용', '一手進む'))),
            TextButton(onPressed: () => setState(_reset),
              child: Text(surfaceLabel(context, 'Restart lesson', '다시 학습', '最初から'))),
          ],
        ),
      ),
    );
  }
}

class MicroQuizView extends StatefulWidget {
  const MicroQuizView({super.key, required this.quiz, required this.solved, required this.onSolved});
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
      appBar: AppBar(title: Text(surfaceLabel(context, 'Daily mini puzzle', '오늘의 한 칸 퀴즈', '今日のミニ数独'))),
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('${widget.quiz.day} · UTC'),
          Text(surfaceLabel(context,
            'Fill the blank. Each row, column and 2×2 box contains 1–4.',
            '빈칸을 채우세요. 가로, 세로, 2×2 구역에 1~4가 한 번씩 들어갑니다.',
            '空欄を埋めましょう。行・列・2×2ブロックに1〜4が一つずつ入ります。')),
          const SizedBox(height: 16),
          Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: AspectRatio(aspectRatio: 1, child: GridView.count(
              physics: const NeverScrollableScrollPhysics(), crossAxisCount: 4,
              children: [
                for (var i = 0; i < 16; i++)
                  Container(
                    decoration: BoxDecoration(
                      color: widget.quiz.board[i] == 0 ? scheme.primaryContainer : scheme.surface,
                      border: Border.all(color: scheme.outline, width: .7),
                    ),
                    child: Center(child: Text(
                      widget.quiz.board[i] == 0 ? (success ? '${widget.quiz.answer}' : '?') : '${widget.quiz.board[i]}',
                      style: Theme.of(context).textTheme.headlineMedium)),
                  ),
              ],
            )),
          )),
          const SizedBox(height: 16),
          Row(children: [
            for (var n = 1; n <= 4; n++)
              Expanded(child: Padding(
                padding: const EdgeInsets.all(4),
                child: FilledButton(
                  onPressed: success ? null : () {
                    setState(() => guess = n);
                    if (n == widget.quiz.answer) widget.onSolved();
                  },
                  child: Text('$n'),
                ),
              )),
          ]),
          if (success) Text(surfaceLabel(context, 'Already solved today!', '오늘 퀴즈 완료!', '今日はクリア済み！')),
          if (guess != null && !success)
            Text(surfaceLabel(context, 'Try again. Check the missing number in the row.', '다시 도전! 가로줄에서 빠진 숫자를 확인하세요.', 'もう一度！行の足りない数字を確認しましょう。'), style: TextStyle(color: scheme.error)),
        ],
      )),
    );
  }
}
