import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../features/mini_sudoku.dart';

class SudokuGuideView extends StatelessWidget {
  const SudokuGuideView({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('surface_guide'.tr)),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(24), children: [
      for (final step in [
        (Icons.grid_on, 'surface_guide_rules'),
        (Icons.touch_app, 'surface_guide_input'),
        (Icons.lightbulb_outline, 'surface_guide_limits'),
      ])
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 350),
          builder: (context, value, child) => Opacity(opacity: value, child: Transform.translate(offset: Offset(0, (1 - value) * 8), child: child)),
          child: Card(child: Padding(padding: const EdgeInsets.all(20), child: Row(
          children: [
            Icon(step.$1, size: 36),
            const SizedBox(width: 16),
            Expanded(child: Text(step.$2.tr)),
          ],
        )))),
      const SizedBox(height: 20),
      FilledButton(onPressed: () => Navigator.pop(context, true),
        child: Text('surface_guide_practice'.tr)),
      TextButton(onPressed: () => Navigator.pop(context, false),
        child: Text('close'.tr)),
    ])),
  );
}

class VariantPracticeView extends StatefulWidget {
  const VariantPracticeView({super.key});
  @override
  State<VariantPracticeView> createState() => _VariantPracticeViewState();
}

class _VariantPracticeViewState extends State<VariantPracticeView> {
  late MiniSudoku game;
  late List<int> board;
  int selected = 0;
  bool get won => List.generate(board.length, (i) => board[i] == game.solution[i]).every((v) => v);
  @override
  void initState() { super.initState(); _reset(4); }

  void _reset(int size) {
    game = MiniSudoku.generate(size, DateTime.now().microsecondsSinceEpoch);
    board = [...game.puzzle];
    selected = board.indexOf(0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('surface_variant'.tr)),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, children: [
          for (final n in [4, 6, 9])
            ChoiceChip(label: Text(n == 9 ? '9 × 9 X' : '$n × $n'), selected: game.size == n,
              onSelected: (_) => setState(() => _reset(n))),
        ]),
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
          child: AspectRatio(aspectRatio: 1, child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: game.size),
            itemCount: board.length,
            itemBuilder: (ctx, i) {
              final wrong = board[i] != 0 && board[i] != game.solution[i];
              final diagonal = game.diagonal && (i ~/ 9 == i % 9 || i ~/ 9 + i % 9 == 8);
              return InkWell(onTap: won ? null : () => setState(() => selected = i),
                child: Container(
                  decoration: BoxDecoration(
                    color: wrong ? colors.errorContainer : i == selected
                        ? colors.primaryContainer : diagonal ? colors.secondaryContainer : colors.surface,
                    border: Border(
                      left: BorderSide(color: colors.outline, width: i % game.size % game.boxCols == 0 ? 2 : .5),
                      top: BorderSide(color: colors.outline, width: i ~/ game.size % game.boxRows == 0 ? 2 : .5),
                      right: BorderSide(color: colors.outline, width: i % game.size == game.size - 1 ? 2 : 0),
                      bottom: BorderSide(color: colors.outline, width: i ~/ game.size == game.size - 1 ? 2 : 0),
                    ),
                  ),
                  child: Center(child: Text(board[i] == 0 ? '' : '${board[i]}',
                    style: TextStyle(fontSize: game.size == 9 ? 18 : 24, fontWeight: game.puzzle[i] == 0
                        ? FontWeight.w500 : FontWeight.bold,
                      color: wrong ? colors.onErrorContainer : colors.onSurface))),
                ));
            },
          )),
        )),
        const SizedBox(height: 16),
        Wrap(spacing: 8, children: [
          for (var n = 1; n <= game.size; n++)
            OutlinedButton(onPressed: won || selected < 0 || game.puzzle[selected] != 0
              ? null : () => setState(() => board[selected] = n), child: Text('$n')),
          IconButton(tooltip: 'erase'.tr, icon: const Icon(Icons.backspace_outlined),
            onPressed: won || selected < 0 || game.puzzle[selected] != 0
              ? null : () => setState(() => board[selected] = 0)),
        ]),
        if (won) Text('surface_solved'.tr, style: Theme.of(context).textTheme.headlineSmall),
        FilledButton(onPressed: () => setState(() => _reset(game.size)), child: Text('newGame'.tr)),
      ])),
    );
  }
}
