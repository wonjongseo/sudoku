import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/storage/local_store.dart';
import 'package:get/get.dart';
import '../features/mini_sudoku.dart';

class SudokuGuideView extends StatelessWidget {
  const SudokuGuideView({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('surface_guide'.tr)),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          for (final step in [
            (Icons.grid_on, 'surface_guide_rules'),
            (Icons.touch_app, 'surface_guide_input'),
            (Icons.lightbulb_outline, 'surface_guide_limits'),
          ])
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 350),
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, (1 - value) * 8),
                  child: child,
                ),
              ),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Icon(step.$1, size: 36),
                      const SizedBox(width: 16),
                      Expanded(child: Text(step.$2.tr)),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('surface_guide_practice'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('close'.tr),
          ),
        ],
      ),
    ),
  );
}

class VariantPracticeView extends StatefulWidget {
  const VariantPracticeView({required this.store, super.key});
  final LocalStore store;
  @override
  State<VariantPracticeView> createState() => _VariantPracticeViewState();
}

class _VariantPracticeViewState extends State<VariantPracticeView> {
  late MiniSudoku game;
  late List<int> board;
  int selected = 0;
  bool get won => List.generate(
    board.length,
    (i) => board[i] == game.solution[i],
  ).every((v) => v);
  bool loading = true;
  int seed = 0;
  Future<void> writes = Future.value();

  @override
  void initState() {
    super.initState();
    unawaited(_open(4));
  }

  Future<void> _open(int size, {bool fresh = false}) async {
    if (mounted) setState(() => loading = true);
    try {
      await writes;
      Map<String, dynamic>? saved;
      if (!fresh) {
        try {
          final raw = await widget.store.loadVariant('mini.v1.$size');
          if (raw != null) saved = jsonDecode(raw) as Map<String, dynamic>;
        } catch (_) {}
      }
      final nextSeed = saved?['seed'] is int
          ? saved!['seed'] as int
          : DateTime.now().microsecondsSinceEpoch;
      final next = MiniSudoku.generate(size, nextSeed);
      final raw = saved?['board'];
      final restored =
          raw is List &&
              raw.length == next.puzzle.length &&
              List.generate(
                raw.length,
                (i) =>
                    raw[i] is int &&
                    (raw[i] as int) >= 0 &&
                    (raw[i] as int) <= size &&
                    (next.puzzle[i] == 0 || raw[i] == next.puzzle[i]),
              ).every((v) => v)
          ? List<int>.from(raw)
          : [...next.puzzle];
      if (!mounted) return;
      setState(() {
        seed = nextSeed;
        game = next;
        board = restored;
        final previous = saved?['selected'];
        selected = previous is int && previous >= 0 && previous < board.length
            ? previous
            : board.indexOf(0);
        loading = false;
      });
      _save();
    } catch (_) {
      if (mounted) {
        setState(() {
          seed = DateTime.now().microsecondsSinceEpoch;
          game = MiniSudoku.generate(size, seed);
          board = [...game.puzzle];
          selected = board.indexOf(0);
          loading = false;
        });
        Get.snackbar('appTitle'.tr, 'storageError'.tr);
      }
    }
  }

  void _save() {
    final key = 'mini.v1.${game.size}';
    final data = jsonEncode({
      'seed': seed,
      'board': board,
      'selected': selected,
    });
    writes = writes
        .catchError((Object _) {})
        .then((_) async {
          await widget.store.saveVariant(key, data);
        })
        .catchError((Object _) {
          if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
        });
  }

  Future<void> _new() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('newGame'.tr),
        content: Text('surface_specialist_replace'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('cancel'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('newGame'.tr),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _open(game.size, fresh: true);
  }

  void _entry(int n) {
    setState(() => board[selected] = n);
    _save();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Scaffold(
        appBar: AppBar(title: Text('surface_variant'.tr)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('surface_variant'.tr)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final n in [4, 6, 9])
                  ChoiceChip(
                    label: Text(n == 9 ? '9 × 9 X' : '$n × $n'),
                    selected: game.size == n,
                    onSelected: (_) {
                      if (n != game.size) unawaited(_open(n));
                    },
                  ),
              ],
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: game.size,
                    ),
                    itemCount: board.length,
                    itemBuilder: (ctx, i) {
                      final wrong =
                          board[i] != 0 && board[i] != game.solution[i];
                      final diagonal =
                          game.diagonal &&
                          (i ~/ 9 == i % 9 || i ~/ 9 + i % 9 == 8);
                      return InkWell(
                        onTap: won
                            ? null
                            : () {
                                setState(() => selected = i);
                                _save();
                              },
                        child: Container(
                          decoration: BoxDecoration(
                            color: wrong
                                ? colors.errorContainer
                                : i == selected
                                ? colors.primaryContainer
                                : diagonal
                                ? colors.secondaryContainer
                                : colors.surface,
                            border: Border(
                              left: BorderSide(
                                color: colors.outline,
                                width: i % game.size % game.boxCols == 0
                                    ? 2
                                    : .5,
                              ),
                              top: BorderSide(
                                color: colors.outline,
                                width: i ~/ game.size % game.boxRows == 0
                                    ? 2
                                    : .5,
                              ),
                              right: BorderSide(
                                color: colors.outline,
                                width: i % game.size == game.size - 1 ? 2 : 0,
                              ),
                              bottom: BorderSide(
                                color: colors.outline,
                                width: i ~/ game.size == game.size - 1 ? 2 : 0,
                              ),
                            ),
                          ),
                          child: Center(
                            child: Text(
                              board[i] == 0 ? '' : '${board[i]}',
                              style: TextStyle(
                                fontSize: game.size == 9 ? 18 : 24,
                                fontWeight: game.puzzle[i] == 0
                                    ? FontWeight.w500
                                    : FontWeight.bold,
                                color: wrong
                                    ? colors.onErrorContainer
                                    : colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (var n = 1; n <= game.size; n++)
                  OutlinedButton(
                    onPressed: won || selected < 0 || game.puzzle[selected] != 0
                        ? null
                        : () => _entry(n),
                    child: Text('$n'),
                  ),
                IconButton(
                  tooltip: 'erase'.tr,
                  icon: const Icon(Icons.backspace_outlined),
                  onPressed: won || selected < 0 || game.puzzle[selected] != 0
                      ? null
                      : () => _entry(0),
                ),
              ],
            ),
            if (won)
              Text(
                'surface_solved'.tr,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            FilledButton(onPressed: _new, child: Text('newGame'.tr)),
          ],
        ),
      ),
    );
  }
}
