import 'dart:async';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import '../core/app_translations.dart';
import '../core/enums/difficulty.dart';
import '../data/models/game_state.dart';
import '../features/puzzle_features.dart';
import '../features/release_tools.dart';
import '../services/ads/ad_service.dart';
import '../services/purchases/support_service.dart';
import '../services/storage/local_store.dart';
import '../sudoku/engine/sudoku_engine.dart';

Map<String, Object?> _generatePuzzleInBackground(Map<String, int> args) {
  final difficulty = Difficulty.values[args['difficulty']!];
  final daily = args['daily'] == 1;
  final range = difficulty.scoreRange;
  // Keep existing UTC daily puzzles identical across app versions.
  final puzzle = daily
      ? SudokuEngine.generate(
          seed: args['seed']!,
          clues: difficulty.clues,
          minimumScore: range.$1,
          maximumScore: range.$2,
        )
      : SudokuDifficultyGenerator.generate(
          seed: args['seed']!,
          difficulty: difficulty,
        );
  return {
    'puzzle': puzzle,
    'solution': SudokuEngine.solveCopy(puzzle),
    'logicScore': daily
        ? SudokuEngine.rateDifficulty(puzzle)
        : SudokuDifficultyGenerator.analyze(puzzle).score,
  };
}

Locale appLocale(String code) {
  final parts = code.split('_');
  return Locale(parts.first, parts.length > 1 ? parts[1] : null);
}

class AppShell extends StatefulWidget {
  const AppShell({required this.onTheme, required this.onLocale, super.key});
  final ValueChanged<ThemeMode> onTheme;
  final ValueChanged<String> onLocale;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  final LocalStore store = Get.find();
  final SupportService supportService = Get.find();
  final AdService ads = Get.find();
  bool _foreground = true;
  bool _modal = false;
  bool _hintBusy = false;
  bool _finishing = false;
  bool _pendingFinish = false;
  int _historyLimit = 30;
  DateTime? _calendarMonth;
  String? _loadError;
  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _canPlay =>
      !paused &&
      !_modal &&
      !_hintBusy &&
      !_finishing &&
      !generating &&
      game?.status == 'playing';
  GameState? game;
  bool loading = true,
      generating = false,
      noteMode = false,
      practice = false,
      autoNotes = true,
      highlight = true,
      showTimer = true,
      colorFriendly = false,
      hapticsEnabled = true,
      paused = false;
  int selected = 40, tab = 0;
  Timer? timer;
  String language = 'system';
  ThemeMode selectedTheme = ThemeMode.system;
  Color boardTint = const Color(0xfff5f7f3);
  final Set<int> hintedCells = {};
  List<Map<String, dynamic>> records = [];
  final undo = <Map<String, Object?>>[], redo = <Map<String, Object?>>[];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ads.start());
        unawaited(supportService.initialize(onComplete: _purchaseMessage));
      }
    });
    ads.addListener(_adsChanged);
    _restore();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _foreground && tab == 0 && _canPlay) {
        game!.elapsedSeconds++;
        if (game!.elapsedSeconds % 5 == 0) _save();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    ads.removeListener(_adsChanged);
    super.dispose();
  }

  void _adsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground && !loading) {
      if (_pendingFinish && !_finishing) {
        unawaited(_finish(game!.status == 'complete'));
      } else {
        unawaited(_save());
      }
    }
    if (_foreground) unawaited(ads.resume());
  }

  Future<void> _restore() async {
    try {
      _loadError = null;
      undo.clear();
      redo.clear();
      game = await store.loadGame();
      if (game != null) {
        undo.addAll(game!.undoStack.map((e) => Map<String, Object?>.from(e)));
        redo.addAll(game!.redoStack.map((e) => Map<String, Object?>.from(e)));
        selected = game!.selected;
        noteMode = game!.noteMode;
        paused = game!.paused;
      }
      records = await store.loadRecords();
      final prefs = await Get.find<LocalStore>().loadSettings();
      if (prefs != null) {
        final mode = prefs['theme'] as String? ?? 'system';
        selectedTheme = ThemeMode.values.firstWhere(
          (e) => e.name == mode,
          orElse: () => ThemeMode.system,
        );
        if (!mounted) return;
        widget.onTheme(selectedTheme);
        language = prefs['language'] as String? ?? 'system';
        if (!AppTranslations.supports(language)) language = 'system';
        widget.onLocale(language);
        autoNotes = prefs['autoNotes'] as bool? ?? true;
        highlight = prefs['highlight'] as bool? ?? true;
        showTimer = prefs['showTimer'] as bool? ?? true;
        practice = prefs['practice'] as bool? ?? false;
        colorFriendly = prefs['colorFriendly'] as bool? ?? false;
        hapticsEnabled = prefs['hapticsEnabled'] as bool? ?? true;
        boardTint = Color(prefs['boardTint'] as int? ?? 0xfff5f7f3);
      }
      // Migrate the per-session rule once; changing settings cannot bypass limits.
      if (game?.practiceMode == null && game != null) {
        game!.practiceMode = game!.dailyDate == null && practice;
        if (game!.status == 'playing') await store.saveGame(game!);
      }
    } catch (_) {
      _loadError = 'storageError';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save() async {
    try {
      final writes = <Future<void>>[];
      if (game != null) {
        game!.selected = selected;
        game!.noteMode = noteMode;
        game!.paused = paused;
        if (game!.status == 'playing') writes.add(store.saveGame(game!));
      }
      writes.add(
        store.saveSettings({
          'theme': selectedTheme.name,
          'language': language,
          'autoNotes': autoNotes,
          'highlight': highlight,
          'showTimer': showTimer,
          'practice': practice,
          'colorFriendly': colorFriendly,
          'hapticsEnabled': hapticsEnabled,
          'boardTint': boardTint.toARGB32(),
        }),
      );
      await Future.wait(writes);
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
    }
  }

  Future<void> _newGame(
    Difficulty difficulty, {
    int? seed,
    String? dailyDate,
    List<int>? imported,
  }) async {
    if (generating || _finishing || _hintBusy) return;
    if (_pendingFinish) {
      await _finish(game!.status == 'complete');
      if (_pendingFinish || !mounted) return;
    }
    if (dailyDate != null && dailyWins(records).contains(dailyDate)) {
      Get.snackbar('daily'.tr, 'todayDone'.tr);
      return;
    }
    final actualSeed = seed ?? DateTime.now().microsecondsSinceEpoch;
    setState(() => generating = true);
    try {
      final generated = imported == null
          ? await compute(_generatePuzzleInBackground, {
              'seed': actualSeed,
              'difficulty': difficulty.index,
              'daily': dailyDate == null ? 0 : 1,
            })
          : <String, Object?>{};
      if (!mounted) return;
      final puzzle = imported ?? List<int>.from(generated['puzzle'] as List);
      final solution = imported == null
          ? List<int>.from(generated['solution'] as List)
          : SudokuEngine.solveCopy(puzzle);
      game = GameState(
        puzzle: puzzle,
        solution: solution,
        board: [...puzzle],
        notes: List.generate(81, (_) => <int>[]),
        difficulty: difficulty,
        mistakes: 0,
        hints: 0,
        elapsedSeconds: 0,
        logicScore: imported == null
            ? generated['logicScore'] as int
            : SudokuEngine.rateDifficulty(puzzle),
        undoStack: [],
        redoStack: [],
        actionHistory: [],
        status: 'playing',
        startedAt: DateTime.now().toUtc(),
        dailyDate: dailyDate,
        practiceMode: dailyDate == null && practice,
      );
      undo.clear();
      redo.clear();
      hintedCells.clear();
      paused = false;
      noteMode = false;
      selected = puzzle.indexWhere((v) => v == 0).clamp(0, 80);
      _updateNotes();
      await _save();
      if (mounted) setState(() => tab = 0);
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
    } finally {
      if (mounted) setState(() => generating = false);
    }
  }

  void _daily() async {
    final now = DateTime.now().toUtc();
    final date = utcDay(now);
    if (game?.dailyDate == date && game?.status == 'playing') {
      setState(() => tab = 0);
      return;
    }
    if (dailyWins(records).contains(date)) {
      Get.snackbar('daily'.tr, 'todayDone'.tr);
      return;
    }
    if (!await _confirmReplace()) return;
    if (!mounted) return;
    await _newGame(
      Difficulty.medium,
      seed: now.year * 10000 + now.month * 100 + now.day,
      dailyDate: date,
    );
  }

  Future<bool> _confirmReplace() async {
    if (generating || _finishing || _hintBusy || _modal) return false;
    if (game?.status != 'playing') return true;
    _modal = true;
    try {
      return await Get.dialog<bool>(
            AlertDialog(
              title: Text('newGame'.tr),
              content: Text('replaceGame'.tr),
              actions: [
                TextButton(
                  onPressed: () => Get.back(result: false),
                  child: Text('cancel'.tr),
                ),
                FilledButton(
                  onPressed: () => Get.back(result: true),
                  child: Text('newGame'.tr),
                ),
              ],
            ),
          ) ==
          true;
    } finally {
      _modal = false;
    }
  }

  Future<void> _importPuzzle() async {
    if (_modal || _hintBusy || _finishing || generating) return;
    var input = '';
    _modal = true;
    String? code;
    try {
      code = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('importCode'.tr),
          content: TextField(
            onChanged: (value) => input = value,
            maxLines: 3,
            decoration: InputDecoration(hintText: 'puzzleCode'.tr),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('cancel'.tr),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'SCAN'),
              child: Text('scanCode'.tr),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, input),
              child: Text('apply'.tr),
            ),
          ],
        ),
      );
      if (code == 'SCAN' && mounted) {
        code = await Navigator.push<String>(
          context,
          MaterialPageRoute(builder: (_) => const PuzzleScanner()),
        );
      }
    } finally {
      _modal = false;
    }
    if (code == null || !mounted) return;
    try {
      final parsed = await compute(PuzzleCode.decode, code);
      if (!mounted || !await _confirmReplace()) return;
      await _newGame(parsed.$2, imported: parsed.$1);
    } catch (_) {
      if (mounted) Get.snackbar('puzzleCode'.tr, 'invalidCode'.tr);
    }
  }

  Future<void> _showCode() async {
    if (game == null || _modal || _hintBusy || _finishing || generating) return;
    _modal = true;
    try {
      await showPuzzleCode(
        context,
        PuzzleCode.encode(game!.puzzle, game!.difficulty),
      );
    } finally {
      _modal = false;
    }
  }

  Future<void> _replay([Map<String, dynamic>? record]) async {
    if (_modal || _hintBusy || _finishing) return;
    final rawPuzzle = record == null ? game?.puzzle : record['puzzle'] as List?;
    if (rawPuzzle == null) return;
    final puzzle = List<int>.from(rawPuzzle);
    final canRestore = record == null && game?.status == 'playing';
    final snapshots = record == null
        ? <Map<String, Object?>>[
            ...undo,
            _captureSnapshot(),
            if (canRestore) ...redo.reversed,
          ]
        : <Map<String, Object?>>[];
    final frames = record == null
        ? snapshots
              .map((item) => List<int>.from(item['board'] as List))
              .toList()
        : (record['frames'] as List? ?? [])
              .map((item) => List<int>.from(item as List))
              .toList();
    final notes = record == null
        ? snapshots
              .map(
                (item) => (item['notes'] as List)
                    .map((n) => List<int>.from(n as List))
                    .toList(),
              )
              .toList()
        : (record['noteFrames'] as List? ?? [])
              .map(
                (frame) => (frame as List)
                    .map((n) => List<int>.from(n as List))
                    .toList(),
              )
              .toList();
    if (frames.isEmpty || frames.any((f) => f.length != 81)) return;
    _modal = true;
    try {
      final chosen = await Navigator.push<int>(
        context,
        MaterialPageRoute(
          builder: (_) => ReplayPage(
            frames: frames,
            puzzle: puzzle,
            notes: notes,
            allowRestore: canRestore,
          ),
        ),
      );
      if (!mounted || chosen == null || !canRestore) return;
      _restoreSnapshot(snapshots[chosen]);
      undo
        ..clear()
        ..addAll(snapshots.take(chosen));
      redo
        ..clear()
        ..addAll(snapshots.skip(chosen + 1).toList().reversed);
      game!.undoStack = List.of(undo);
      game!.redoStack = List.of(redo);
      await _save();
      if (mounted) setState(() {});
    } finally {
      _modal = false;
    }
  }

  void _updateNotes({bool reset = false}) {
    final g = game!;
    if (reset) g.excluded = List.generate(81, (_) => <int>[]);
    for (var i = 0; i < 81; i++) {
      if (g.board[i] != 0) {
        g.notes[i].clear();
        continue;
      }
      final candidates = SudokuEngine.candidates(
        g.board,
        i,
      ).difference(g.excluded[i].toSet());
      if (autoNotes && !noteMode) {
        g.notes[i] = candidates.toList()..sort();
      } else {
        g.notes[i].removeWhere((n) => !candidates.contains(n));
      }
    }
  }

  String _difficultyLabel(Difficulty difficulty) =>
      difficulty.translationKey.tr;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_loadError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_loadError!.tr, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () {
                    setState(() => loading = true);
                    unawaited(_restore());
                  },
                  icon: const Icon(Icons.refresh),
                  label: Text('retry'.tr),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: tab == 0
                  ? _home()
                  : tab == 1
                  ? _history()
                  : _settings(),
            ),
            // One stable banner instance across tabs; no UI obstruction offline.
            SudokuBanner(service: ads),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.grid_3x3),
            label: 'play'.tr,
          ),
          NavigationDestination(
            icon: const Icon(Icons.insights),
            label: 'records'.tr,
          ),
          NavigationDestination(
            icon: const Icon(Icons.tune),
            label: 'settings'.tr,
          ),
        ],
      ),
    );
  }

  Widget _home() {
    if (generating) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text('generating'.tr),
          ],
        ),
      );
    }
    if (game == null) return _welcome();
    if (game!.status == 'over' || game!.status == 'complete') return _result();
    return LayoutBuilder(
      builder: (context, bounds) {
        final wide = bounds.maxWidth >= 700;
        final width = bounds.maxWidth.clamp(0.0, 1040.0);
        // Preserve landscape controls; let the portrait board nearly fill
        // the safe screen width without reducing the other controls' margins.
        final side = (wide ? (width - 48) * .53 : width - 8).clamp(
          0.0,
          wide ? 500.0 : 560.0,
        );
        Widget inset(Widget child) => wide
            ? child
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: child,
                ),
              );
        final board = SizedBox(
          key: const ValueKey('sudokuBoard'),
          width: side,
          height: side,
          child: paused
              ? Card(
                  child: Center(
                    child: FilledButton.icon(
                      onPressed: _pause,
                      icon: const Icon(Icons.play_arrow),
                      label: Text('resume'.tr),
                    ),
                  ),
                )
              : _board(side),
        );
        final controls = Column(
          mainAxisSize: MainAxisSize.min,
          children: [_toolbox(), const SizedBox(height: 8), _numberPad()],
        );
        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              wide ? 14 : 4,
              6,
              wide ? 14 : 4,
              12,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1012 : 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  inset(_topBar()),
                  const SizedBox(height: 8),
                  inset(_gameMetrics()),
                  const SizedBox(height: 12),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        board,
                        const SizedBox(width: 20),
                        Expanded(child: controls),
                      ],
                    )
                  else ...[
                    board,
                    const SizedBox(height: 12),
                    inset(controls),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Four statistics always share one row, even on compact phones.
  Widget _gameMetrics() {
    final active = game!;
    final scheme = Theme.of(context).colorScheme;

    Widget metric(IconData icon, String label, String value, {Color? color}) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Semantics(
              label: '$label: $value',
              excludeSemantics: true,
              child: Tooltip(
                message: '$label: $value',
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 17, color: color ?? scheme.primary),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        value,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: color ?? scheme.onSurface,
                        ),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          key: const ValueKey('gameMetricsRow'),
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            metric(
              Icons.speed_outlined,
              'difficulty'.tr,
              _difficultyLabel(active.difficulty),
            ),
            if (showTimer)
              metric(
                Icons.timer_outlined,
                'time'.tr,
                _time(active.elapsedSeconds),
              ),
            metric(
              Icons.favorite_border,
              'mistakes'.tr,
              '${active.mistakes}/${active.practiceMode == true ? '∞' : '3'}',
              color: active.mistakes >= 2 ? scheme.error : null,
            ),
            metric(
              Icons.lightbulb_outline,
              'hints'.tr,
              '${active.hints}/${active.hintLimit}',
            ),
          ],
        ),
      ),
    );
  }

  /// The six game actions are deliberately fixed to a single row.
  Widget _toolbox() {
    Widget tool(
      IconData icon,
      String label,
      bool active,
      VoidCallback? callback,
    ) => Expanded(child: _toolButton(icon, label, active, callback));

    return Row(
      key: const ValueKey('gameToolsRow'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        tool(Icons.undo_rounded, 'undo'.tr, false, undo.isEmpty ? null : _undo),
        const SizedBox(width: 4),
        tool(Icons.redo_rounded, 'redo'.tr, false, redo.isEmpty ? null : _redo),
        const SizedBox(width: 4),
        tool(
          Icons.backspace_outlined,
          'erase'.tr,
          false,
          game!.puzzle[selected] != 0 ? null : _erase,
        ),
        const SizedBox(width: 4),
        tool(Icons.edit_note_rounded, 'notes'.tr, noteMode, () {
          if (_canPlay) {
            setState(() => noteMode = !noteMode);
            unawaited(_save());
          }
        }),
        const SizedBox(width: 4),
        tool(Icons.auto_awesome, 'autoNotes'.tr, autoNotes, _toggleAutoNotes),
        const SizedBox(width: 4),
        tool(Icons.lightbulb_outline, 'hint'.tr, false, _hint),
      ],
    );
  }

  Widget _welcome() {
    final scheme = Theme.of(context).colorScheme;
    final today = utcDay(DateTime.now());
    final done = dailyWins(records).contains(today);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.grid_3x3,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'appTitle'.tr,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [scheme.primaryContainer, scheme.tertiaryContainer],
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          done ? Icons.check_circle : Icons.calendar_today,
                          color: scheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            today,
                            style: TextStyle(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      (done ? 'todayDone' : 'today').tr,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: scheme.onPrimaryContainer,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'dailyTag'.tr,
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: done ? null : _daily,
                      icon: Icon(done ? Icons.check_circle : Icons.play_arrow),
                      label: Text((done ? 'todayDone' : 'daily').tr),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'newGame'.tr,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final d in Difficulty.values)
                Card(
                  child: ListTile(
                    leading: Icon(
                      [
                        Icons.signal_cellular_alt_1_bar,
                        Icons.signal_cellular_alt_2_bar,
                        Icons.signal_cellular_alt,
                        Icons.bolt,
                      ][d.index],
                      color: scheme.primary,
                    ),
                    title: Text(
                      _difficultyLabel(d),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _newGame(d),
                  ),
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _importPuzzle,
                icon: const Icon(Icons.qr_code_scanner),
                label: Text('importCode'.tr),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 3),
    child: Row(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            Icons.grid_3x3,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (game?.dailyDate != null ? 'daily' : 'play').tr,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                game?.dailyDate ?? 'appTitle'.tr,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: _pause,
          icon: Icon(paused ? Icons.play_arrow : Icons.pause_circle_outline),
          tooltip: paused ? 'resume'.tr : 'pause'.tr,
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          itemBuilder: (_) => [
            for (final key in ['daily', 'replay', 'puzzleCode', 'importCode'])
              PopupMenuItem(value: key, child: Text(key.tr)),
          ],
          onSelected: (value) {
            if (value == 'daily') _daily();
            if (value == 'replay') _replay();
            if (value == 'puzzleCode') _showCode();
            if (value == 'importCode') _importPuzzle();
          },
        ),
        PopupMenuButton<Difficulty>(
          onSelected: (d) => _confirmNew(d),
          itemBuilder: (_) => Difficulty.values.reversed
              .map(
                (d) =>
                    PopupMenuItem(value: d, child: Text(_difficultyLabel(d))),
              )
              .toList(),
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    ),
  );

  // Non-blocking native haptics. Do not let platform feedback affect gameplay.
  void _haptic(Future<void> Function() feedback) {
    if (!hapticsEnabled) return;
    unawaited(
      feedback().catchError((Object error) {
        debugPrint('Sudoku haptic request failed: $error');
      }),
    );
  }

  Color get _selectionOutline => colorFriendly
      ? (_isDark ? const Color(0xffa9d9ff) : const Color(0xff174e91))
      : (_isDark ? const Color(0xffa4f4d0) : const Color(0xff086044));

  Widget _board(double side) => Container(
    decoration: BoxDecoration(
      color: _isDark
          ? Color.alphaBlend(
              boardTint.withValues(alpha: .15),
              const Color(0xff151a22),
            )
          : Color.alphaBlend(boardTint.withValues(alpha: .60), Colors.white),
      border: Border.all(
        color: Theme.of(context).colorScheme.primary,
        width: 2,
      ),
      borderRadius: BorderRadius.circular(5),
    ),
    child: GridView.builder(
      primary: false,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 81,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 9,
      ),
      itemBuilder: (_, i) {
        final row = i ~/ 9,
            col = i % 9,
            value = game!.board[i],
            selectedValue = game!.board[selected];
        final related =
            row == selected ~/ 9 ||
            col == selected % 9 ||
            row ~/ 3 == selected ~/ 9 ~/ 3 && col ~/ 3 == selected % 9 ~/ 3;
        final same = highlight && value != 0 && value == selectedValue;
        final invalid = value != 0 && value != game!.solution[i];
        final bg = hintedCells.contains(i)
            ? (_isDark ? const Color(0xff65501c) : const Color(0xffffedb5))
            : i == selected
            ? colorFriendly
                  ? (_isDark
                        ? const Color(0xff174a78)
                        : const Color(0xffabcefb))
                  : (_isDark
                        ? const Color(0xff285c45)
                        : const Color(0xffa8dfbd))
            : same
            ? colorFriendly
                  ? (_isDark
                        ? const Color(0xff5b4c20)
                        : const Color(0xffffe7a3))
                  : (_isDark
                        ? const Color(0xff263b31)
                        : const Color(0xffcbe9d4))
            : related
            ? (_isDark ? const Color(0xff202630) : const Color(0xffe9eef4))
            : Colors.transparent;
        final notes = game!.notes[i];
        return Semantics(
          label:
              '${'cell'.tr} ${row + 1}, ${col + 1}: ${value == 0 ? 'empty'.tr : value} ${game!.puzzle[i] != 0
                  ? 'given'.tr
                  : invalid
                  ? 'wrong'.tr
                  : notes.join(', ')}',
          selected: i == selected,
          button: true,
          child: GestureDetector(
            onTap: () {
              if (!_canPlay) return;
              // Also acknowledge tapping the already selected cell.
              _haptic(HapticFeedback.mediumImpact);
              setState(() {
                selected = i;
                hintedCells.clear();
              });
              unawaited(_save());
            },
            child: Container(
              key: ValueKey('sudokuCell-$i'),
              // Paint a full outline over the unchanged board grid. A
              // foreground decoration does not shift text or notes on selection.
              foregroundDecoration: i == selected
                  ? BoxDecoration(
                      border: Border.all(color: _selectionOutline, width: 2.5),
                    )
                  : null,
              decoration: BoxDecoration(
                color: bg,
                border: Border(
                  right: BorderSide(
                    color: _isDark
                        ? (col == 2 || col == 5
                              ? const Color(0xff8b98a8)
                              : const Color(0xff343b46))
                        : (col == 2 || col == 5
                              ? const Color(0xff697788)
                              : const Color(0xffcbd2da)),
                    width: col == 2 || col == 5 ? 1.6 : .7,
                  ),
                  bottom: BorderSide(
                    color: _isDark
                        ? (row == 2 || row == 5
                              ? const Color(0xff8b98a8)
                              : const Color(0xff343b46))
                        : (row == 2 || row == 5
                              ? const Color(0xff697788)
                              : const Color(0xffcbd2da)),
                    width: row == 2 || row == 5 ? 1.6 : .7,
                  ),
                ),
              ),
              child: Center(
                child: value == 0
                    ? _notesGrid(notes, side)
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$value',
                          style: TextStyle(
                            fontSize: ((side - 4) / 9 * .61).clamp(16.0, 32.0),
                            fontWeight: game!.puzzle[i] != 0
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: invalid
                                ? (_isDark
                                      ? const Color(0xffff7777)
                                      : const Color(0xffbd2635))
                                : game!.puzzle[i] != 0
                                ? (_isDark
                                      ? const Color(0xfff3f5f8)
                                      : const Color(0xff26303d))
                                : (_isDark
                                      ? const Color(0xff8bdcad)
                                      : const Color(0xff236448)),
                            decoration: invalid
                                ? TextDecoration.underline
                                : null,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _notesGrid(List<int> values, double side) => GridView.count(
    crossAxisCount: 3,
    primary: false,
    padding: EdgeInsets.zero,
    physics: const NeverScrollableScrollPhysics(),
    children: List.generate(
      9,
      (i) => Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            values.contains(i + 1) ? '${i + 1}' : '',
            style: TextStyle(
              fontSize: ((side - 4) / 9 * .25).clamp(8.0, 13.0),
              color: Theme.of(context).colorScheme.secondary,
            ),
          ),
        ),
      ),
    ),
  );
  Widget _toolButton(
    IconData icon,
    String label,
    bool active,
    VoidCallback? onTap,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final callback = _canPlay ? onTap : null;
    final enabled = callback != null;
    final foreground = !enabled
        ? scheme.onSurface.withValues(alpha: .38)
        : active
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    return Semantics(
      button: true,
      selected: active,
      enabled: enabled,
      child: Tooltip(
        message: label,
        child: Material(
          color: active
              ? scheme.primaryContainer
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            enableFeedback: false,
            onTap: callback == null
                ? null
                : () {
                    _haptic(HapticFeedback.lightImpact);
                    callback();
                  },
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 52,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 19, color: foreground),
                    const SizedBox(height: 3),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: foreground,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleAutoNotes() async {
    if (!_canPlay) return;
    _snapshot();
    setState(() {
      autoNotes = !autoNotes;
      if (autoNotes) {
        for (var i = 0; i < 81; i++) {
          if (game!.board[i] == 0) {
            game!.notes[i] = SudokuEngine.candidates(
              game!.board,
              i,
            ).difference(game!.excluded[i].toSet()).toList()..sort();
          }
        }
      } else {
        for (var i = 0; i < 81; i++) {
          if (game!.puzzle[i] == 0 && game!.board[i] == 0) {
            game!.notes[i].clear();
          }
        }
      }
    });
    await _save();
  }

  /// The number pad never wraps; each key keeps its remaining count.
  Widget _numberPad() {
    final scheme = Theme.of(context).colorScheme;
    final counts = List<int>.filled(10, 0);
    for (var i = 0; i < 81; i++) {
      if (game!.board[i] == game!.solution[i]) counts[game!.board[i]]++;
    }
    return Row(
      key: const ValueKey('gameNumberRow'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var n = 1; n <= 9; n++) ...[
          if (n > 1) const SizedBox(width: 3),
          Expanded(
            child: Semantics(
              label: '$n, ${'remaining'.tr} ${9 - counts[n]}',
              button: true,
              selected: game!.board[selected] == n,
              child: SizedBox(
                height: 55,
                child: FilledButton.tonal(
                  onPressed: !_canPlay || counts[n] >= 9
                      ? null
                      : () => _input(n),
                  style: FilledButton.styleFrom(
                    enableFeedback: false,
                    backgroundColor: game!.board[selected] == n
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    foregroundColor: game!.board[selected] == n
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 1,
                      vertical: 4,
                    ),
                    minimumSize: const Size(0, 0),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$n',
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${9 - counts[n]}',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _input(int number) async {
    if (!_canPlay ||
        game!.puzzle[selected] != 0 ||
        (!noteMode && game!.board[selected] == number) ||
        (noteMode && game!.board[selected] != 0)) {
      return;
    }
    _snapshot(index: selected, value: number, note: noteMode);
    game!.recordAction({
      'type': noteMode ? 'note' : 'entry',
      'index': selected,
      'value': number,
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    if (noteMode) {
      _haptic(HapticFeedback.lightImpact);
      final list = game!.notes[selected];
      if (list.contains(number)) {
        list.remove(number);
      } else {
        list.add(number);
      }
      list.sort();
    } else {
      final replacing = game!.board[selected] != 0;
      game!.board[selected] = number;
      if (number != game!.solution[selected]) {
        game!.recordMistake();
        _haptic(HapticFeedback.heavyImpact);
      } else {
        _haptic(HapticFeedback.mediumImpact);
      }
      _updateNotes(reset: replacing || number != game!.solution[selected]);
      if (game!.mistakeLimitReached) {
        game!.status = 'over';
        await _finish(false);
      } else if (SudokuEngine.isComplete(game!.board)) {
        game!.status = 'complete';
        await _finish(true);
      }
    }
    if (mounted) setState(() {});
    await _save();
  }

  void _snapshot({int? index, int? value, bool note = false}) {
    undo.add(_captureSnapshot());
    // Limit memory/storage growth while retaining a useful time machine.
    if (undo.length > 500) undo.removeAt(0);
    redo.clear();
    game!.undoStack = List.of(undo);
    game!.redoStack = List.of(redo);
  }

  Map<String, Object?> _captureSnapshot() {
    game!.selected = selected;
    game!.noteMode = noteMode;
    return game!.captureBoard(autoNotes: autoNotes);
  }

  void _restoreSnapshot(Map<String, Object?> snapshot) {
    autoNotes = game!.restoreBoard(snapshot, autoNotes: autoNotes);
    selected = game!.selected;
    noteMode = game!.noteMode;
    hintedCells.clear();
  }

  Future<void> _erase() async {
    if (!_canPlay || game!.puzzle[selected] != 0) return;
    _snapshot(index: selected, note: noteMode);
    game!.recordAction({
      'type': 'erase',
      'index': selected,
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    game!.board[selected] = 0;
    game!.notes[selected].clear();
    _updateNotes(reset: true);
    if (mounted) setState(() {});
    await _save();
  }

  Future<void> _undo() async {
    if (!_canPlay || undo.isEmpty) return;
    final state = undo.last;
    final current = _captureSnapshot();
    _restoreSnapshot(state);
    undo.removeLast();
    redo.add(current);
    game!.recordAction({
      'type': 'undo',
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    game!.redoStack = redo.map((e) => Map<String, Object?>.from(e)).toList();
    game!.undoStack = undo.map((e) => Map<String, Object?>.from(e)).toList();
    if (mounted) setState(() {});
    await _save();
  }

  Future<void> _redo() async {
    if (!_canPlay || redo.isEmpty) return;
    final state = redo.last;
    final current = _captureSnapshot();
    _restoreSnapshot(state);
    redo.removeLast();
    undo.add(current);
    game!.recordAction({
      'type': 'redo',
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    game!.undoStack = undo.map((e) => Map<String, Object?>.from(e)).toList();
    game!.redoStack = redo.map((e) => Map<String, Object?>.from(e)).toList();
    if (mounted) setState(() {});
    await _save();
  }

  Future<void> _hint() async {
    if (!_canPlay) return;
    final active = game!;
    setState(() => _hintBusy = true);
    try {
      if (List.generate(81, (i) => i).any(
        (i) => active.board[i] != 0 && active.board[i] != active.solution[i],
      )) {
        Get.snackbar('hint'.tr, 'fixMistakes'.tr);
        return;
      }
      final hint = SudokuEngine.findHint(
        active.board,
        excluded: active.excluded,
      );
      final revealIndex = active.board.indexWhere((n) => n == 0);
      if (hint == null && revealIndex == -1) return;
      if (!active.canRevealHint) {
        final watch = await Get.dialog<bool>(
          AlertDialog(
            title: Text('hint'.tr),
            content: Text('rewardHint'.tr),
            actions: [
              TextButton(
                onPressed: () => Get.back(result: false),
                child: Text('cancel'.tr),
              ),
              FilledButton(
                onPressed: () => Get.back(result: true),
                child: Text('rewardHint'.tr),
              ),
            ],
          ),
        );
        if (watch != true) return;
        final earned = await ads.reward();
        if (!mounted || !identical(game, active)) return;
        if (!earned) {
          Get.snackbar('hint'.tr, 'adUnavailable'.tr);
          return;
        }
        active.grantRewardHint();
        await store.saveGame(active);
      }
      if (!mounted || !identical(game, active)) return;
      // Ask before exposing any answer; cancelled confirmation costs nothing.
      final reveal = await Get.dialog<bool>(
        AlertDialog(
          title: Text('hint'.tr),
          content: Text('hintConfirm'.tr),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: Text('cancel'.tr),
            ),
            FilledButton(
              onPressed: () => Get.back(result: true),
              child: Text('hint'.tr),
            ),
          ],
        ),
      );
      if (reveal != true || !mounted || !identical(game, active)) return;
      if (!active.consumeHint()) return;
      // Persist before the clue is revealed, so cancel/relaunch cannot refund it.
      active.selected = selected;
      active.noteMode = noteMode;
      active.paused = paused;
      try {
        await store.saveGame(active);
      } catch (_) {
        active.hints--;
        rethrow;
      }
      if (!mounted || !identical(game, active)) return;
      setState(() {});
      final cells = hint?.cells ?? [revealIndex];
      final value = hint?.value ?? active.solution[revealIndex];
      final eliminations = hint?.eliminations ?? const <int, Set<int>>{};
      final placement = eliminations.isEmpty;
      final description = placement
          ? '${'hintExplanation'.tr} $value'
          : eliminations.entries
                .map(
                  (e) =>
                      'R${e.key ~/ 9 + 1}C${e.key % 9 + 1}: −${e.value.join(", ")}',
                )
                .join('\n');
      final accepted = await Get.dialog<bool>(
        AlertDialog(
          title: Text('hint'.tr),
          content: SingleChildScrollView(
            child: Text(
              '${(hint?.explanationKey ?? 'hintReveal').tr}\n${'hintCells'.tr}: ${cells.map((i) => 'R${i ~/ 9 + 1}C${i % 9 + 1}').join(', ')}\n$description',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: Text('cancel'.tr),
            ),
            FilledButton(
              onPressed: () => Get.back(result: true),
              child: Text('apply'.tr),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted || !identical(game, active)) return;
      _snapshot();
      active.recordAction({
        'type': 'hint',
        'technique': hint?.technique.name ?? 'answerReveal',
        'cells': cells,
        'value': value,
        'at': DateTime.now().toUtc().toIso8601String(),
      });
      if (placement) {
        selected = cells.first;
        active.board[selected] = value;
        hintedCells
          ..clear()
          ..add(selected);
      } else {
        for (final entry in eliminations.entries) {
          active.excluded[entry.key] = {
            ...active.excluded[entry.key],
            ...entry.value,
          }.toList();
          active.notes[entry.key] = SudokuEngine.candidates(
            active.board,
            entry.key,
          ).difference(active.excluded[entry.key].toSet()).toList()..sort();
        }
        hintedCells
          ..clear()
          ..addAll(cells)
          ..addAll(eliminations.keys);
      }
      final previousNoteMode = noteMode;
      noteMode = false;
      _updateNotes();
      noteMode = previousNoteMode;
      if (SudokuEngine.isComplete(active.board)) {
        active.status = 'complete';
        await _finish(true);
      }
      await _save();
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
    } finally {
      _hintBusy = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _pause() async {
    if (game?.status != 'playing' || _modal || _hintBusy) return;
    setState(() => paused = !paused);
    await _save();
  }

  Future<void> _confirmNew(Difficulty d) async {
    if (await _confirmReplace() && mounted) await _newGame(d);
  }

  Future<void> _finish(bool won) async {
    final active = game!;
    if (_finishing) return;
    _finishing = true;
    _pendingFinish = true;
    if (mounted) setState(() {});
    active.selected = selected;
    active.noteMode = noteMode;
    try {
      await store.finishGame(active, {
        'won': won,
        'difficulty': active.difficulty.name,
        'seconds': active.elapsedSeconds,
        'logicScore': active.logicScore,
        'mistakes': active.mistakes,
        'hints': active.hints,
        'date': DateTime.now().toUtc().toIso8601String(),
        'dailyDate': active.dailyDate,
        'puzzle': active.puzzle,
        'frames': [
          for (final snapshot in undo) snapshot['board'],
          active.board,
        ],
        'noteFrames': [
          for (final snapshot in undo) snapshot['notes'],
          active.notes,
        ],
      });
      _pendingFinish = false;
      records = await store.loadRecords();
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
    } finally {
      _finishing = false;
      if (mounted) setState(() {});
    }
  }

  Widget _result() => Center(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              game!.status == 'complete'
                  ? Icons.emoji_events
                  : Icons.sentiment_dissatisfied,
              size: 70,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              game!.status == 'complete' ? 'completed'.tr : 'gameOver'.tr,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
            ),
            Text(
              '${_difficultyLabel(game!.difficulty)} · ${_time(game!.elapsedSeconds)}',
            ),
            Text(
              '${'mistakes'.tr}: ${game!.mistakes}   ${'hints'.tr}: ${game!.hints}',
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _shareResult,
              icon: const Icon(Icons.share),
              label: Text('share'.tr),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => _replay(),
              icon: const Icon(Icons.history),
              label: Text('replay'.tr),
            ),
            TextButton.icon(
              onPressed: _showCode,
              icon: const Icon(Icons.qr_code),
              label: Text('puzzleCode'.tr),
            ),
            if (_pendingFinish)
              OutlinedButton.icon(
                onPressed: _finishing
                    ? null
                    : () => _finish(game!.status == 'complete'),
                icon: const Icon(Icons.save),
                label: Text('retry'.tr),
              ),
            FilledButton.tonal(
              onPressed: _finishing ? null : () => _newGame(game!.difficulty),
              child: Text('newGame'.tr),
            ),
            TextButton(
              onPressed: () => setState(() => tab = 1),
              child: Text('records'.tr),
            ),
          ],
        ),
      ),
    ),
  );
  Future<void> _shareResult() async {
    final text =
        '${'appTitle'.tr} · ${_difficultyLabel(game!.difficulty)}\n${'time'.tr}: ${_time(game!.elapsedSeconds)}\n${'mistakes'.tr}: ${game!.mistakes} · ${'hints'.tr}: ${game!.hints}\n#DailySudoku';
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'shareFailed'.tr);
    }
  }

  Widget _history() {
    final items = records;
    final winning = items.where((e) => e['won'] == true).toList();
    final wins = winning.length;
    final best = items
        .where((e) => e['won'] == true)
        .map((e) => e['seconds'] as int)
        .fold<int?>(null, (a, b) => a == null || b < a ? b : a);
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        Text(
          'records'.tr,
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 17),
        Row(
          children: [
            _stat('${items.length}', 'games'.tr),
            const SizedBox(width: 10),
            _stat('$wins', 'wins'.tr),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _stat(best == null ? '—' : _time(best), 'best'.tr),
            const SizedBox(width: 10),
            _stat(
              winning.isEmpty
                  ? '—'
                  : _time(
                      winning
                              .map((e) => e['seconds'] as int)
                              .reduce((a, b) => a + b) ~/
                          winning.length,
                    ),
              'average'.tr,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _stat(
              items.isEmpty ? '—' : '${(wins * 100 / items.length).round()}%',
              'winRate'.tr,
            ),
            _stat('${dailyStreak(items)}', 'streak'.tr),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'trend'.tr,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        ...Difficulty.values.map((difficulty) {
          final values = items
              .where(
                (e) => e['won'] == true && e['difficulty'] == difficulty.name,
              )
              .take(10)
              .map((e) => e['seconds'] as int)
              .toList()
              .reversed
              .toList();
          final maxSeconds = values.fold<int>(1, (a, b) => a > b ? a : b);
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_difficultyLabel(difficulty)),
                  if (values.isEmpty)
                    const Text('—')
                  else
                    SizedBox(
                      height: 80,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final seconds in values)
                            Expanded(
                              child: Tooltip(
                                message: _time(seconds),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Text(
                                      _time(seconds),
                                      style: const TextStyle(fontSize: 9),
                                      maxLines: 1,
                                    ),
                                    Container(
                                      height: 52 * seconds / maxSeconds,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                      ),
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 22),
        Text(
          'daily'.tr,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        _calendar(items),
        const SizedBox(height: 18),
        Text(
          'records'.tr,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        ...items
            .take(_historyLimit)
            .map(
              (e) => ListTile(
                leading: Icon(
                  e['won'] == true ? Icons.check_circle_outline : Icons.close,
                  color: e['won'] == true ? Colors.green : Colors.red,
                ),
                title: Text(
                  '${_difficultyLabel(Difficulty.values.byName(e['difficulty']))} · ${_time(e['seconds'] as int)}',
                ),
                subtitle: Text('${DateTime.parse(e['date']).toLocal()}'),
                trailing: Text('${'mistakes'.tr} ${e['mistakes']}'),
                onTap: e['frames'] is List ? () => _replay(e) : null,
              ),
            ),
        if (items.length > _historyLimit)
          OutlinedButton(
            onPressed: () => setState(() => _historyLimit += 30),
            child: Text('moreRecords'.tr),
          ),
      ],
    );
  }

  Widget _stat(String value, String label) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
            ),
            Text(label),
          ],
        ),
      ),
    ),
  );
  Widget _calendar(List<Map<String, dynamic>> items) {
    final current = DateTime.now().toUtc();
    final now = _calendarMonth ?? DateTime.utc(current.year, current.month);
    final days = DateTime.utc(now.year, now.month + 1, 0).day;
    final offset = DateTime.utc(now.year, now.month, 1).weekday - 1;
    final completed = dailyWins(items);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'previousMonth'.tr,
                  onPressed: () => setState(
                    () =>
                        _calendarMonth = DateTime.utc(now.year, now.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Flexible(
                  child: Text(
                    '${now.year}-${now.month.toString().padLeft(2, '0')}',
                  ),
                ),
                IconButton(
                  tooltip: 'nextMonth'.tr,
                  onPressed:
                      now.year == current.year && now.month == current.month
                      ? null
                      : () => setState(
                          () => _calendarMonth = DateTime.utc(
                            now.year,
                            now.month + 1,
                          ),
                        ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 7,
              children: List.generate(days + offset, (i) {
                if (i < offset) return const SizedBox.shrink();
                final day = i - offset + 1;
                final done = completed.contains(
                  utcDay(DateTime.utc(now.year, now.month, day)),
                );
                return Center(
                  child: CircleAvatar(
                    radius: 15,
                    backgroundColor: done
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Colors.transparent,
                    child: Text(
                      '$day',
                      style: TextStyle(
                        fontSize: 11,
                        color: done
                            ? Theme.of(context).colorScheme.primary
                            : null,
                        fontWeight: done ? FontWeight.bold : null,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settings() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(
        'settings'.tr,
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 12),
      Text('theme'.tr, style: const TextStyle(fontWeight: FontWeight.w800)),
      Wrap(
        spacing: 8,
        children: [
          for (final mode in ThemeMode.values)
            ChoiceChip(
              label: Text(
                ({
                  ThemeMode.system: 'system',
                  ThemeMode.light: 'light',
                  ThemeMode.dark: 'dark',
                }[mode]!).tr,
              ),
              selected: mode == selectedTheme,
              onSelected: (_) {
                setState(() => selectedTheme = mode);
                widget.onTheme(mode);
                _save();
              },
            ),
        ],
      ),
      const SizedBox(height: 18),
      DropdownButtonFormField<String>(
        initialValue: language,
        decoration: InputDecoration(labelText: 'language'.tr),
        items: [
          DropdownMenuItem(value: 'system', child: Text('systemLanguage'.tr)),
          ...const [
            ('en', 'English'),
            ('ko', '한국어'),
            ('ja', '日本語'),
            ('zh_CN', '简体中文'),
            ('zh_TW', '繁體中文'),
            ('es', 'Español'),
            ('fr', 'Français'),
            ('de', 'Deutsch'),
            ('pt_BR', 'Português (Brasil)'),
          ].map((e) => DropdownMenuItem(value: e.$1, child: Text(e.$2))),
        ],
        onChanged: (v) {
          if (v == null) return;
          language = v;
          widget.onLocale(v);
          Get.updateLocale(
            v == 'system'
                ? (Get.deviceLocale ?? const Locale('en'))
                : appLocale(v),
          );
          _save();
          setState(() {});
        },
      ),
      SwitchListTile(
        title: Text('colorMode'.tr),
        value: colorFriendly,
        onChanged: (value) {
          setState(() => colorFriendly = value);
          _save();
        },
      ),
      SwitchListTile(
        secondary: const Icon(Icons.vibration),
        title: Text('haptics'.tr),
        value: hapticsEnabled,
        onChanged: (value) {
          setState(() => hapticsEnabled = value);
          if (value) _haptic(HapticFeedback.mediumImpact);
          unawaited(_save());
        },
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: OutlinedButton.icon(
          key: const ValueKey('testHaptics'),
          onPressed: hapticsEnabled
              ? () => _haptic(HapticFeedback.heavyImpact)
              : null,
          icon: const Icon(Icons.vibration),
          label: Text('testHaptics'.tr),
          style: OutlinedButton.styleFrom(enableFeedback: false),
        ),
      ),
      SwitchListTile(
        title: Text('autoNotesDesc'.tr),
        value: autoNotes,
        onChanged: (v) {
          setState(() {
            autoNotes = v;
            if (game?.status == 'playing') {
              if (v) {
                for (var i = 0; i < 81; i++) {
                  if (game!.board[i] == 0)
                    game!.notes[i] = SudokuEngine.candidates(
                      game!.board,
                      i,
                    ).difference(game!.excluded[i].toSet()).toList()..sort();
                }
              } else {
                for (final notes in game!.notes) {
                  notes.clear();
                }
              }
            }
          });
          _save();
        },
      ),
      SwitchListTile(
        title: Text('duplicates'.tr),
        value: highlight,
        onChanged: (v) {
          setState(() => highlight = v);
          _save();
        },
      ),
      SwitchListTile(
        title: Text('timer'.tr),
        value: showTimer,
        onChanged: (v) {
          setState(() => showTimer = v);
          _save();
        },
      ),
      SwitchListTile(
        title: Text('mistakeLimit'.tr),
        subtitle: Text('practiceNext'.tr),
        value: practice,
        onChanged: (v) {
          setState(() => practice = v);
          _save();
        },
      ),
      ListTile(
        title: Text('background'.tr),
        trailing: const Icon(Icons.palette_outlined),
        onTap: () => _pickColor(),
      ),
      ListTile(
        title: Text('newPuzzle'.tr),
        trailing: const Icon(Icons.add),
        onTap: () => _confirmNew(Difficulty.medium),
      ),
      ListTile(
        title: Text('daily'.tr),
        leading: const Icon(Icons.today),
        onTap: _daily,
      ),
      ListTile(
        title: Text('importCode'.tr),
        leading: const Icon(Icons.qr_code_scanner),
        onTap: _importPuzzle,
      ),
      ListTile(
        title: Text('privacyNotice'.tr),
        leading: const Icon(Icons.info_outline),
        onTap: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('privacyNotice'.tr),
            content: SingleChildScrollView(child: Text('privacySummary'.tr)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('close'.tr),
              ),
            ],
          ),
        ),
      ),
      if (ads.privacyRequired)
        ListTile(
          title: Text('privacy'.tr),
          leading: const Icon(Icons.privacy_tip_outlined),
          onTap: ads.showPrivacyOptions,
        ),
      ListTile(title: Text('saved'.tr), leading: const Icon(Icons.offline_pin)),
      const Divider(height: 30),
      ListTile(
        leading: const Icon(Icons.favorite_outline),
        title: Text('support'.tr),
        subtitle: Text('supportDesc'.tr),
        trailing: const Icon(Icons.chevron_right),
        onTap: _openSupport,
      ),
    ],
  );
  Future<void> _pickColor() async {
    final colors = [
      const Color(0xfff5f7f3),
      const Color(0xffd5eedf),
      const Color(0xffffe2b5),
      const Color(0xffd8e7ff),
      const Color(0xffefdbf0),
      const Color(0xffd9e9ee),
      const Color(0xfff0ceca),
      const Color(0xffdcebd4),
      const Color(0xffe0dcf8),
    ];
    var draft = boardTint;
    final color = await showModalBottomSheet<Color>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, update) {
          final value = draft.toARGB32();
          final red = (value >> 16) & 255,
              green = (value >> 8) & 255,
              blue = value & 255;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'background'.tr,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in colors)
                        Semantics(
                          button: true,
                          selected: c == draft,
                          label:
                              '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}',
                          child: InkWell(
                            onTap: () => update(() => draft = c),
                            child: Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                color: c,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: c == draft
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.black26,
                                  width: c == draft ? 3 : 1,
                                ),
                              ),
                              child: c == draft
                                  ? const Icon(
                                      Icons.check,
                                      color: Colors.black87,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        draft.withValues(alpha: .6),
                        Colors.white,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '#${(value & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}',
                      style: const TextStyle(
                        color: Colors.black87,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  for (final channel in [('R', red), ('G', green), ('B', blue)])
                    Row(
                      children: [
                        SizedBox(width: 28, child: Text(channel.$1)),
                        Expanded(
                          child: Slider(
                            value: channel.$2.toDouble(),
                            max: 255,
                            divisions: 255,
                            label: '${channel.$2}',
                            onChanged: (v) => update(() {
                              final n = v.round();
                              draft = Color.fromARGB(
                                255,
                                channel.$1 == 'R' ? n : red,
                                channel.$1 == 'G' ? n : green,
                                channel.$1 == 'B' ? n : blue,
                              );
                            }),
                          ),
                        ),
                        SizedBox(width: 32, child: Text('${channel.$2}')),
                      ],
                    ),
                  FilledButton(
                    onPressed: () => Navigator.pop(sheetContext, draft),
                    child: Text('apply'.tr),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (color != null && mounted) {
      setState(() => boardTint = color);
      await _save();
    }
  }

  void _purchaseMessage(bool success) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success ? 'supportThanks'.tr : 'purchaseFailed'.tr),
      ),
    );
  }

  Future<void> _openSupport() async {
    await supportService.initialize(onComplete: _purchaseMessage);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Obx(() {
            final products = supportService.products;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'support'.tr,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text('supportDesc'.tr),
                const SizedBox(height: 12),
                if (!supportService.available.value || products.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text('supportUnavailable'.tr),
                  )
                else
                  ...products.map(
                    (product) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(product.title),
                      subtitle: Text(product.description),
                      trailing: Text(
                        product.price,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      onTap: supportService.busy.value
                          ? null
                          : () => supportService.support(product),
                    ),
                  ),
                if (supportService.busy.value) const LinearProgressIndicator(),
              ],
            );
          }),
        ),
      ),
    );
  }

  String _time(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}
