import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../services/storage/local_store.dart';
import '../features/specialist_puzzle.dart';

SpecialistPuzzle _generate((SpecialistKind, int) args) =>
    SpecialistPuzzle.generate(args.$1, args.$2);

class SpecialistPracticeView extends StatefulWidget {
  const SpecialistPracticeView({required this.store, super.key});
  final LocalStore store;
  @override
  State<SpecialistPracticeView> createState() => _SpecialistPracticeViewState();
}

class _SpecialistPracticeViewState extends State<SpecialistPracticeView> {
  SpecialistKind kind = SpecialistKind.killer;
  SpecialistPuzzle? puzzle;
  List<int> board = [];
  List<Set<int>> notes = [];
  final undo = <({List<int> board, List<Set<int>> notes})>[];
  int seed = 0, selected = 0, mistakes = 0, request = 0;
  bool loading = true,
      noteMode = false,
      showErrors = true,
      limited = false,
      failed = false;
  String? error;
  Future<void> writes = Future.value();
  final focus = FocusNode();
  final transform = TransformationController();
  String get key => 'specialist.v1.${kind.name}';
  bool get won => puzzle != null && listEquals(board, puzzle!.solution);
  bool get locked => loading || failed || won;
  @override
  void initState() {
    super.initState();
    unawaited(_open(kind));
  }

  @override
  void dispose() {
    request++;
    focus.dispose();
    transform.dispose();
    super.dispose();
  }

  Future<void> _open(SpecialistKind mode, {bool fresh = false}) async {
    final ticket = ++request;
    setState(() {
      kind = mode;
      loading = true;
      error = null;
      puzzle = null;
    });
    try {
      await writes;
      Map<String, dynamic>? saved;
      if (!fresh) {
        try {
          final raw = await widget.store.loadVariant(
            'specialist.v1.${mode.name}',
          );
          if (raw != null) saved = jsonDecode(raw) as Map<String, dynamic>;
        } catch (_) {}
      }
      final savedSeed = saved?['seed'];
      final nextSeed = savedSeed is int
          ? savedSeed
          : DateTime.now().microsecondsSinceEpoch;
      final generated = await compute(_generate, (mode, nextSeed));
      if (!mounted || ticket != request) return;
      var restored = [...generated.givens];
      final data = saved?['board'];
      if (data is List &&
          data.length == restored.length &&
          List.generate(
            data.length,
            (i) =>
                data[i] is int &&
                (generated.givens[i] != 0
                    ? data[i] == generated.givens[i]
                    : (data[i] as int) >= 0 &&
                          (data[i] as int) <= generated.digits),
          ).every((v) => v)) {
        restored = List<int>.from(data);
      }
      final restoredNotes = List.generate(restored.length, (_) => <int>{});
      final savedNotes = saved?['notes'];
      if (savedNotes is List && savedNotes.length == restored.length) {
        for (var i = 0; i < restored.length; i++) {
          if (restored[i] == 0 && savedNotes[i] is List) {
            restoredNotes[i].addAll(
              (savedNotes[i] as List).whereType<int>().where(
                (n) => n >= 1 && n <= generated.digits,
              ),
            );
          }
        }
      }
      setState(() {
        seed = nextSeed;
        puzzle = generated;
        board = restored;
        notes = restoredNotes;
        selected = board.indexOf(0);
        if (selected < 0) selected = generated.givens.indexOf(0);
        mistakes = (saved?['mistakes'] is int ? (saved!['mistakes'] as int) : 0)
            .clamp(0, 1000000);
        showErrors = saved?['showErrors'] != false;
        limited = saved?['limited'] == true;
        failed = limited && mistakes >= 3;
        noteMode = false;
        undo.clear();
        loading = false;
      });
      transform.value = Matrix4.identity();
      _save();
    } catch (_) {
      if (mounted && ticket == request) {
        setState(() {
          loading = false;
          error = 'surface_specialist_error';
        });
      }
    }
  }

  void _save() {
    if (puzzle == null || loading) return;
    final target = key;
    final value = jsonEncode({
      'seed': seed,
      'board': board,
      'notes': notes.map((n) => n.toList()).toList(),
      'mistakes': mistakes,
      'showErrors': showErrors,
      'limited': limited,
    });
    writes = writes
        .catchError((Object _) {})
        .then((_) async {
          await widget.store.saveVariant(target, value);
        })
        .catchError((Object _) {
          if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
        });
  }

  void _input(int value) {
    final p = puzzle;
    if (p == null || locked || selected < 0 || p.givens[selected] != 0) return;
    if (value < 0 || value > p.digits) return;
    setState(() {
      undo.add((board: [...board], notes: notes.map((n) => {...n}).toList()));
      if (undo.length > 100) undo.removeAt(0);
      if (noteMode && value > 0 && board[selected] == 0) {
        if (!notes[selected].remove(value)) notes[selected].add(value);
      } else {
        board[selected] = value;
        notes[selected].clear();
        if (value != 0 && value != p.solution[selected]) {
          mistakes++;
          if (limited && mistakes >= 3) failed = true;
        }
      }
    });
    _save();
  }

  void _undo() {
    if (locked || undo.isEmpty) return;
    final last = undo.removeLast();
    setState(() {
      board = last.board;
      notes = last.notes;
    });
    _save();
  }

  Future<void> _new() async {
    if (loading) return;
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
    if (ok == true && mounted) await _open(kind, fresh: true);
  }

  String symbol(int n) => n <= 0
      ? ''
      : n <= 9
      ? '$n'
      : String.fromCharCode(65 + n - 10);
  String modeName(SpecialistKind mode) => 'surface_specialist_${mode.name}'.tr;
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || locked || puzzle == null) {
      return KeyEventResult.ignored;
    }
    final p = puzzle!;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.backspace || k == LogicalKeyboardKey.delete) {
      _input(0);
      return KeyEventResult.handled;
    }
    final delta = k == LogicalKeyboardKey.arrowLeft
        ? -1
        : k == LogicalKeyboardKey.arrowRight
        ? 1
        : k == LogicalKeyboardKey.arrowUp
        ? -p.side
        : k == LogicalKeyboardKey.arrowDown
        ? p.side
        : 0;
    if (delta != 0 && selected >= 0) {
      var next = selected + delta;
      while (next >= 0 && next < board.length && board[next] < 0) {
        next += delta;
      }
      if (next >= 0 &&
          next < board.length &&
          (delta.abs() != 1 || next ~/ p.side == selected ~/ p.side)) {
        setState(() => selected = next);
      }
      return KeyEventResult.handled;
    }
    final char = event.character?.toUpperCase();
    if (char != null && char.length == 1) {
      final n = int.tryParse(char) ?? (char.codeUnitAt(0) - 65 + 10);
      if (n >= 1 && n <= p.digits) {
        _input(n);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final p = puzzle;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('surface_specialist_title'.tr)),
      body: SafeArea(
        child: Focus(
          focusNode: focus,
          autofocus: true,
          onKeyEvent: _key,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final mode in SpecialistKind.values)
                    ChoiceChip(
                      label: Text(modeName(mode)),
                      selected: kind == mode,
                      onSelected: loading
                          ? null
                          : (_) {
                              if (mode != kind) unawaited(_open(mode));
                            },
                    ),
                ],
              ),
              Text('surface_specialist_${kind.name}_help'.tr),
              if (loading) const LinearProgressIndicator(),
              if (error != null) ...[
                Text(error!.tr),
                OutlinedButton(
                  onPressed: () => _open(kind),
                  child: Text('retry'.tr),
                ),
              ],
              if (p != null && !loading) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${'mistakes'.tr}: $mistakes${limited ? "/3" : ""}',
                      ),
                    ),
                    IconButton(
                      tooltip: 'undo'.tr,
                      onPressed: locked || undo.isEmpty ? null : _undo,
                      icon: const Icon(Icons.undo),
                    ),
                    IconButton(
                      tooltip: 'newGame'.tr,
                      onPressed: _new,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: InteractiveViewer(
                        transformationController: transform,
                        minScale: 1,
                        maxScale: 4,
                        child: LayoutBuilder(
                          builder: (context, bounds) {
                            final cell = bounds.maxWidth / p.side;
                            final cageIndex = List<int>.filled(
                              board.length,
                              -1,
                            );
                            final labels = <int, int>{};
                            for (var c = 0; c < p.cages.length; c++) {
                              final cage = p.cages[c];
                              for (final i in cage.cells) {
                                cageIndex[i] = c;
                              }
                              final first = cage.cells.reduce(
                                (a, b) => a < b ? a : b,
                              );
                              labels[first] = cage.total;
                            }
                            return GridView.builder(
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: board.length,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: p.side,
                                  ),
                              itemBuilder: (_, i) {
                                if (board[i] < 0) {
                                  return const SizedBox.shrink();
                                }
                                final r = i ~/ p.side, c = i % p.side;
                                final wrong =
                                    showErrors &&
                                    board[i] > 0 &&
                                    board[i] != p.solution[i];
                                final given = p.givens[i] > 0;
                                final region = p.regions[i];
                                bool boundary(int j) =>
                                    j < 0 ||
                                    j >= board.length ||
                                    p.regions[j] != region;
                                bool cageEdge(int j) =>
                                    j < 0 ||
                                    j >= board.length ||
                                    cageIndex[j] != cageIndex[i];
                                BorderSide edge(bool major) => BorderSide(
                                  color: colors.outline,
                                  width: major ? 1.5 : .35,
                                );
                                BorderSide cageBorder(bool major) => BorderSide(
                                  color: colors.tertiary,
                                  width: major ? .9 : 0,
                                );
                                final label =
                                    '${'cell'.tr} ${r + 1}, ${c + 1}: ${board[i] == 0 ? 'empty'.tr : symbol(board[i])} ${given
                                        ? 'given'.tr
                                        : wrong
                                        ? 'wrong'.tr
                                        : ''} ${notes[i].isEmpty ? '' : notes[i].map(symbol).join(', ')} ${labels.containsKey(i) ? 'Σ ${labels[i]}' : ''}';
                                return Semantics(
                                  label: label,
                                  button: true,
                                  selected: selected == i,
                                  readOnly: given,
                                  onTap: locked
                                      ? null
                                      : () {
                                          focus.requestFocus();
                                          setState(() => selected = i);
                                        },
                                  child: InkWell(
                                    excludeFromSemantics: true,
                                    onTap: locked
                                        ? null
                                        : () {
                                            focus.requestFocus();
                                            setState(() => selected = i);
                                          },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: wrong
                                            ? colors.errorContainer
                                            : selected == i
                                            ? colors.primaryContainer
                                            : kind == SpecialistKind.jigsaw &&
                                                  region.isOdd
                                            ? colors.surfaceContainerHighest
                                            : colors.surface,
                                        border: Border(
                                          left: edge(c == 0 || boundary(i - 1)),
                                          right: edge(
                                            c == p.side - 1 || boundary(i + 1),
                                          ),
                                          top: edge(
                                            r == 0 || boundary(i - p.side),
                                          ),
                                          bottom: edge(
                                            r == p.side - 1 ||
                                                boundary(i + p.side),
                                          ),
                                        ),
                                      ),
                                      child: Stack(
                                        children: [
                                          if (kind == SpecialistKind.killer)
                                            Positioned.fill(
                                              child: Padding(
                                                padding: const EdgeInsets.all(
                                                  2,
                                                ),
                                                child: DecoratedBox(
                                                  decoration: BoxDecoration(
                                                    border: Border(
                                                      left: cageBorder(
                                                        c == 0 ||
                                                            cageEdge(i - 1),
                                                      ),
                                                      right: cageBorder(
                                                        c == p.side - 1 ||
                                                            cageEdge(i + 1),
                                                      ),
                                                      top: cageBorder(
                                                        r == 0 ||
                                                            cageEdge(
                                                              i - p.side,
                                                            ),
                                                      ),
                                                      bottom: cageBorder(
                                                        r == p.side - 1 ||
                                                            cageEdge(
                                                              i + p.side,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (labels.containsKey(i))
                                            Positioned(
                                              top: 2,
                                              left: 3,
                                              child: Text(
                                                '${labels[i]}',
                                                style: TextStyle(
                                                  fontSize: (cell * .23)
                                                      .clamp(5.0, 10.0)
                                                      .toDouble(),
                                                  color: colors.tertiary,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          Center(
                                            child: board[i] == 0
                                                ? Text(
                                                    notes[i]
                                                        .map(symbol)
                                                        .join(' '),
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                      fontSize: (cell * .22)
                                                          .clamp(5.0, 12.0)
                                                          .toDouble(),
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                                  )
                                                : Text(
                                                    symbol(board[i]),
                                                    style: TextStyle(
                                                      fontSize: (cell * .53)
                                                          .clamp(7.0, 30.0)
                                                          .toDouble(),
                                                      fontWeight: given
                                                          ? FontWeight.bold
                                                          : FontWeight.w500,
                                                      color: wrong
                                                          ? colors
                                                                .onErrorContainer
                                                          : colors.onSurface,
                                                    ),
                                                  ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                if (p.side > 9) Text('surface_specialist_zoom'.tr),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (var n = 1; n <= p.digits; n++)
                      SizedBox(
                        width: 48,
                        child: OutlinedButton(
                          onPressed: locked ? null : () => _input(n),
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                          ),
                          child: Text(symbol(n)),
                        ),
                      ),
                    IconButton(
                      tooltip: 'erase'.tr,
                      onPressed: locked ? null : () => _input(0),
                      icon: const Icon(Icons.backspace_outlined),
                    ),
                    FilterChip(
                      label: Text('notes'.tr),
                      selected: noteMode,
                      onSelected: locked
                          ? null
                          : (v) => setState(() => noteMode = v),
                    ),
                  ],
                ),
                SwitchListTile(
                  title: Text('surface_specialist_errors'.tr),
                  value: showErrors,
                  onChanged: locked
                      ? null
                      : (v) {
                          setState(() => showErrors = v);
                          _save();
                        },
                ),
                SwitchListTile(
                  title: Text('surface_specialist_limit'.tr),
                  value: limited,
                  onChanged: locked
                      ? null
                      : (v) {
                          setState(() {
                            limited = v;
                            failed = v && mistakes >= 3;
                          });
                          _save();
                        },
                ),
                if (won)
                  Text(
                    'surface_solved'.tr,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                if (failed)
                  Text(
                    'surface_specialist_failed'.tr,
                    style: TextStyle(color: colors.error),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
