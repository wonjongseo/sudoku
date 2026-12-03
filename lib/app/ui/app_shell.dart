import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import '../core/app_translations.dart';
import '../core/enums/difficulty.dart';
import '../data/models/game_state.dart';
import '../features/puzzle_features.dart';
import '../features/native_surfaces.dart';
import '../features/growth_progress.dart';
import 'academy_view.dart';
import '../features/release_tools.dart';
import '../services/ads/ad_service.dart';
import '../services/purchases/support_service.dart';
import '../services/storage/local_store.dart';
import '../sudoku/engine/sudoku_engine.dart';
import 'ad_test_panel.dart';
import 'game_over_view.dart';
import 'feedback_dialog.dart';
import 'practice_extras.dart';
import '../features/retention_tools.dart';
import '../features/challenge_tools.dart';
import 'challenge_extras.dart';

Map<String, Object?> _generatePuzzleInBackground(Map<String, int> args) {
  final difficulty = Difficulty.values[args['difficulty']!];
  final daily = args['daily'] == 1;
  final quick = args['quick'] == 1;
  final range = difficulty.scoreRange;
  // Keep existing UTC daily puzzles identical across app versions.
  final puzzle = quick
      ? SudokuEngine.generate(seed: args['seed']!, clues: 55)
      : daily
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
    'logicScore': daily || quick
        ? SudokuEngine.rateDifficulty(puzzle)
        : SudokuDifficultyGenerator.analyze(puzzle).score,
  };
}

enum _HintScope { selectedCell, wholeBoard }

Locale appLocale(String code) {
  final parts = code.split('_');
  return Locale(parts.first, parts.length > 1 ? parts[1] : null);
}

class AppShell extends StatefulWidget {
  const AppShell({
    required this.onTheme,
    required this.onLocale,
    this.dailyClock,
    super.key,
  });
  final ValueChanged<ThemeMode> onTheme;
  final ValueChanged<String> onLocale;
  final DateTime Function()? dailyClock;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final LocalStore store = Get.find();
  final SupportService supportService = Get.find();
  final AdService ads = Get.find();
  bool _foreground = true;
  // The difficulty picker is always the initial play screen.
  bool _showGame = false;
  bool _modal = false;
  bool _hintBusy = false;
  bool _finishing = false;
  bool _pendingFinish = false;
  int _historyLimit = 30;
  DateTime? _calendarMonth;
  late DateTime _dailyToday;
  DateTime get _dailyNow => (widget.dailyClock?.call() ?? DateTime.now()).toUtc();
  String? _loadError;
  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _canPlay =>
      _showGame &&
      !paused &&
      !_modal &&
      !_hintBusy &&
      !_finishing &&
      !generating &&
      !_switching &&
      game?.status == 'playing';
  GameState? game;
  final Map<String, GameState> _slots = {};
  bool _switching = false;
  bool _readingActions = false;
  bool _actionPending = true;
  final _surface = NativeSurfaces();
  bool get _busy => loading || generating || _modal || _hintBusy ||
      _finishing || _pendingFinish || _switching;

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
  int? _reminderMinutes;
  int _weeklyGoal = 3;
  String _recordFilter = 'classic';
  int _recordDays = 0;
  bool _soundEnabled = false;
  bool _numberFirst = false, _focusMode = false, _hideCompleted = true;
  String _handLayout = 'center', _gridStyle = 'classic';
  int? _armedNumber;
  String _numberFont = 'default';
  bool _guideSeen = false;
  final Set<String> _favorites = {};
  Timer? timer;
  String language = 'system';
  ThemeMode selectedTheme = ThemeMode.system;
  Color boardTint = const Color(0xfff5f7f3);
  final Set<int> hintedCells = {};
  late final AnimationController _mistakeAnimation;
  Timer? _mistakeNoticeTimer;
  Timer? _mistakeHapticTimer;
  GameState? _mistakeFeedbackGame;
  int? _mistakeFeedbackCell;
  bool _mistakeNoticeVisible = false;

  bool get _hasMistakeFeedback =>
      game != null && identical(game, _mistakeFeedbackGame);

  Color get _mistakeBackground => _isDark
      ? const Color(0xff51262d)
      : const Color(0xffffdfe3);
  Color get _mistakeFlash => _isDark
      ? const Color(0xff803644)
      : const Color(0xffffaeb9);
  Color get _mistakeForeground => _isDark
      ? const Color(0xffffb3bd)
      : const Color(0xffae192c);
  Color get _mistakeOutline => _isDark
      ? const Color(0xffff8998)
      : const Color(0xffd22740);

  List<Map<String, dynamic>> records = [];
  final undo = <Map<String, Object?>>[], redo = <Map<String, Object?>>[];
  @override
  void initState() {
    super.initState();
    _dailyToday = dailyUtcDate(_dailyNow);
    _mistakeAnimation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      value: 1,
    );
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ads.start());
        unawaited(supportService.initialize(onComplete: _purchaseMessage));
      }
    });
    ads.addListener(_adsChanged);
    _surface.listen(() {
      _actionPending = true;
      unawaited(_drainActions());
    });
    _restore();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_foreground) return;
      final dateChanged = _refreshDailyDate();
      final playing = tab == 0 && _canPlay;
      if (playing) {
        game!.elapsedSeconds++;
        if (game!.origin == 'timed' && game!.elapsedSeconds >= timedLimitSeconds) {
          game!.status = 'over';
          unawaited(_finish(false));
        } else if (game!.elapsedSeconds % 5 == 0) { _save(); }
      }
      if (dateChanged) unawaited(_publishSurface());
      if (!_busy) unawaited(_drainActions());
      if (dateChanged || playing) setState(() {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    _surface.dispose();
    _mistakeNoticeTimer?.cancel();
    _mistakeHapticTimer?.cancel();
    _mistakeAnimation.dispose();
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
    if (_foreground) {
      if (_refreshDailyDate() && mounted) setState(() {});
      unawaited(ads.resume());
      _actionPending = true;
      unawaited(_publishSurface());
      unawaited(_drainActions());
    }
  }

  Future<void> _restore() async {
    try {
      _loadError = null;
      final last = await store.loadGame();
      _slots
        ..clear()
        ..addAll(await store.loadSlots());
      if (last != null && last.status == 'playing') {
        _slots.putIfAbsent(LocalStore.slotFor(last), () => last);
        _adopt(_slots[LocalStore.slotFor(last)]);
      } else {
        _adopt(last);
      }
      records = await store.loadRecords();
      final prefs = await Get.find<LocalStore>().loadSettings();
      _guideSeen = prefs != null && prefs['guideSeen'] != false;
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
        _soundEnabled = prefs['soundEnabled'] == true;
        _numberFirst = prefs['numberFirst'] == true;
        _focusMode = prefs['focusMode'] == true;
        _hideCompleted = prefs['hideCompleted'] != false;
        _handLayout = ['left', 'center', 'right'].contains(prefs['handLayout']) ? prefs['handLayout'] as String : 'center';
        _gridStyle = ['classic', 'soft', 'strong'].contains(prefs['gridStyle']) ? prefs['gridStyle'] as String : 'classic';
        _numberFont = const ['default', 'mono', 'serif'].contains(prefs['numberFont'])
            ? prefs['numberFont'] as String : 'default';
        _guideSeen = prefs['guideSeen'] != false;
        _favorites..clear()..addAll((prefs['favorites'] as List? ?? const []).whereType<String>());
        _reminderMinutes = prefs['reminderMinutes'] as int?;
        _weeklyGoal = (prefs['weeklyGoal'] as int? ?? 3).clamp(1, 7);
        boardTint = Color(prefs['boardTint'] as int? ?? 0xfff5f7f3);
      }
      // Migrate the per-session rule once; changing settings cannot bypass limits.
      for (final slot in _slots.values) {
        if (slot.practiceMode == null) {
          slot.practiceMode = slot.dailyDate == null && practice;
          await store.saveGame(slot);
        }
      }
    } catch (_) {
      _loadError = 'storageError';
    }
    if (mounted) {
      setState(() => loading = false);
      if (!_guideSeen && _loadError == null && records.isEmpty && _slots.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_busy && tab == 0 && !_showGame) unawaited(_guide());
        });
      }
      unawaited(_publishSurface());
      unawaited(_drainActions());
    }
  }

  void _adopt(GameState? next) {
    game = next;
    _armedNumber = null;
    undo.clear();
    redo.clear();
    hintedCells.clear();
    _clearMistakeFeedback();
    if (next != null) {
      undo.addAll(next.undoStack.map((e) => Map<String, Object?>.from(e)));
      redo.addAll(next.redoStack.map((e) => Map<String, Object?>.from(e)));
    }
    selected = next?.selected ?? 40;
    noteMode = next?.noteMode ?? false;
    paused = next?.paused ?? false;
  }

  Future<void> _resumeSlot(String key) async {
    if (_busy || _slots[key] == null) return;
    _switching = true;
    try {
      if (!await _save() || !mounted) return;
      setState(() {
        _adopt(_slots[key]);
        _showGame = true;
        tab = 0;
      });
      await _save();
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Future<void> _publishSurface() async {
    if (!mounted || loading || _loadError != null) return;
    final today = utcDay(_dailyToday);
    final quiz = MicroPuzzle.forDay(_dailyToday);
    final normal = _slots['normal'];
    final correct = normal == null ? 0 : List.generate(81, (i) => i)
        .where((i) => normal.puzzle[i] == 0 && normal.board[i] == normal.solution[i]).length;
    final total = normal?.puzzle.where((n) => n == 0).length ?? 0;
    try {
    await _surface.publish({
      'schemaVersion': 1,
      'language': language,
      'day': today,
      'normalFilled': _slots['normal']?.board.where((n) => n != 0).length ?? 0,
      'normalCorrect': correct,
      'normalTotal': total,
      'weekCompleted': [for (var i = 6; i >= 0; i--) dailyWins(records).contains(utcDay(_dailyToday.subtract(Duration(days: i))))],
      'dailyStatus': _dayStatus(_dailyToday, dailyOutcomes(records)).name,
      'streak': dailyStreak(records, now: _dailyNow),
      'normal': _slots.containsKey('normal'),
      'daily': _slots.containsKey('daily:$today'),
      'quiz': quiz.board.join(),
      'quizAnswer': quiz.answer,
      'quizDone': await store.microSolved(today),
    });
    } catch (_) { /* A surface cache must not interrupt play. */ }
  }

  Future<void> _drainActions() async {
    if (!mounted || !_foreground || _busy || _readingActions || !_actionPending || _loadError != null) return;
    _readingActions = true;
    try {
      final action = await _surface.takeAction();
      if (action == null) {
        _actionPending = false;
        return;
      }
      if (!mounted) return;
      switch (action['route']) {
        case 'daily': await _daily(); break;
        case 'resumeNormal':
          if (_slots.containsKey('normal')) {
            await _resumeSlot('normal');
          } else {
            _returnToDifficulty();
          }
          break;
        case 'records':
          setState(() { tab = 1; _showGame = false; });
          await _save();
          break;
        case 'academy': await _academy(); break;
        case 'micro': await _micro(); break;
        case 'microAnswer':
          final day = action['day'];
          final date = day is String ? DateTime.tryParse('${day}T00:00:00Z') : null;
          if (date != null && !date.isAfter(_dailyToday) &&
              utcDay(date) == day && action['answer'] == MicroPuzzle.forDay(date).answer) {
            await store.markMicroSolved(utcDay(date));
            await _publishSurface();
          }
          break;
        case 'import': await _importPuzzle(initial: action['payload'] as String?); break;
        case 'home': _returnToDifficulty(); break;
      }
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
    } finally {
      _readingActions = false;
    }
  }

  Future<void> _academy() async {
    if (_busy) return;
    _modal = true;
    try {
      await Navigator.push<void>(context,
          MaterialPageRoute(builder: (_) => AcademyView(initialDifficulty: recommendedDifficulty(records))));
    } finally {
      _modal = false;
    }
  }

  Future<void> _guide() async {
    if (_busy) return;
    _modal = true;
    bool example = false;
    try {
      example = await Navigator.push<bool>(context,
        MaterialPageRoute(builder: (_) => const SudokuGuideView())) ?? false;
      _guideSeen = true;
      await _save();
    } finally {
      _modal = false;
    }
    if (example && mounted) await _academy();
  }

  Future<void> _variant() async {
    if (_busy) return;
    _modal = true;
    try {
      await Navigator.push<void>(context,
        MaterialPageRoute(builder: (_) => const VariantPracticeView()));
    } finally {
      _modal = false;
    }
  }

  String? _recordCode(Map<String, dynamic> record) {
    final puzzle = record['puzzle'];
    if (puzzle is! List || puzzle.length != 81 ||
        puzzle.any((v) => v is! int || v < 0 || v > 9)) return null;
    try {
      return PuzzleCode.encode(List<int>.from(puzzle),
        Difficulty.values.byName(record['difficulty'] as String));
    } catch (_) { return null; }
  }

  Future<void> _replayCode(String code) async {
    if (_busy) return;
    try {
      final parsed = await compute(PuzzleCode.decode, code);
      if (!mounted || !await _confirmReplace()) return;
      await _newGame(parsed.$2, imported: parsed.$1, replay: true);
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'invalidCode'.tr);
    }
  }

  Future<void> _backup(bool restore) async {
    if (_busy) return;
    _modal = true;
    try {
      if (!await _save() || !mounted) return;
      if (restore) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('surface_backup_restore'.tr),
            content: Text('surface_backup_merge'.tr),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('cancel'.tr)),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('apply'.tr)),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        const channel = MethodChannel('daily_sudoku/surface');
        final data = await channel.invokeMethod<Uint8List>('pickBackup');
        if (data == null || !mounted) return;
        await store.mergeBackup(utf8.decode(data));
        if (!mounted) return;
        await _restore();
        if (mounted) Get.snackbar('appTitle'.tr, 'surface_backup_done'.tr);
      } else {
        final text = await store.exportBackup();
        if (!mounted) return;
        final box = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(ShareParams(
          files: [XFile.fromData(Uint8List.fromList(utf8.encode(text)),
              mimeType: 'application/json', name: 'daily-sudoku-backup.json')],
          fileNameOverrides: const ['daily-sudoku-backup.json'],
          sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        ));
      }
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'surface_backup_failed'.tr);
    } finally {
      _modal = false;
    }
  }

  Future<void> _showFavorites() async {
    if (_busy) return;
    _modal = true;
    String? selectedCode;
    try {
      selectedCode = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) =>
          AlertDialog(
            title: Text('surface_favorites'.tr),
            content: SizedBox(width: 420, child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (_favorites.isEmpty) const Text('—'),
                for (final code in _favorites.toList())
                  ListTile(
                    title: Text(code.split(':').length == 3
                      ? code.split(':')[1].tr : '—'),
                    subtitle: Text(code.split(':').last, maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(dialogContext, code),
                    trailing: IconButton(
                      tooltip: 'surface_remove_favorite'.tr,
                      icon: const Icon(Icons.bookmark_remove_outlined),
                      onPressed: () {
                        refresh(() => _favorites.remove(code));
                        unawaited(_save());
                      },
                    ),
                  ),
              ]),
            )),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext),
              child: Text('close'.tr))],
          ),
        ),
      );
    } finally {
      _modal = false;
    }
    if (mounted) setState(() {});
    if (selectedCode != null && mounted) await _replayCode(selectedCode);
  }

  Future<void> _recordActions(Map<String, dynamic> record) async {
    if (_busy) return;
    final code = _recordCode(record);
    _modal = true;
    String? action;
    try {
      action = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min,
          children: [
            if (record['frames'] is List)
              ListTile(leading: const Icon(Icons.play_arrow),
                title: Text('replay'.tr), onTap: () => Navigator.pop(ctx, 'review')),
            if (code != null) ...[
              ListTile(leading: const Icon(Icons.refresh),
                title: Text('surface_play_again'.tr),
                onTap: () => Navigator.pop(ctx, 'retry')),
              ListTile(leading: Icon(_favorites.contains(code)
                  ? Icons.bookmark_remove_outlined : Icons.bookmark_add_outlined),
                title: Text((_favorites.contains(code)
                  ? 'surface_remove_favorite' : 'surface_favorites').tr),
                onTap: () => Navigator.pop(ctx, 'favorite')),
            ],
          ],
        )),
      );
    } finally { _modal = false; }
    if (!mounted) return;
    if (action == 'review') await _replay(record);
    if (action == 'retry' && code != null) await _replayCode(code);
    if (action == 'favorite' && code != null) {
      setState(() {
        if (!_favorites.remove(code)) _favorites.add(code);
      });
      await _save();
    }
  }

  Future<void> _challenge(String mode) async {
    if (_busy) return;
    if (_slots.containsKey(mode)) {
      await _resumeSlot(mode);
    } else {
      await _newGame(recommendedDifficulty(records), challengeOrigin: mode);
    }
  }

  Future<void> _creator() async {
    if (_busy) return;
    _modal = true;
    String? code;
    try {
      code = await Navigator.push<String>(context,
        MaterialPageRoute(builder: (_) => const PuzzleCreatorView()));
    } finally { _modal = false; }
    if (code != null && mounted) await _importPuzzle(initial: code);
  }

  Future<void> _shareCalendar(DateTime month) async {
    if (_busy) return;
    _modal = true;
    try {
      final box = context.findRenderObject() as RenderBox?;
      final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
      final days = dailyWins(records);
      final card = await calendarShareCard(month, days, 'appTitle'.tr,
        'surface_month'.tr, MaterialLocalizations.of(context).narrowWeekdays);
      if (!mounted) return;
      await SharePlus.instance.share(ShareParams(files: [card],
        text: 'Daily Sudoku · ${month.year}-${month.month.toString().padLeft(2, '0')}',
        sharePositionOrigin: origin));
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'shareFailed'.tr);
    } finally { _modal = false; }
  }

  Future<void> _quick() async {
    if (_busy) return;
    if (_slots.containsKey('quick')) {
      await _resumeSlot('quick');
    } else {
      await _newGame(Difficulty.easy, quick: true);
    }
  }

  Future<void> _micro() async {
    if (_busy) return;
    _modal = true;
    try {
      final quiz = MicroPuzzle.forDay(_dailyToday);
      final solved = await store.microSolved(quiz.day);
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => MicroQuizView(
          quiz: quiz,
          solved: solved,
          onSolved: () async {
            try {
              await store.markMicroSolved(quiz.day);
              await _publishSurface();
            } catch (_) {
              if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
            }
          },
        )),
      );
    } finally {
      _modal = false;
    }
  }


  Future<bool> _save() async {
    try {
      final writes = <Future<void>>[];
      if (game != null) {
        game!.selected = selected;
        game!.noteMode = noteMode;
        game!.paused = paused;
        if (game!.status == 'playing') {
          _slots[LocalStore.slotFor(game!)] = game!;
          writes.add(store.saveGame(game!));
        }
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
          'soundEnabled': _soundEnabled,
          'numberFirst': _numberFirst, 'focusMode': _focusMode,
          'hideCompleted': _hideCompleted, 'handLayout': _handLayout, 'gridStyle': _gridStyle,
          'numberFont': _numberFont,
          'guideSeen': _guideSeen,
          'favorites': _favorites.toList(),
          'reminderMinutes': _reminderMinutes,
          'weeklyGoal': _weeklyGoal,
          'boardTint': boardTint.toARGB32(),
        }),
      );
      await Future.wait(writes);
      unawaited(_publishSurface());
      return true;
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
      return false;
    }
  }

  Future<void> _newGame(
    Difficulty difficulty, {
    int? seed,
    String? dailyDate,
    List<int>? imported,
    bool quick = false,
    bool replay = false,
    String? challengeOrigin,
  }) async {
    if (generating || _finishing || _hintBusy || _switching) return;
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
      if (!await _save() || !mounted) return;
      final generated = imported == null
          ? await compute(_generatePuzzleInBackground, {
              'seed': actualSeed,
              'difficulty': difficulty.index,
              'daily': dailyDate == null ? 0 : 1,
              'quick': quick ? 1 : 0,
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
        origin: challengeOrigin ?? (replay ? 'replay' : quick ? 'quick' : imported != null ? 'import' : dailyDate != null ? 'daily' : 'normal'),
        practiceMode: challengeOrigin == null && dailyDate == null && practice,
      );
      _armedNumber = null;
      undo.clear();
      redo.clear();
      hintedCells.clear();
      _clearMistakeFeedback();
      paused = false;
      noteMode = false;
      selected = puzzle.indexWhere((v) => v == 0).clamp(0, 80);
      _updateNotes();
      await _save();
      if (mounted) {
        setState(() {
          tab = 0;
          _showGame = true;
        });
      }
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
    } finally {
      if (mounted) setState(() => generating = false);
    }
  }

  bool _refreshDailyDate() {
    final next = dailyUtcDate(_dailyNow);
    if (next == _dailyToday) return false;
    // Follow the current month only when the user was viewing it.
    final previousMonth = DateTime.utc(_dailyToday.year, _dailyToday.month);
    final nextMonth = DateTime.utc(next.year, next.month);
    if (_calendarMonth == previousMonth ||
        (_calendarMonth?.isAfter(nextMonth) ?? false)) {
      _calendarMonth = null;
    }
    _dailyToday = next;
    return true;
  }

  String _dailyStatusKey(DailyStatus status) => switch (status) {
    DailyStatus.available => 'dailyAvailable',
    DailyStatus.playing => 'dailyPlaying',
    DailyStatus.failed => 'dailyFailed',
    DailyStatus.completed => 'dailyCompleted',
    DailyStatus.future => 'dailyFuture',
  };

  DailyStatus _dayStatus(DateTime date, Map<String, bool> outcomes) =>
      dailyStatusFor(
        date,
        today: _dailyToday,
        outcomes: outcomes,
        activeDate: _slots.containsKey('daily:${utcDay(date)}') ? utcDay(date) : null,
      );

  Future<void> _daily() => _openDailyDate(dailyUtcDate(_dailyNow));

  Future<void> _openDailyDate(DateTime requested) async {
    if (!mounted || _busy) return;
    if (_refreshDailyDate()) setState(() {});
    final day = dailyUtcDate(requested);
    final date = utcDay(day);
    if (day.isAfter(_dailyToday)) return;
    final status = _dayStatus(day, dailyOutcomes(records));
    if (status == DailyStatus.completed) {
      await _showDailyResult(date);
      return;
    }
    if (status == DailyStatus.playing) {
      await _resumeSlot('daily:$date');
      return;
    }
    if (day.isAfter(dailyUtcDate(_dailyNow))) return;
    await _newGame(
      Difficulty.medium,
      seed: dailySeed(day),
      dailyDate: date,
    );
  }

  Future<void> _showDailyResult(String date) async {
    final matching = records
        .where((item) => item['dailyDate'] == date)
        .toList();
    final wins = matching.where((item) => item['won'] == true).toList();
    if (wins.isEmpty) return;
    final result = wins.first;
    _modal = true;
    bool? replay;
    try {
      replay = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          key: const ValueKey('dailyResultDialog'),
          scrollable: true,
          title: Text('${'daily'.tr} · $date'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('dailyCompleted'.tr),
              const SizedBox(height: 8),
              Text('${'time'.tr}: ${_time(result['seconds'] as int)}'),
              Text('${'mistakes'.tr}: ${result['mistakes']}'),
              Text('${'hints'.tr}: ${result['hints']}'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text('close'.tr),
            ),
            if (result['frames'] is List)
              FilledButton(
                key: const ValueKey('dailyResultReplay'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text('replay'.tr),
              ),
          ],
        ),
      );
    } finally {
      _modal = false;
    }
    if (replay == true && mounted) await _replay(result);
  }

  Future<bool> _confirmReplace() async {
    if (_busy) return false;
    if (!_slots.containsKey('normal')) return true;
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

  Future<void> _importPuzzle({String? initial}) async {
    if (_busy) return;
    if (initial != null && RegExp(r'^GRID1:[0-9]{81}
    String? code;
    try {
      code = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('importCode'.tr),
          content: TextFormField(
            initialValue: input,
            onChanged: (value) => input = value,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: 'puzzleCode'.tr,
              helperText: 'surface_import_help'.tr,
              helperMaxLines: 2,
            ),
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
      final parsed = await compute(PuzzleCode.decode, normalizeExternalPuzzle(code));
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
            Obx(() => !supportService.entitlementLoaded.value || supportService.bannerRemoved.value
                ? const SizedBox.shrink() : SudokuBanner(service: ads)),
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

  void _returnToDifficulty() {
    if (_busy) {
      return;
    }
    setState(() {
      tab = 0;
      _showGame = false;
    });
    // Stop the timer without discarding the saved game or its undo history.
    unawaited(_save());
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
    if (!_showGame || game == null) return _welcome();
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _returnToDifficulty();
      },
      child: game!.status == 'over' || game!.status == 'complete'
          ? _result()
          : _gameView(),
    );
  }

  Widget _gameView() {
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
        final controls = Align(
          alignment: _handLayout == 'left' ? Alignment.centerLeft : _handLayout == 'right' ? Alignment.centerRight : Alignment.center,
          child: ConstrainedBox(constraints: BoxConstraints(maxWidth: !wide && _handLayout != 'center' ? math.min(420.0, width * .87) : double.infinity),
            child: Column(mainAxisSize: MainAxisSize.min,
              children: [_toolbox(), const SizedBox(height: 8), _numberPad()])),
        );
        final playArea = Center(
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
                  if (!_focusMode || game!.origin == 'timed') inset(_gameMetrics()),
                  const SizedBox(height: 12),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (_handLayout == 'left') Expanded(child: controls) else board,
                        const SizedBox(width: 20),
                        if (_handLayout == 'left') board else Expanded(child: controls),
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
        return Stack(
          fit: StackFit.expand,
          children: [
            Focus(
              autofocus: true,
              onKeyEvent: _gameKey,
              child: playArea,
            ),
            if (_hasMistakeFeedback && _mistakeNoticeVisible && !paused)
              Positioned(
                top: 6,
                left: 12,
                right: 12,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: _mistakeNotice(),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  KeyEventResult _gameKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !_canPlay) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final nav = HardwareKeyboard.instance;
    if (nav.isControlPressed || nav.isMetaPressed) {
      if (key == LogicalKeyboardKey.keyZ) {
        unawaited(nav.isShiftPressed ? _redo() : _undo());
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyY) {
        unawaited(_redo());
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final digit = int.tryParse(event.character ?? '');
    if (digit != null && digit >= 1 && digit <= 9) {
      unawaited(_input(digit));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete) {
      unawaited(_erase());
      return KeyEventResult.handled;
    }
    final next = switch (key) {
      LogicalKeyboardKey.arrowLeft => selected % 9 > 0 ? selected - 1 : selected,
      LogicalKeyboardKey.arrowRight => selected % 9 < 8 ? selected + 1 : selected,
      LogicalKeyboardKey.arrowUp => selected >= 9 ? selected - 9 : selected,
      LogicalKeyboardKey.arrowDown => selected < 72 ? selected + 9 : selected,
      _ => -1,
    };
    if (next < 0) return KeyEventResult.ignored;
    setState(() => selected = next);
    unawaited(_save());
    return KeyEventResult.handled;
  }

  /// Four statistics always share one row, even on compact phones.
  Widget _gameMetrics() {
    final active = game!;
    final scheme = Theme.of(context).colorScheme;

    Widget metric(
      IconData icon,
      String label,
      String value, {
      Color? color,
      bool isMistakeCount = false,
    }) {
      Widget content(double pulse) => DecoratedBox(
        key: isMistakeCount ? const ValueKey('mistakeCounter') : null,
        decoration: BoxDecoration(
          color: isMistakeCount && active.mistakes > 0
              ? Color.lerp(_mistakeBackground, _mistakeFlash, pulse)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: color ?? scheme.primary),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Transform.scale(
                scale: 1 + pulse * .12,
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
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(fontSize: 11, color: color),
              ),
            ),
          ],
        ),
      );

      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Semantics(
            label: '$label: $value',
            excludeSemantics: true,
            child: Tooltip(
              message: '$label: $value',
              child: isMistakeCount
                  ? AnimatedBuilder(
                      animation: _mistakeAnimation,
                      builder: (_, _) => content(
                        _hasMistakeFeedback ? 1 - _mistakeAnimation.value : 0,
                      ),
                    )
                  : content(0),
            ),
          ),
        ),
      );
    }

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
            if (showTimer || active.origin == 'timed')
              metric(
                Icons.timer_outlined,
                'time'.tr,
                _time(active.origin == 'timed' ? (timedLimitSeconds - active.elapsedSeconds).clamp(0, timedLimitSeconds) : active.elapsedSeconds),
              ),
            metric(
              active.mistakes > 0 ? Icons.heart_broken : Icons.favorite_border,
              'mistakes'.tr,
              '${active.mistakes}/${active.practiceMode == true ? '∞' : '3'}',
              color: active.mistakes > 0 ? _mistakeForeground : null,
              isMistakeCount: true,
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
    final today = utcDay(_dailyToday);
    final status = _dayStatus(_dailyToday, dailyOutcomes(records));
    final done = status == DailyStatus.completed;
    final dailyLabel = switch (status) {
      DailyStatus.completed => 'todayDone'.tr,
      DailyStatus.playing => '${'daily'.tr} · ${'continue'.tr}',
      DailyStatus.failed => '${'daily'.tr} · ${'retry'.tr}',
      _ => 'daily'.tr,
    };
    final continuing = _slots['normal'] ??
        (game?.status == 'playing' ? _slots[LocalStore.slotFor(game!)] : null);
    final hasGame = continuing != null;
    final theme = Theme.of(context);

    // Keep all labels readable within their allocated width in every locale.
    Widget fitText(String text, TextStyle? style) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(text, maxLines: 1, style: style),
    );

    Widget surface({
      required Color color,
      required Widget child,
      required VoidCallback? onTap,
      Key? key,
      Color? borderColor,
    }) => Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: borderColor == null
            ? BorderSide.none
            : BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: key,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: child,
        ),
      ),
    );

    Widget header() => Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.grid_3x3, color: scheme.onPrimaryContainer),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: fitText(
            'appTitle'.tr,
            theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        IconButton(
          tooltip: 'surface_academy'.tr,
          onPressed: _academy,
          icon: const Icon(Icons.school_outlined),
        ),
        PopupMenuButton<String>(
          tooltip: 'surface_more'.tr,
          icon: const Icon(Icons.extension_outlined),
          onSelected: (option) {
            if (option == 'quick') {
              unawaited(_quick());
            } else if (option == 'variant') {
              unawaited(_variant());
            } else if (option == 'favorites') {
              unawaited(_showFavorites());
            } else if (option == 'endless' || option == 'timed') {
              unawaited(_challenge(option));
            } else if (option == 'smart') {
              unawaited(_confirmNew(recommendedDifficulty(records)));
            } else if (option == 'creator') {
              unawaited(_creator());
            } else if (option == 'guide') {
              unawaited(_guide());
            } else {
              unawaited(_micro());
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(value: 'micro', child: Text('surface_mini'.tr)),
            PopupMenuItem(value: 'quick', child: Text('surface_quick'.tr)),
            PopupMenuItem(value: 'variant', child: Text('surface_variant'.tr)),
            PopupMenuItem(value: 'favorites', child: Text('surface_favorites'.tr)),
            PopupMenuItem(value: 'guide', child: Text('surface_guide'.tr)),
            PopupMenuItem(value: 'endless', child: Text('surface_endless'.tr)),
            PopupMenuItem(value: 'timed', child: Text('surface_timed'.tr)),
            PopupMenuItem(value: 'smart', child: Text('surface_smart'.tr)),
            PopupMenuItem(value: 'creator', child: Text('surface_creator'.tr)),
          ],
        ),
      ],
    );

    Widget continueGame() => surface(
      key: const ValueKey('continueGame'),
      color: scheme.primaryContainer,
      onTap: () => _resumeSlot(LocalStore.slotFor(continuing!)),
      child: Row(
        children: [
          Icon(
            Icons.play_circle_fill_rounded,
            color: scheme.onPrimaryContainer,
            size: 29,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: fitText(
                    'continue'.tr,
                    theme.textTheme.titleMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Flexible(
                  child: fitText(
                    [
                      _difficultyLabel(continuing!.difficulty),
                      if (showTimer) _time(continuing!.elapsedSeconds),
                      if (continuing!.dailyDate != null) 'daily'.tr,
                      if (continuing?.origin == 'quick') 'surface_quick_short'.tr,
                    ].join(' · '),
                    theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: scheme.onPrimaryContainer),
        ],
      ),
    );

    Widget difficultyHeading() => Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 6,
          child: fitText(
            'chooseDifficulty'.tr,
            theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 5,
          child: Tooltip(
            message: 'importCode'.tr,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const ValueKey('homeImportPuzzle'),
                borderRadius: BorderRadius.circular(10),
                onTap: _importPuzzle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(
                        Icons.qr_code_scanner,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: fitText(
                          'importCode'.tr,
                          theme.textTheme.labelLarge?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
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
      ],
    );

    Widget difficultyIcon(int level) => SizedBox(
      width: 25,
      height: 25,
      child: Column(
        children: [
          for (var row = 0; row < 2; row++) ...[
            if (row > 0) const SizedBox(height: 3),
            Expanded(
              child: Row(
                children: [
                  for (var col = 0; col < 2; col++) ...[
                    if (col > 0) const SizedBox(width: 3),
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(
                            alpha: row * 2 + col <= level ? 1 : .2,
                          ),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );

    Widget difficultyCard(Difficulty difficulty) => surface(
      key: ValueKey('difficulty-${difficulty.name}'),
      color: Color.alphaBlend(
        scheme.primary.withValues(alpha: .08 + difficulty.index * .07),
        scheme.surface,
      ),
      onTap: () => _confirmNew(difficulty),
      child: Row(
        children: [
          difficultyIcon(difficulty.index),
          const SizedBox(width: 8),
          Expanded(
            child: fitText(
              _difficultyLabel(difficulty),
              theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
          ),
          Icon(Icons.chevron_right, size: 18, color: scheme.primary),
        ],
      ),
    );

    Widget difficultyGrid(double gap) => Column(
      key: const ValueKey('difficultyGrid'),
      children: [
        for (var row = 0; row < 2; row++) ...[
          if (row > 0) SizedBox(height: gap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: difficultyCard(Difficulty.values[row * 2])),
                SizedBox(width: gap),
                Expanded(
                  child: difficultyCard(Difficulty.values[row * 2 + 1]),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    Widget dailyChallenge() => Tooltip(
      message: '$today · ${'dailyTag'.tr} · ${'streak'.tr}: ${dailyStreak(records, now: _dailyNow)}',
      child: surface(
        key: const ValueKey('homeDailyChallenge'),
        color: scheme.surface,
        borderColor: scheme.outlineVariant,
        onTap: _daily,
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle : Icons.calendar_today_outlined,
              size: 21,
              color: scheme.primary,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: fitText(
                      dailyLabel,
                      theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Flexible(
                    child: fitText(
                      '$today · UTC',
                      theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (dailyStreak(records, now: _dailyNow) > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.local_fire_department_rounded, size: 17, color: scheme.primary),
                  Text('${dailyStreak(records, now: _dailyNow)}'),
                ]),
              ),
            Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, bounds) {
        // Constraints here already exclude the SafeArea, actual banner and
        // navigation bar. Fit the home content to the remaining height.
        final landscape = bounds.maxWidth >= 600 && bounds.maxHeight < 440;
        final compact = bounds.maxHeight < 440;
        final gap = compact ? 6.0 : 10.0;
        final headerHeight = compact ? 40.0 : 48.0;
        final continueHeight = compact ? 56.0 : 70.0;
        final dailyHeight = compact ? 48.0 : 56.0;
        const headingHeight = 44.0;
        const minCardHeight = 48.0;
        final padding = EdgeInsets.symmetric(
          horizontal: bounds.maxWidth < 360 ? 12 : 18,
          vertical: compact ? 6 : 14,
        );
        final available = (bounds.maxHeight - padding.vertical).clamp(
          0.0,
          double.infinity,
        );
        final sideHeight =
            headerHeight + dailyHeight + gap +
            (hasGame ? continueHeight + gap : 0.0);
        final gridMinHeight = minCardHeight * 2 + gap;
        final minimum = landscape
            ? (sideHeight > headingHeight + gap + gridMinHeight
                ? sideHeight
                : headingHeight + gap + gridMinHeight)
            : sideHeight + headingHeight + gridMinHeight + gap * 3;
        final preferred = landscape ? 270.0 : (hasGame ? 480.0 : 410.0);
        final height = available.clamp(minimum, preferred).toDouble();

        Widget controls() => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: headerHeight, child: header()),
            if (hasGame) ...[
              SizedBox(height: gap),
              SizedBox(height: continueHeight, child: continueGame()),
            ],
            SizedBox(height: gap),
            SizedBox(height: dailyHeight, child: dailyChallenge()),
          ],
        );

        Widget picker() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: headingHeight, child: difficultyHeading()),
            SizedBox(height: gap),
            Expanded(child: difficultyGrid(gap)),
          ],
        );

        final content = Center(
          child: Padding(
            padding: padding,
            child: ConstrainedBox(
              key: const ValueKey('difficultyHome'),
              constraints: BoxConstraints(maxWidth: landscape ? 900 : 520),
              child: SizedBox(
                height: height,
                child: landscape
                    ? Row(
                        children: [
                          Expanded(flex: 4, child: controls()),
                          const SizedBox(width: 20),
                          Expanded(flex: 5, child: picker()),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(height: headerHeight, child: header()),
                          if (hasGame) ...[
                            SizedBox(height: gap),
                            SizedBox(
                              height: continueHeight,
                              child: continueGame(),
                            ),
                          ],
                          SizedBox(height: gap),
                          Expanded(child: picker()),
                          SizedBox(height: gap),
                          SizedBox(height: dailyHeight, child: dailyChallenge()),
                        ],
                      ),
              ),
            ),
          ),
        );

        // Only if an unusually short split-screen leaves less room than
        // minimum touch targets, allow an accessibility fallback.
        if (available < minimum) {
          return SingleChildScrollView(child: content);
        }
        return content;
      },
    );
  }

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 3),
    child: Row(
      children: [
        IconButton(
          key: const ValueKey('backToDifficulty'),
          onPressed: _returnToDifficulty,
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'backToDifficulty'.tr,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                switch (game?.origin) {
                  'quick' => 'surface_quick_short'.tr,
                  'endless' => 'surface_endless'.tr,
                  'timed' => 'surface_timed'.tr,
                  _ => (game?.dailyDate != null ? 'daily' : 'play').tr,
                },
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
            for (final key in ['daily', 'replay', 'puzzleCode', 'importCode', 'surface_focus'])
              PopupMenuItem(value: key, child: Text(key.tr)),
          ],
          onSelected: (value) {
            if (value == 'daily') _daily();
            if (value == 'replay') _replay();
            if (value == 'puzzleCode') _showCode();
            if (value == 'importCode') _importPuzzle();
            if (value == 'surface_focus') { setState(() => _focusMode = !_focusMode); unawaited(_save()); }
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

  void _startMistakeFeedback(int index) {
    _mistakeNoticeTimer?.cancel();
    _mistakeHapticTimer?.cancel();
    final active = game!;
    _mistakeFeedbackGame = active;
    _mistakeFeedbackCell = index;
    _mistakeNoticeVisible = true;
    if (MediaQuery.of(context).disableAnimations) {
      _mistakeAnimation.value = 1;
    } else {
      _mistakeAnimation.forward(from: 0);
    }
    // Error-specific double heavy impact, still respecting the preference.
    _haptic(HapticFeedback.heavyImpact);
    if (hapticsEnabled) {
      _mistakeHapticTimer = Timer(const Duration(milliseconds: 90), () {
        if (mounted && _foreground && identical(game, active)) {
          _haptic(HapticFeedback.heavyImpact);
        }
      });
    }
    _mistakeNoticeTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() => _mistakeNoticeVisible = false);
    });
  }

  void _clearMistakeFeedback() {
    _mistakeNoticeTimer?.cancel();
    _mistakeNoticeTimer = null;
    _mistakeHapticTimer?.cancel();
    _mistakeHapticTimer = null;
    _mistakeFeedbackGame = null;
    _mistakeFeedbackCell = null;
    _mistakeNoticeVisible = false;
    _mistakeAnimation.value = 1;
  }

  Widget _mistakeNotice() {
    final active = game!;
    final message = active.practiceMode == true
        ? 'mistakePracticeNotice'.tr
        : 'mistakeChancesNotice'.trParams({
            'count': (3 - active.mistakes).clamp(0, 3).toString(),
          });
    return Semantics(
      liveRegion: true,
      child: Material(
        key: const ValueKey('mistakeNotice'),
        color: _mistakeBackground,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: _mistakeOutline),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 20, color: _mistakeForeground),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  message,
                  style: TextStyle(
                    color: _mistakeForeground,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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
        final bg = invalid
            ? _mistakeBackground
            : hintedCells.contains(i)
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
        Widget cell(double progress) => Container(
          key: ValueKey('sudokuCell-$i'),
          // Paint a full outline over the unchanged board grid. A
          // foreground decoration does not shift text or notes on selection.
          foregroundDecoration: invalid || i == selected
              ? BoxDecoration(
                  border: Border.all(
                    color: invalid ? _mistakeOutline : _selectionOutline,
                    width: invalid ? (i == selected ? 3.0 : 1.8) : 2.5,
                  ),
                )
              : null,
          decoration: BoxDecoration(
            color: invalid
                ? Color.lerp(bg, _mistakeFlash, 1 - progress)
                : bg,
            border: Border(
              right: BorderSide(
                color: _isDark
                    ? (col == 2 || col == 5
                          ? const Color(0xff8b98a8)
                          : const Color(0xff343b46))
                    : (col == 2 || col == 5
                          ? const Color(0xff697788)
                          : const Color(0xffcbd2da)),
                width: gridLineWidth(_gridStyle, col == 2 || col == 5),
              ),
              bottom: BorderSide(
                color: _isDark
                    ? (row == 2 || row == 5
                          ? const Color(0xff8b98a8)
                          : const Color(0xff343b46))
                    : (row == 2 || row == 5
                          ? const Color(0xff697788)
                          : const Color(0xffcbd2da)),
                width: gridLineWidth(_gridStyle, row == 2 || row == 5),
              ),
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: value == 0
                    ? _notesGrid(notes, side)
                    : Transform.translate(
                        // Shake the number, not the grid, so cells do not
                        // move their hit targets or cover adjacent cells.
                        offset: Offset(
                          invalid
                              ? math.sin(progress * math.pi * 6) *
                                  (1 - progress) * 4
                              : 0,
                          0,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$value',
                            style: TextStyle(
                              fontFamily: switch (_numberFont) {
                                'mono' => 'monospace', 'serif' => 'serif', _ => null,
                              },
                              fontSize: ((side - 4) / 9 * .61)
                                  .clamp(16.0, 32.0),
                              fontWeight: invalid || game!.puzzle[i] != 0
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: invalid
                                  ? _mistakeForeground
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
                              decorationColor: invalid
                                  ? _mistakeForeground
                                  : null,
                            ),
                          ),
                        ),
                      ),
              ),
              if (invalid)
                Positioned(
                  right: 2,
                  top: 2,
                  child: ExcludeSemantics(
                    child: Icon(
                      Icons.close_rounded,
                      key: ValueKey('wrongCellMark-$i'),
                      size: (side / 9 * .22).clamp(7.0, 11.0),
                      color: _mistakeForeground,
                    ),
                  ),
                ),
            ],
          ),
        );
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
              final armed = _armedNumber;
              if (_numberFirst && armed != null && game!.puzzle[i] == 0 && (noteMode ? game!.board[i] == 0 : game!.board[i] != armed) && (!_hideCompleted || noteMode || !numberComplete(game!.board, game!.solution, armed))) {
                unawaited(_input(armed));
              } else { unawaited(_save()); }
            },
            child: invalid &&
                    _hasMistakeFeedback &&
                    _mistakeFeedbackCell == i
                ? AnimatedBuilder(
                    animation: _mistakeAnimation,
                    builder: (_, _) => cell(_mistakeAnimation.value),
                  )
                : cell(1),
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
              selected: _numberFirst ? _armedNumber == n : game!.board[selected] == n,
              child: SizedBox(
                height: 55,
                child: FilledButton.tonal(
                  onPressed: !_canPlay || (_hideCompleted && !noteMode && counts[n] >= 9)
                      ? null
                      : () {
                          if (_numberFirst) { setState(() => _armedNumber = _armedNumber == n ? null : n); }
                          else { unawaited(_input(n)); }
                        },
                  style: FilledButton.styleFrom(
                    enableFeedback: false,
                    backgroundColor: (_numberFirst ? _armedNumber == n : game!.board[selected] == n)
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    foregroundColor: (_numberFirst ? _armedNumber == n : game!.board[selected] == n)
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
    if (_soundEnabled) {
      unawaited(playGameSound(noteMode ? 'note' : number == game!.solution[selected] ? 'correct' : 'wrong'));
    }
    _snapshot(index: selected, value: number, note: noteMode);
    game!.recordAction({
      'type': noteMode ? 'note' : 'entry',
      'index': selected,
      'value': number,
      'wrong': !noteMode && number != game!.solution[selected],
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
        _startMistakeFeedback(selected);
      } else {
        if (_hasMistakeFeedback && _mistakeFeedbackCell == selected) {
          _clearMistakeFeedback();
        }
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
    _clearMistakeFeedback();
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
    if (_hasMistakeFeedback && _mistakeFeedbackCell == selected) {
      _clearMistakeFeedback();
    }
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
    // Freeze the user's selected cell before any dialog/ad awaits.
    final target = selected;
    setState(() => _hintBusy = true);
    try {
      if (List.generate(81, (i) => i).any(
        (i) => active.board[i] != 0 && active.board[i] != active.solution[i],
      )) {
        Get.snackbar('hint'.tr, 'fixMistakes'.tr);
        return;
      }
      if (target < 0 ||
          target >= 81 ||
          active.puzzle[target] != 0 ||
          active.board[target] != 0) {
        Get.snackbar('hint'.tr, 'selectEmptyCell'.tr);
        return;
      }
      final candidate = SudokuEngine.findHintForCell(
        active.board,
        target,
        excluded: active.excluded,
      );
      // If direct logic cannot explain the selected digit, reveal only
      // that digit from the already verified unique solution.
      final cellHint = candidate?.value == active.solution[target]
          ? candidate
          : null;
      final logicalHint = SudokuEngine.findExtendedHint(
        active.board,
        excluded: active.excluded,
      );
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
      final scope = await Get.dialog<_HintScope>(
        AlertDialog(
          title: Text('selectedCellHint'.tr),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'R${target ~/ 9 + 1}C${target % 9 + 1}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text('hintConfirm'.tr),
              if (logicalHint != null) ...[
                const SizedBox(height: 12),
                Text('logicalHintOtherCell'.tr),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back<_HintScope>(),
              child: Text('cancel'.tr),
            ),
            if (logicalHint != null)
              TextButton(
                onPressed: () => Get.back(result: _HintScope.wholeBoard),
                child: Text('logicalHint'.tr),
              ),
            FilledButton(
              key: const ValueKey('revealSelectedCellHint'),
              onPressed: () => Get.back(result: _HintScope.selectedCell),
              child: Text('selectedCellHint'.tr),
            ),
          ],
        ),
      );
      if (scope == null || !mounted || !identical(game, active)) return;
      final useLogicalHint = scope == _HintScope.wholeBoard;
      if (useLogicalHint && logicalHint == null) return;
      final hint = useLogicalHint ? logicalHint : cellHint;
      if (active.board[target] != 0 || !active.consumeHint()) return;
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
      final cells = hint?.cells ?? [target];
      final value = hint?.value ?? active.solution[target];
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
          title: Text(
            (useLogicalHint ? 'logicalHint' : 'selectedCellHint').tr,
          ),
          content: HintExplanation(explanation: (hint?.explanationKey ?? 'selectedCellReveal').tr,
            location: '${'hintCells'.tr}: ${cells.map((i) => 'R${i ~/ 9 + 1}C${i % 9 + 1}').join(', ')}',
            answer: description),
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
        // Default scope is strictly tied to the frozen target; only the
        // explicitly requested whole-board hint may change selection.
        selected = useLogicalHint ? cells.first : target;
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
      final previousBest = personalBest(records, active.difficulty.name, active.origin);
      final newBest = won && active.practiceMode != true && (previousBest == null || active.elapsedSeconds < previousBest);
      await store.finishGame(active, {
        'personalBest': newBest,
        'wrongEntries': [for (final action in active.actionHistory) if (action['wrong'] == true) action['index']],
        'won': won,
        'difficulty': active.difficulty.name,
        'seconds': active.elapsedSeconds,
        'logicScore': active.logicScore,
        'mistakes': active.mistakes,
        'hints': active.hints,
        'date': DateTime.now().toUtc().toIso8601String(),
        'dailyDate': active.dailyDate,
        'origin': active.origin,
        'practiceMode': active.practiceMode,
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
      if (_soundEnabled) unawaited(playGameSound(won ? 'win' : 'lose'));
      _slots.remove(LocalStore.slotFor(active));
      records = await store.loadRecords();
      unawaited(_publishSurface());
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
    } finally {
      _finishing = false;
      if (mounted) setState(() {});
    }
  }

  Widget _result() {
    if (game!.status == 'over') {
      return GameOverView(
        key: ObjectKey(game!),
        difficulty: _difficultyLabel(game!.difficulty),
        elapsed: _time(game!.elapsedSeconds),
        mistakes: game!.mistakes,
        hints: game!.hints,
        saving: _finishing,
        onTryAgain: _finishing || _pendingFinish ? null : _returnToDifficulty,
        onShare: _shareResult,
        onReplay: _finishing ? null : () => _replay(),
        onPuzzleCode: _finishing ? null : _showCode,
        onRecords: () => setState(() => tab = 1),
        onRetrySave: _pendingFinish && !_finishing
            ? () => _finish(false)
            : null,
      );
    }
    return _completedResult();
  }

  Widget _completedResult() => Center(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(key: ObjectKey(game!), tween: Tween(begin: .75, end: 1),
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 500),
              curve: Curves.easeOutBack, builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
              child: Icon(game!.mistakes == 0 && game!.hints == 0 ? Icons.workspace_premium : Icons.emoji_events,
                size: 70, color: Theme.of(context).colorScheme.primary)),
            if (records.isNotEmpty && records.first['personalBest'] == true && records.first['puzzle'] is List && listEqualsInt(records.first['puzzle'], game!.puzzle))
              Text('surface_new_best'.tr, style: Theme.of(context).textTheme.titleLarge),
            if (game!.origin == 'endless') Text('${'surface_endless'.tr}: ${endlessRun(records)}'),
            const SizedBox(height: 12),
            Text(
              'completed'.tr,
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
              onPressed: _finishing || _pendingFinish
                  ? null
                  : game!.origin == 'endless' ? () => _challenge('endless') : _returnToDifficulty,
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
    XFile? card;
    try {
      card = await _resultCard();
    } catch (_) {
      // The existing text share still works if rasterization is unavailable.
    }
    if (!mounted) return;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          files: card == null ? null : [card],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'shareFailed'.tr);
    }
  }

  Future<XFile> _resultCard() async {
    final active = game!;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final bounds = const Rect.fromLTWH(0, 0, 720, 440);
    canvas.drawRect(bounds, Paint()..color = const Color(0xff123f3a));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(28, 28, 664, 384), const Radius.circular(32)),
      Paint()..color = const Color(0xffe4f3eb));
    void line(String text, double y, double size, FontWeight weight) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: TextStyle(color: const Color(0xff123f3a), fontSize: size, fontWeight: weight)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 600);
      painter.paint(canvas, Offset((720 - painter.width) / 2, y));
      painter.dispose();
    }
    line('appTitle'.tr, 70, 35, FontWeight.w800);
    line(active.status == 'complete' ? 'surface_completed'.tr : 'gameOver'.tr, 132, 40, FontWeight.w800);
    line(_difficultyLabel(active.difficulty), 203, 27, FontWeight.w600);
    line(_time(active.elapsedSeconds), 243, 62, FontWeight.w900);
    line('${'mistakes'.tr}: ${active.mistakes}   ·   ${'hints'.tr}: ${active.hints}', 337, 26, FontWeight.w600);
    final picture = recorder.endRecording();
    final image = await picture.toImage(720, 440);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('Image encoding failed');
      return XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png', name: 'daily-sudoku-result.png');
    } finally {
      image.dispose();
      picture.dispose();
    }
  }

  Widget _history() {
    final items = records.where((r) => matchesRecordFilter(r, _recordFilter) &&
      withinRecordPeriod(r, _recordDays, _dailyNow)).toList();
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
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _recordFilter,
          decoration: InputDecoration(labelText: 'surface_filter'.tr),
          items: [
            for (final item in [
              ('classic', 'surface_classic'.tr),
              ('all', 'surface_all'.tr),
              ('daily', 'daily'.tr),
              ('normal', 'surface_normal'.tr),
              ('quick', 'surface_quick_short'.tr),
              ('endless', 'surface_endless'.tr), ('timed', 'surface_timed'.tr),
              ('import', 'importCode'.tr),
              ('replay', 'surface_replay_origin'.tr),
              ('practice', 'surface_practice'.tr),
              ('clean', 'surface_clean'.tr),
              ('noHint', 'surface_no_hint'.tr),
              for (final d in Difficulty.values) (d.name, _difficultyLabel(d)),
            ]) DropdownMenuItem(value: item.$1, child: Text(item.$2)),
          ],
          onChanged: (value) {
            if (value != null) setState(() { _recordFilter = value; _historyLimit = 30; });
          },
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 6, children: [
          for (final period in [(0, 'surface_all_time'), (1, 'surface_today_period'),
            (7, 'surface_7_days'), (30, 'surface_30_days')])
            ChoiceChip(label: Text(period.$2.tr), selected: _recordDays == period.$1,
              onSelected: (_) => setState(() { _recordDays = period.$1; _historyLimit = 30; })),
        ]),
        Text('${'surface_total_time'.tr}: ${_time(items.fold<int>(0, (n, r) => n + (r['seconds'] as int)))}'),
        ChallengeStats(records: items, now: _dailyToday),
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
            _stat('${dailyStreak(records, now: _dailyToday)}', 'streak'.tr),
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
        _calendar(records),
        const SizedBox(height: 12),
        _achievementCard(),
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
                subtitle: Text([
                  '${DateTime.parse(e['date']).toLocal()}',
                  if (e['origin'] == 'quick') 'surface_quick_short'.tr,
                  if (e['origin'] == 'import') 'importCode'.tr,
                  if (e['origin'] == 'replay') 'surface_replay_origin'.tr,
                  if (e['dailyDate'] != null) 'daily'.tr,
                  if (e['practiceMode'] == true) 'surface_practice'.tr,
                ].join(' · ')),
                trailing: Text('${'mistakes'.tr} ${e['mistakes']}'),
                onTap: e['frames'] is List || _recordCode(e) != null
                    ? () => _recordActions(e) : null,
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
  Widget _achievementCard() {
    final stats = GrowthProgress(records, _dailyToday);
    final weekStart = _dailyToday.subtract(Duration(days: _dailyToday.weekday - 1));
    final thisWeek = stats.dailyDates.where((d) => d.compareTo(utcDay(weekStart)) >= 0).length;
    final monthGoal = (stats.monthTotal * .8).ceil();
    final seasonal = _dailyToday.month == 12 || _dailyToday.month == 1;
    final seasonStart = DateTime.utc(_dailyToday.month == 12 ? _dailyToday.year : _dailyToday.year - 1, 12);
    final seasonWins = <String>{for (final r in records) if (r['won'] == true && r['mistakes'] == 0 && r['dailyDate'] is String && stats.dailyDates.contains(r['dailyDate']) && (r['dailyDate'] as String).compareTo(utcDay(seasonStart)) >= 0) r['dailyDate'] as String};
    final badges = [
      ('first', Icons.emoji_events, 'surface_first'.tr),
      ('clean', Icons.check_circle, 'surface_clean'.tr),
      ('noHint', Icons.lightbulb_outline, 'surface_no_hint'.tr),
      ('three', Icons.local_fire_department, 'surface_three'.tr),
      ('seven', Icons.auto_awesome, 'surface_seven'.tr),
      ('expert', Icons.workspace_premium, 'surface_expert'.tr),
      ('monthComplete', Icons.calendar_month, 'surface_month_complete'.tr),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('surface_achievements'.tr, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text('${'surface_month'.tr} · ${stats.month}/${stats.monthTotal}'),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: stats.month / stats.monthTotal),
          const SizedBox(height: 12),
          Text('${'surface_week'.tr} · ${stats.week}/$_weeklyGoal'),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: (stats.week / _weeklyGoal).clamp(0.0, 1.0).toDouble()),
          Wrap(spacing: 8, children: [
            for (final goal in [3, 5, 7]) ChoiceChip(
              label: Text('$goal'), selected: _weeklyGoal == goal,
              onSelected: (_) { setState(() => _weeklyGoal = goal); unawaited(_save()); },
            ),
          ]),
          const SizedBox(height: 8),
          Text('${'surface_week_challenge'.tr} · $thisWeek/$_weeklyGoal'),
          LinearProgressIndicator(value: (thisWeek / _weeklyGoal).clamp(0.0, 1.0)),
          if (thisWeek >= _weeklyGoal) Text('surface_goal_done'.tr),
          const SizedBox(height: 8),
          Text('${'surface_month_challenge'.tr} · ${stats.month}/$monthGoal'),
          LinearProgressIndicator(value: (stats.month / monthGoal).clamp(0.0, 1.0)),
          if (stats.month >= monthGoal) Text('surface_goal_done'.tr),
          if (seasonal) ...[
            const SizedBox(height: 8),
            Text('${'surface_season_goal'.tr} · ${seasonWins.length}/10'),
            LinearProgressIndicator(value: (seasonWins.length / 10).clamp(0.0, 1.0)),
            if (seasonWins.length >= 10) Text('surface_goal_done'.tr),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final badge in badges)
              Chip(
                avatar: Icon(stats.achievements.contains(badge.$1) ? badge.$2 : Icons.lock_outline, size: 16),
                label: Text(badge.$3),
                backgroundColor: stats.achievements.contains(badge.$1)
                  ? Theme.of(context).colorScheme.primaryContainer : null,
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _calendar(List<Map<String, dynamic>> items) {
    final current = _dailyToday;
    final currentMonth = DateTime.utc(current.year, current.month);
    final now = _calendarMonth ?? currentMonth;
    final days = DateTime.utc(now.year, now.month + 1, 0).day;
    final offset = DateTime.utc(now.year, now.month, 1).weekday - 1;
    final outcomes = dailyOutcomes(items);
    final scheme = Theme.of(context).colorScheme;
    final weekdays = MaterialLocalizations.of(context).narrowWeekdays;
    final busy = generating || _finishing || _hintBusy || _modal;

    IconData? statusIcon(DailyStatus status) => switch (status) {
      DailyStatus.completed => Icons.check,
      DailyStatus.failed => Icons.close,
      DailyStatus.playing => Icons.play_arrow,
      _ => null,
    };
    Color statusBackground(DailyStatus status) => switch (status) {
      DailyStatus.completed => scheme.primaryContainer,
      DailyStatus.failed => scheme.errorContainer,
      DailyStatus.playing => scheme.secondaryContainer,
      _ => Colors.transparent,
    };
    Color statusForeground(DailyStatus status) => switch (status) {
      DailyStatus.completed => scheme.onPrimaryContainer,
      DailyStatus.failed => scheme.onErrorContainer,
      DailyStatus.playing => scheme.onSecondaryContainer,
      DailyStatus.future => scheme.onSurfaceVariant.withValues(alpha: .45),
      _ => scheme.onSurface,
    };

    return Card(
      key: const ValueKey('dailyCalendar'),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'previousMonth'.tr,
                  onPressed: () => setState(
                    () => _calendarMonth = DateTime.utc(now.year, now.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Flexible(
                  child: Text(
                    '${now.year}-${now.month.toString().padLeft(2, '0')}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: 'nextMonth'.tr,
                  onPressed: !now.isBefore(currentMonth)
                      ? null
                      : () => setState(
                          () => _calendarMonth = DateTime.utc(
                            now.year, now.month + 1,
                          ),
                        ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            TextButton.icon(onPressed: busy ? null : () => _shareCalendar(now), icon: const Icon(Icons.share_outlined), label: Text('share'.tr)),
            Text(
              'dailyCalendarHelp'.tr,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Text(
                      weekdays[(i + 1) % 7],
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 7,
              children: List.generate(days + offset, (i) {
                if (i < offset) return const SizedBox.shrink();
                final day = i - offset + 1;
                final date = DateTime.utc(now.year, now.month, day);
                final key = utcDay(date);
                final status = _dayStatus(date, outcomes);
                final enabled = status != DailyStatus.future && !busy;
                final today = date == current;
                final glyph = statusIcon(status);
                final label = '$key · ${_dailyStatusKey(status).tr}';
                return Padding(
                  padding: const EdgeInsets.all(2),
                  child: Semantics(
                    label: label,
                    button: enabled,
                    enabled: enabled,
                    excludeSemantics: true,
                    onTap: enabled ? () => _openDailyDate(date) : null,
                    child: Material(
                      color: statusBackground(status),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                        side: today
                            ? BorderSide(color: scheme.primary, width: 1.7)
                            : BorderSide.none,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: ValueKey('daily-day-$key'),
                        onTap: enabled ? () => _openDailyDate(date) : null,
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$day',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: today || glyph != null
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                    color: statusForeground(status),
                                  ),
                                ),
                                if (glyph != null)
                                  Icon(
                                    glyph,
                                    size: 12,
                                    color: statusForeground(status),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                for (final status in [
                  DailyStatus.completed,
                  DailyStatus.failed,
                  DailyStatus.playing,
                  DailyStatus.available,
                ])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        statusIcon(status) ?? Icons.circle_outlined,
                        size: 14,
                        color: status == DailyStatus.failed
                            ? scheme.error
                            : scheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _dailyStatusKey(status).tr,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reminder(bool enabled) async {
    if (_busy) return;
    _modal = true;
    try {
      int? minutes;
      if (enabled) {
        final current = _reminderMinutes ?? 9 * 60;
        final time = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
        );
        if (time == null || !mounted) return;
        minutes = time.hour * 60 + time.minute;
      }
      final applied = await _surface.setReminder(minutes);
      if (!mounted) return;
      if (applied) {
        setState(() => _reminderMinutes = minutes);
        await _save();
      } else {
        Get.snackbar('appTitle'.tr, 'surface_permission'.tr);
      }
    } finally {
      _modal = false;
    }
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
                ? AppTranslations.resolveLocale(WidgetsBinding.instance.platformDispatcher.locales)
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
        secondary: const Icon(Icons.volume_up_outlined),
        title: Text('surface_sound'.tr), value: _soundEnabled,
        onChanged: (v) { setState(() => _soundEnabled = v); unawaited(_save()); },
      ),
      SwitchListTile(title: Text('surface_number_first'.tr), value: _numberFirst, onChanged: (v) { setState(() { _numberFirst = v; _armedNumber = null; }); unawaited(_save()); }),
      SwitchListTile(title: Text('surface_focus'.tr), value: _focusMode, onChanged: (v) { setState(() => _focusMode = v); unawaited(_save()); }),
      SwitchListTile(title: Text('surface_hide_completed'.tr), value: _hideCompleted, onChanged: (v) { setState(() => _hideCompleted = v); unawaited(_save()); }),
      ListTile(title: Text('surface_hand'.tr), subtitle: Wrap(spacing: 6, children: [for (final item in ['left','center','right']) ChoiceChip(label: Icon(item == 'left' ? Icons.align_horizontal_left : item == 'right' ? Icons.align_horizontal_right : Icons.align_horizontal_center), selected: _handLayout == item, onSelected: (_) { setState(() => _handLayout = item); unawaited(_save()); })])),
      ListTile(title: Text('surface_grid_style'.tr), subtitle: Wrap(spacing: 6, children: [for (final item in [('classic','surface_font_default'),('soft','surface_grid_soft'),('strong','surface_grid_strong')]) ChoiceChip(label: Text(item.$2.tr), selected: _gridStyle == item.$1, onSelected: (_) { setState(() => _gridStyle = item.$1); unawaited(_save()); })])),
      ListTile(title: Text('surface_font'.tr), subtitle: Wrap(spacing: 6, children: [
        for (final font in [('default', 'surface_font_default'), ('mono', 'surface_font_mono'), ('serif', 'surface_font_serif')])
          ChoiceChip(label: Text(font.$2.tr), selected: _numberFont == font.$1,
            onSelected: (_) { setState(() => _numberFont = font.$1); unawaited(_save()); }),
      ])),
      ListTile(leading: const Icon(Icons.school_outlined), title: Text('surface_guide'.tr), onTap: _guide),
      ListTile(leading: const Icon(Icons.bookmark_outline), title: Text('surface_favorites'.tr), onTap: _showFavorites),
      ListTile(leading: const Icon(Icons.upload_file), title: Text('surface_backup_export'.tr), onTap: () => _backup(false)),
      ListTile(leading: const Icon(Icons.download), title: Text('surface_backup_restore'.tr), onTap: () => _backup(true)),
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
      SwitchListTile(
        key: const ValueKey('dailyReminder'),
        title: Text('surface_reminder'.tr),
        subtitle: Text('surface_local_time'.tr),
        value: _reminderMinutes != null,
        onChanged: _reminder,
      ),
      if (_reminderMinutes != null)
        ListTile(
          leading: const Icon(Icons.schedule),
          title: Text(TimeOfDay(hour: _reminderMinutes! ~/ 60, minute: _reminderMinutes! % 60).format(context)),
          onTap: () => _reminder(true),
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
      if (AdService.testMode && AdService.supported)
        AdTestPanel(service: ads),
      if (ads.privacyRequired)
        ListTile(
          title: Text('privacy'.tr),
          leading: const Icon(Icons.privacy_tip_outlined),
          onTap: ads.showPrivacyOptions,
        ),
      ListTile(
        key: const ValueKey('reportBug'),
        leading: const Icon(Icons.bug_report_outlined),
        title: Text('surface_feedback_bug'.tr),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showFeedbackDialog(context, bug: true),
      ),
      ListTile(
        key: const ValueKey('contactSupport'),
        leading: const Icon(Icons.mail_outline),
        title: Text('surface_feedback_contact'.tr),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showFeedbackDialog(context, bug: false),
      ),
      ListTile(title: Text('saved'.tr), leading: const Icon(Icons.offline_pin)),
      const Divider(height: 30),
      Obx(() => ListTile(leading: const Icon(Icons.hide_source),
        title: Text('surface_remove_ads'.tr),
        subtitle: Text(supportService.bannerRemoved.value ? 'surface_ads_removed'.tr : 'surface_remove_ads_help'.tr),
        trailing: const Icon(Icons.chevron_right), onTap: _openAdRemoval)),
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

  Future<void> _openAdRemoval() async {
    if (_busy) return;
    _modal = true;
    try {
      await supportService.initialize(onComplete: _purchaseMessage);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => Obx(() {
        final product = supportService.removeAdsProduct.value;
        final owned = supportService.bannerRemoved.value;
        final busy = supportService.busy.value;
        return AlertDialog(title: Text('surface_remove_ads'.tr), scrollable: true,
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('surface_remove_ads_help'.tr),
              if (owned) Text('surface_ads_removed'.tr)
              else if (product == null) Text('supportUnavailable'.tr)
              else FilledButton(onPressed: busy ? null : supportService.buyAdRemoval, child: Text(product.price)),
              TextButton(onPressed: busy || !supportService.available.value ? null : supportService.restoreAdRemoval,
                child: Text('surface_restore_purchase'.tr)),
              if (busy) const LinearProgressIndicator(),
            ]),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('close'.tr))]);
      }));
    } finally { _modal = false; }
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
).hasMatch(initial)) {
      _modal = true;
      String? reviewed;
      try {
        final digits = initial.substring(6).split('').map(int.parse).toList();
        reviewed = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => PuzzleCreatorView(initialBoard: digits)));
      } finally { _modal = false; }
      if (reviewed != null && mounted) await _importPuzzle(initial: reviewed);
      return;
    }
    var input = initial ?? '';
    _modal = true;
    String? code;
    try {
      code = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('importCode'.tr),
          content: TextFormField(
            initialValue: input,
            onChanged: (value) => input = value,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: 'puzzleCode'.tr,
              helperText: 'surface_import_help'.tr,
              helperMaxLines: 2,
            ),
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
      final parsed = await compute(PuzzleCode.decode, normalizeExternalPuzzle(code));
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
            Obx(() => !supportService.entitlementLoaded.value || supportService.bannerRemoved.value
                ? const SizedBox.shrink() : SudokuBanner(service: ads)),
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

  void _returnToDifficulty() {
    if (_busy) {
      return;
    }
    setState(() {
      tab = 0;
      _showGame = false;
    });
    // Stop the timer without discarding the saved game or its undo history.
    unawaited(_save());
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
    if (!_showGame || game == null) return _welcome();
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _returnToDifficulty();
      },
      child: game!.status == 'over' || game!.status == 'complete'
          ? _result()
          : _gameView(),
    );
  }

  Widget _gameView() {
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
        final controls = Align(
          alignment: _handLayout == 'left' ? Alignment.centerLeft : _handLayout == 'right' ? Alignment.centerRight : Alignment.center,
          child: ConstrainedBox(constraints: BoxConstraints(maxWidth: !wide && _handLayout != 'center' ? math.min(420.0, width * .87) : double.infinity),
            child: Column(mainAxisSize: MainAxisSize.min,
              children: [_toolbox(), const SizedBox(height: 8), _numberPad()])),
        );
        final playArea = Center(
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
                  if (!_focusMode || game!.origin == 'timed') inset(_gameMetrics()),
                  const SizedBox(height: 12),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (_handLayout == 'left') Expanded(child: controls) else board,
                        const SizedBox(width: 20),
                        if (_handLayout == 'left') board else Expanded(child: controls),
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
        return Stack(
          fit: StackFit.expand,
          children: [
            Focus(
              autofocus: true,
              onKeyEvent: _gameKey,
              child: playArea,
            ),
            if (_hasMistakeFeedback && _mistakeNoticeVisible && !paused)
              Positioned(
                top: 6,
                left: 12,
                right: 12,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: _mistakeNotice(),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  KeyEventResult _gameKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !_canPlay) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final nav = HardwareKeyboard.instance;
    if (nav.isControlPressed || nav.isMetaPressed) {
      if (key == LogicalKeyboardKey.keyZ) {
        unawaited(nav.isShiftPressed ? _redo() : _undo());
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyY) {
        unawaited(_redo());
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final digit = int.tryParse(event.character ?? '');
    if (digit != null && digit >= 1 && digit <= 9) {
      unawaited(_input(digit));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete) {
      unawaited(_erase());
      return KeyEventResult.handled;
    }
    final next = switch (key) {
      LogicalKeyboardKey.arrowLeft => selected % 9 > 0 ? selected - 1 : selected,
      LogicalKeyboardKey.arrowRight => selected % 9 < 8 ? selected + 1 : selected,
      LogicalKeyboardKey.arrowUp => selected >= 9 ? selected - 9 : selected,
      LogicalKeyboardKey.arrowDown => selected < 72 ? selected + 9 : selected,
      _ => -1,
    };
    if (next < 0) return KeyEventResult.ignored;
    setState(() => selected = next);
    unawaited(_save());
    return KeyEventResult.handled;
  }

  /// Four statistics always share one row, even on compact phones.
  Widget _gameMetrics() {
    final active = game!;
    final scheme = Theme.of(context).colorScheme;

    Widget metric(
      IconData icon,
      String label,
      String value, {
      Color? color,
      bool isMistakeCount = false,
    }) {
      Widget content(double pulse) => DecoratedBox(
        key: isMistakeCount ? const ValueKey('mistakeCounter') : null,
        decoration: BoxDecoration(
          color: isMistakeCount && active.mistakes > 0
              ? Color.lerp(_mistakeBackground, _mistakeFlash, pulse)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: color ?? scheme.primary),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Transform.scale(
                scale: 1 + pulse * .12,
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
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(fontSize: 11, color: color),
              ),
            ),
          ],
        ),
      );

      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Semantics(
            label: '$label: $value',
            excludeSemantics: true,
            child: Tooltip(
              message: '$label: $value',
              child: isMistakeCount
                  ? AnimatedBuilder(
                      animation: _mistakeAnimation,
                      builder: (_, _) => content(
                        _hasMistakeFeedback ? 1 - _mistakeAnimation.value : 0,
                      ),
                    )
                  : content(0),
            ),
          ),
        ),
      );
    }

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
            if (showTimer || active.origin == 'timed')
              metric(
                Icons.timer_outlined,
                'time'.tr,
                _time(active.origin == 'timed' ? (timedLimitSeconds - active.elapsedSeconds).clamp(0, timedLimitSeconds) : active.elapsedSeconds),
              ),
            metric(
              active.mistakes > 0 ? Icons.heart_broken : Icons.favorite_border,
              'mistakes'.tr,
              '${active.mistakes}/${active.practiceMode == true ? '∞' : '3'}',
              color: active.mistakes > 0 ? _mistakeForeground : null,
              isMistakeCount: true,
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
    final today = utcDay(_dailyToday);
    final status = _dayStatus(_dailyToday, dailyOutcomes(records));
    final done = status == DailyStatus.completed;
    final dailyLabel = switch (status) {
      DailyStatus.completed => 'todayDone'.tr,
      DailyStatus.playing => '${'daily'.tr} · ${'continue'.tr}',
      DailyStatus.failed => '${'daily'.tr} · ${'retry'.tr}',
      _ => 'daily'.tr,
    };
    final continuing = _slots['normal'] ??
        (game?.status == 'playing' ? _slots[LocalStore.slotFor(game!)] : null);
    final hasGame = continuing != null;
    final theme = Theme.of(context);

    // Keep all labels readable within their allocated width in every locale.
    Widget fitText(String text, TextStyle? style) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(text, maxLines: 1, style: style),
    );

    Widget surface({
      required Color color,
      required Widget child,
      required VoidCallback? onTap,
      Key? key,
      Color? borderColor,
    }) => Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: borderColor == null
            ? BorderSide.none
            : BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: key,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: child,
        ),
      ),
    );

    Widget header() => Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.grid_3x3, color: scheme.onPrimaryContainer),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: fitText(
            'appTitle'.tr,
            theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        IconButton(
          tooltip: 'surface_academy'.tr,
          onPressed: _academy,
          icon: const Icon(Icons.school_outlined),
        ),
        PopupMenuButton<String>(
          tooltip: 'surface_more'.tr,
          icon: const Icon(Icons.extension_outlined),
          onSelected: (option) {
            if (option == 'quick') {
              unawaited(_quick());
            } else if (option == 'variant') {
              unawaited(_variant());
            } else if (option == 'favorites') {
              unawaited(_showFavorites());
            } else if (option == 'endless' || option == 'timed') {
              unawaited(_challenge(option));
            } else if (option == 'smart') {
              unawaited(_confirmNew(recommendedDifficulty(records)));
            } else if (option == 'creator') {
              unawaited(_creator());
            } else if (option == 'guide') {
              unawaited(_guide());
            } else {
              unawaited(_micro());
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(value: 'micro', child: Text('surface_mini'.tr)),
            PopupMenuItem(value: 'quick', child: Text('surface_quick'.tr)),
            PopupMenuItem(value: 'variant', child: Text('surface_variant'.tr)),
            PopupMenuItem(value: 'favorites', child: Text('surface_favorites'.tr)),
            PopupMenuItem(value: 'guide', child: Text('surface_guide'.tr)),
            PopupMenuItem(value: 'endless', child: Text('surface_endless'.tr)),
            PopupMenuItem(value: 'timed', child: Text('surface_timed'.tr)),
            PopupMenuItem(value: 'smart', child: Text('surface_smart'.tr)),
            PopupMenuItem(value: 'creator', child: Text('surface_creator'.tr)),
          ],
        ),
      ],
    );

    Widget continueGame() => surface(
      key: const ValueKey('continueGame'),
      color: scheme.primaryContainer,
      onTap: () => _resumeSlot(LocalStore.slotFor(continuing!)),
      child: Row(
        children: [
          Icon(
            Icons.play_circle_fill_rounded,
            color: scheme.onPrimaryContainer,
            size: 29,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: fitText(
                    'continue'.tr,
                    theme.textTheme.titleMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Flexible(
                  child: fitText(
                    [
                      _difficultyLabel(continuing!.difficulty),
                      if (showTimer) _time(continuing!.elapsedSeconds),
                      if (continuing!.dailyDate != null) 'daily'.tr,
                      if (continuing?.origin == 'quick') 'surface_quick_short'.tr,
                    ].join(' · '),
                    theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: scheme.onPrimaryContainer),
        ],
      ),
    );

    Widget difficultyHeading() => Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 6,
          child: fitText(
            'chooseDifficulty'.tr,
            theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 5,
          child: Tooltip(
            message: 'importCode'.tr,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const ValueKey('homeImportPuzzle'),
                borderRadius: BorderRadius.circular(10),
                onTap: _importPuzzle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(
                        Icons.qr_code_scanner,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: fitText(
                          'importCode'.tr,
                          theme.textTheme.labelLarge?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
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
      ],
    );

    Widget difficultyIcon(int level) => SizedBox(
      width: 25,
      height: 25,
      child: Column(
        children: [
          for (var row = 0; row < 2; row++) ...[
            if (row > 0) const SizedBox(height: 3),
            Expanded(
              child: Row(
                children: [
                  for (var col = 0; col < 2; col++) ...[
                    if (col > 0) const SizedBox(width: 3),
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(
                            alpha: row * 2 + col <= level ? 1 : .2,
                          ),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );

    Widget difficultyCard(Difficulty difficulty) => surface(
      key: ValueKey('difficulty-${difficulty.name}'),
      color: Color.alphaBlend(
        scheme.primary.withValues(alpha: .08 + difficulty.index * .07),
        scheme.surface,
      ),
      onTap: () => _confirmNew(difficulty),
      child: Row(
        children: [
          difficultyIcon(difficulty.index),
          const SizedBox(width: 8),
          Expanded(
            child: fitText(
              _difficultyLabel(difficulty),
              theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
          ),
          Icon(Icons.chevron_right, size: 18, color: scheme.primary),
        ],
      ),
    );

    Widget difficultyGrid(double gap) => Column(
      key: const ValueKey('difficultyGrid'),
      children: [
        for (var row = 0; row < 2; row++) ...[
          if (row > 0) SizedBox(height: gap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: difficultyCard(Difficulty.values[row * 2])),
                SizedBox(width: gap),
                Expanded(
                  child: difficultyCard(Difficulty.values[row * 2 + 1]),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    Widget dailyChallenge() => Tooltip(
      message: '$today · ${'dailyTag'.tr} · ${'streak'.tr}: ${dailyStreak(records, now: _dailyNow)}',
      child: surface(
        key: const ValueKey('homeDailyChallenge'),
        color: scheme.surface,
        borderColor: scheme.outlineVariant,
        onTap: _daily,
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle : Icons.calendar_today_outlined,
              size: 21,
              color: scheme.primary,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: fitText(
                      dailyLabel,
                      theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Flexible(
                    child: fitText(
                      '$today · UTC',
                      theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (dailyStreak(records, now: _dailyNow) > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.local_fire_department_rounded, size: 17, color: scheme.primary),
                  Text('${dailyStreak(records, now: _dailyNow)}'),
                ]),
              ),
            Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, bounds) {
        // Constraints here already exclude the SafeArea, actual banner and
        // navigation bar. Fit the home content to the remaining height.
        final landscape = bounds.maxWidth >= 600 && bounds.maxHeight < 440;
        final compact = bounds.maxHeight < 440;
        final gap = compact ? 6.0 : 10.0;
        final headerHeight = compact ? 40.0 : 48.0;
        final continueHeight = compact ? 56.0 : 70.0;
        final dailyHeight = compact ? 48.0 : 56.0;
        const headingHeight = 44.0;
        const minCardHeight = 48.0;
        final padding = EdgeInsets.symmetric(
          horizontal: bounds.maxWidth < 360 ? 12 : 18,
          vertical: compact ? 6 : 14,
        );
        final available = (bounds.maxHeight - padding.vertical).clamp(
          0.0,
          double.infinity,
        );
        final sideHeight =
            headerHeight + dailyHeight + gap +
            (hasGame ? continueHeight + gap : 0.0);
        final gridMinHeight = minCardHeight * 2 + gap;
        final minimum = landscape
            ? (sideHeight > headingHeight + gap + gridMinHeight
                ? sideHeight
                : headingHeight + gap + gridMinHeight)
            : sideHeight + headingHeight + gridMinHeight + gap * 3;
        final preferred = landscape ? 270.0 : (hasGame ? 480.0 : 410.0);
        final height = available.clamp(minimum, preferred).toDouble();

        Widget controls() => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: headerHeight, child: header()),
            if (hasGame) ...[
              SizedBox(height: gap),
              SizedBox(height: continueHeight, child: continueGame()),
            ],
            SizedBox(height: gap),
            SizedBox(height: dailyHeight, child: dailyChallenge()),
          ],
        );

        Widget picker() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: headingHeight, child: difficultyHeading()),
            SizedBox(height: gap),
            Expanded(child: difficultyGrid(gap)),
          ],
        );

        final content = Center(
          child: Padding(
            padding: padding,
            child: ConstrainedBox(
              key: const ValueKey('difficultyHome'),
              constraints: BoxConstraints(maxWidth: landscape ? 900 : 520),
              child: SizedBox(
                height: height,
                child: landscape
                    ? Row(
                        children: [
                          Expanded(flex: 4, child: controls()),
                          const SizedBox(width: 20),
                          Expanded(flex: 5, child: picker()),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(height: headerHeight, child: header()),
                          if (hasGame) ...[
                            SizedBox(height: gap),
                            SizedBox(
                              height: continueHeight,
                              child: continueGame(),
                            ),
                          ],
                          SizedBox(height: gap),
                          Expanded(child: picker()),
                          SizedBox(height: gap),
                          SizedBox(height: dailyHeight, child: dailyChallenge()),
                        ],
                      ),
              ),
            ),
          ),
        );

        // Only if an unusually short split-screen leaves less room than
        // minimum touch targets, allow an accessibility fallback.
        if (available < minimum) {
          return SingleChildScrollView(child: content);
        }
        return content;
      },
    );
  }

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 3),
    child: Row(
      children: [
        IconButton(
          key: const ValueKey('backToDifficulty'),
          onPressed: _returnToDifficulty,
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'backToDifficulty'.tr,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                switch (game?.origin) {
                  'quick' => 'surface_quick_short'.tr,
                  'endless' => 'surface_endless'.tr,
                  'timed' => 'surface_timed'.tr,
                  _ => (game?.dailyDate != null ? 'daily' : 'play').tr,
                },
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
            for (final key in ['daily', 'replay', 'puzzleCode', 'importCode', 'surface_focus'])
              PopupMenuItem(value: key, child: Text(key.tr)),
          ],
          onSelected: (value) {
            if (value == 'daily') _daily();
            if (value == 'replay') _replay();
            if (value == 'puzzleCode') _showCode();
            if (value == 'importCode') _importPuzzle();
            if (value == 'surface_focus') { setState(() => _focusMode = !_focusMode); unawaited(_save()); }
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

  void _startMistakeFeedback(int index) {
    _mistakeNoticeTimer?.cancel();
    _mistakeHapticTimer?.cancel();
    final active = game!;
    _mistakeFeedbackGame = active;
    _mistakeFeedbackCell = index;
    _mistakeNoticeVisible = true;
    if (MediaQuery.of(context).disableAnimations) {
      _mistakeAnimation.value = 1;
    } else {
      _mistakeAnimation.forward(from: 0);
    }
    // Error-specific double heavy impact, still respecting the preference.
    _haptic(HapticFeedback.heavyImpact);
    if (hapticsEnabled) {
      _mistakeHapticTimer = Timer(const Duration(milliseconds: 90), () {
        if (mounted && _foreground && identical(game, active)) {
          _haptic(HapticFeedback.heavyImpact);
        }
      });
    }
    _mistakeNoticeTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() => _mistakeNoticeVisible = false);
    });
  }

  void _clearMistakeFeedback() {
    _mistakeNoticeTimer?.cancel();
    _mistakeNoticeTimer = null;
    _mistakeHapticTimer?.cancel();
    _mistakeHapticTimer = null;
    _mistakeFeedbackGame = null;
    _mistakeFeedbackCell = null;
    _mistakeNoticeVisible = false;
    _mistakeAnimation.value = 1;
  }

  Widget _mistakeNotice() {
    final active = game!;
    final message = active.practiceMode == true
        ? 'mistakePracticeNotice'.tr
        : 'mistakeChancesNotice'.trParams({
            'count': (3 - active.mistakes).clamp(0, 3).toString(),
          });
    return Semantics(
      liveRegion: true,
      child: Material(
        key: const ValueKey('mistakeNotice'),
        color: _mistakeBackground,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: _mistakeOutline),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 20, color: _mistakeForeground),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  message,
                  style: TextStyle(
                    color: _mistakeForeground,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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
        final bg = invalid
            ? _mistakeBackground
            : hintedCells.contains(i)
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
        Widget cell(double progress) => Container(
          key: ValueKey('sudokuCell-$i'),
          // Paint a full outline over the unchanged board grid. A
          // foreground decoration does not shift text or notes on selection.
          foregroundDecoration: invalid || i == selected
              ? BoxDecoration(
                  border: Border.all(
                    color: invalid ? _mistakeOutline : _selectionOutline,
                    width: invalid ? (i == selected ? 3.0 : 1.8) : 2.5,
                  ),
                )
              : null,
          decoration: BoxDecoration(
            color: invalid
                ? Color.lerp(bg, _mistakeFlash, 1 - progress)
                : bg,
            border: Border(
              right: BorderSide(
                color: _isDark
                    ? (col == 2 || col == 5
                          ? const Color(0xff8b98a8)
                          : const Color(0xff343b46))
                    : (col == 2 || col == 5
                          ? const Color(0xff697788)
                          : const Color(0xffcbd2da)),
                width: gridLineWidth(_gridStyle, col == 2 || col == 5),
              ),
              bottom: BorderSide(
                color: _isDark
                    ? (row == 2 || row == 5
                          ? const Color(0xff8b98a8)
                          : const Color(0xff343b46))
                    : (row == 2 || row == 5
                          ? const Color(0xff697788)
                          : const Color(0xffcbd2da)),
                width: gridLineWidth(_gridStyle, row == 2 || row == 5),
              ),
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: value == 0
                    ? _notesGrid(notes, side)
                    : Transform.translate(
                        // Shake the number, not the grid, so cells do not
                        // move their hit targets or cover adjacent cells.
                        offset: Offset(
                          invalid
                              ? math.sin(progress * math.pi * 6) *
                                  (1 - progress) * 4
                              : 0,
                          0,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$value',
                            style: TextStyle(
                              fontFamily: switch (_numberFont) {
                                'mono' => 'monospace', 'serif' => 'serif', _ => null,
                              },
                              fontSize: ((side - 4) / 9 * .61)
                                  .clamp(16.0, 32.0),
                              fontWeight: invalid || game!.puzzle[i] != 0
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: invalid
                                  ? _mistakeForeground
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
                              decorationColor: invalid
                                  ? _mistakeForeground
                                  : null,
                            ),
                          ),
                        ),
                      ),
              ),
              if (invalid)
                Positioned(
                  right: 2,
                  top: 2,
                  child: ExcludeSemantics(
                    child: Icon(
                      Icons.close_rounded,
                      key: ValueKey('wrongCellMark-$i'),
                      size: (side / 9 * .22).clamp(7.0, 11.0),
                      color: _mistakeForeground,
                    ),
                  ),
                ),
            ],
          ),
        );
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
              final armed = _armedNumber;
              if (_numberFirst && armed != null && game!.puzzle[i] == 0 && (noteMode ? game!.board[i] == 0 : game!.board[i] != armed) && (!_hideCompleted || noteMode || !numberComplete(game!.board, game!.solution, armed))) {
                unawaited(_input(armed));
              } else { unawaited(_save()); }
            },
            child: invalid &&
                    _hasMistakeFeedback &&
                    _mistakeFeedbackCell == i
                ? AnimatedBuilder(
                    animation: _mistakeAnimation,
                    builder: (_, _) => cell(_mistakeAnimation.value),
                  )
                : cell(1),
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
              selected: _numberFirst ? _armedNumber == n : game!.board[selected] == n,
              child: SizedBox(
                height: 55,
                child: FilledButton.tonal(
                  onPressed: !_canPlay || (_hideCompleted && !noteMode && counts[n] >= 9)
                      ? null
                      : () {
                          if (_numberFirst) { setState(() => _armedNumber = _armedNumber == n ? null : n); }
                          else { unawaited(_input(n)); }
                        },
                  style: FilledButton.styleFrom(
                    enableFeedback: false,
                    backgroundColor: (_numberFirst ? _armedNumber == n : game!.board[selected] == n)
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    foregroundColor: (_numberFirst ? _armedNumber == n : game!.board[selected] == n)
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
    if (_soundEnabled) {
      unawaited(playGameSound(noteMode ? 'note' : number == game!.solution[selected] ? 'correct' : 'wrong'));
    }
    _snapshot(index: selected, value: number, note: noteMode);
    game!.recordAction({
      'type': noteMode ? 'note' : 'entry',
      'index': selected,
      'value': number,
      'wrong': !noteMode && number != game!.solution[selected],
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
        _startMistakeFeedback(selected);
      } else {
        if (_hasMistakeFeedback && _mistakeFeedbackCell == selected) {
          _clearMistakeFeedback();
        }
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
    _clearMistakeFeedback();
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
    if (_hasMistakeFeedback && _mistakeFeedbackCell == selected) {
      _clearMistakeFeedback();
    }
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
    // Freeze the user's selected cell before any dialog/ad awaits.
    final target = selected;
    setState(() => _hintBusy = true);
    try {
      if (List.generate(81, (i) => i).any(
        (i) => active.board[i] != 0 && active.board[i] != active.solution[i],
      )) {
        Get.snackbar('hint'.tr, 'fixMistakes'.tr);
        return;
      }
      if (target < 0 ||
          target >= 81 ||
          active.puzzle[target] != 0 ||
          active.board[target] != 0) {
        Get.snackbar('hint'.tr, 'selectEmptyCell'.tr);
        return;
      }
      final candidate = SudokuEngine.findHintForCell(
        active.board,
        target,
        excluded: active.excluded,
      );
      // If direct logic cannot explain the selected digit, reveal only
      // that digit from the already verified unique solution.
      final cellHint = candidate?.value == active.solution[target]
          ? candidate
          : null;
      final logicalHint = SudokuEngine.findExtendedHint(
        active.board,
        excluded: active.excluded,
      );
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
      final scope = await Get.dialog<_HintScope>(
        AlertDialog(
          title: Text('selectedCellHint'.tr),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'R${target ~/ 9 + 1}C${target % 9 + 1}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text('hintConfirm'.tr),
              if (logicalHint != null) ...[
                const SizedBox(height: 12),
                Text('logicalHintOtherCell'.tr),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back<_HintScope>(),
              child: Text('cancel'.tr),
            ),
            if (logicalHint != null)
              TextButton(
                onPressed: () => Get.back(result: _HintScope.wholeBoard),
                child: Text('logicalHint'.tr),
              ),
            FilledButton(
              key: const ValueKey('revealSelectedCellHint'),
              onPressed: () => Get.back(result: _HintScope.selectedCell),
              child: Text('selectedCellHint'.tr),
            ),
          ],
        ),
      );
      if (scope == null || !mounted || !identical(game, active)) return;
      final useLogicalHint = scope == _HintScope.wholeBoard;
      if (useLogicalHint && logicalHint == null) return;
      final hint = useLogicalHint ? logicalHint : cellHint;
      if (active.board[target] != 0 || !active.consumeHint()) return;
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
      final cells = hint?.cells ?? [target];
      final value = hint?.value ?? active.solution[target];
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
          title: Text(
            (useLogicalHint ? 'logicalHint' : 'selectedCellHint').tr,
          ),
          content: HintExplanation(explanation: (hint?.explanationKey ?? 'selectedCellReveal').tr,
            location: '${'hintCells'.tr}: ${cells.map((i) => 'R${i ~/ 9 + 1}C${i % 9 + 1}').join(', ')}',
            answer: description),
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
        // Default scope is strictly tied to the frozen target; only the
        // explicitly requested whole-board hint may change selection.
        selected = useLogicalHint ? cells.first : target;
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
      final previousBest = personalBest(records, active.difficulty.name, active.origin);
      final newBest = won && active.practiceMode != true && (previousBest == null || active.elapsedSeconds < previousBest);
      await store.finishGame(active, {
        'personalBest': newBest,
        'wrongEntries': [for (final action in active.actionHistory) if (action['wrong'] == true) action['index']],
        'won': won,
        'difficulty': active.difficulty.name,
        'seconds': active.elapsedSeconds,
        'logicScore': active.logicScore,
        'mistakes': active.mistakes,
        'hints': active.hints,
        'date': DateTime.now().toUtc().toIso8601String(),
        'dailyDate': active.dailyDate,
        'origin': active.origin,
        'practiceMode': active.practiceMode,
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
      if (_soundEnabled) unawaited(playGameSound(won ? 'win' : 'lose'));
      _slots.remove(LocalStore.slotFor(active));
      records = await store.loadRecords();
      unawaited(_publishSurface());
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
    } finally {
      _finishing = false;
      if (mounted) setState(() {});
    }
  }

  Widget _result() {
    if (game!.status == 'over') {
      return GameOverView(
        key: ObjectKey(game!),
        difficulty: _difficultyLabel(game!.difficulty),
        elapsed: _time(game!.elapsedSeconds),
        mistakes: game!.mistakes,
        hints: game!.hints,
        saving: _finishing,
        onTryAgain: _finishing || _pendingFinish ? null : _returnToDifficulty,
        onShare: _shareResult,
        onReplay: _finishing ? null : () => _replay(),
        onPuzzleCode: _finishing ? null : _showCode,
        onRecords: () => setState(() => tab = 1),
        onRetrySave: _pendingFinish && !_finishing
            ? () => _finish(false)
            : null,
      );
    }
    return _completedResult();
  }

  Widget _completedResult() => Center(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(key: ObjectKey(game!), tween: Tween(begin: .75, end: 1),
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 500),
              curve: Curves.easeOutBack, builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
              child: Icon(game!.mistakes == 0 && game!.hints == 0 ? Icons.workspace_premium : Icons.emoji_events,
                size: 70, color: Theme.of(context).colorScheme.primary)),
            if (records.isNotEmpty && records.first['personalBest'] == true && records.first['puzzle'] is List && listEqualsInt(records.first['puzzle'], game!.puzzle))
              Text('surface_new_best'.tr, style: Theme.of(context).textTheme.titleLarge),
            if (game!.origin == 'endless') Text('${'surface_endless'.tr}: ${endlessRun(records)}'),
            const SizedBox(height: 12),
            Text(
              'completed'.tr,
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
              onPressed: _finishing || _pendingFinish
                  ? null
                  : game!.origin == 'endless' ? () => _challenge('endless') : _returnToDifficulty,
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
    XFile? card;
    try {
      card = await _resultCard();
    } catch (_) {
      // The existing text share still works if rasterization is unavailable.
    }
    if (!mounted) return;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          files: card == null ? null : [card],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'shareFailed'.tr);
    }
  }

  Future<XFile> _resultCard() async {
    final active = game!;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final bounds = const Rect.fromLTWH(0, 0, 720, 440);
    canvas.drawRect(bounds, Paint()..color = const Color(0xff123f3a));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(28, 28, 664, 384), const Radius.circular(32)),
      Paint()..color = const Color(0xffe4f3eb));
    void line(String text, double y, double size, FontWeight weight) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: TextStyle(color: const Color(0xff123f3a), fontSize: size, fontWeight: weight)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 600);
      painter.paint(canvas, Offset((720 - painter.width) / 2, y));
      painter.dispose();
    }
    line('appTitle'.tr, 70, 35, FontWeight.w800);
    line(active.status == 'complete' ? 'surface_completed'.tr : 'gameOver'.tr, 132, 40, FontWeight.w800);
    line(_difficultyLabel(active.difficulty), 203, 27, FontWeight.w600);
    line(_time(active.elapsedSeconds), 243, 62, FontWeight.w900);
    line('${'mistakes'.tr}: ${active.mistakes}   ·   ${'hints'.tr}: ${active.hints}', 337, 26, FontWeight.w600);
    final picture = recorder.endRecording();
    final image = await picture.toImage(720, 440);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('Image encoding failed');
      return XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png', name: 'daily-sudoku-result.png');
    } finally {
      image.dispose();
      picture.dispose();
    }
  }

  Widget _history() {
    final items = records.where((r) => matchesRecordFilter(r, _recordFilter) &&
      withinRecordPeriod(r, _recordDays, _dailyNow)).toList();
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
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _recordFilter,
          decoration: InputDecoration(labelText: 'surface_filter'.tr),
          items: [
            for (final item in [
              ('classic', 'surface_classic'.tr),
              ('all', 'surface_all'.tr),
              ('daily', 'daily'.tr),
              ('normal', 'surface_normal'.tr),
              ('quick', 'surface_quick_short'.tr),
              ('endless', 'surface_endless'.tr), ('timed', 'surface_timed'.tr),
              ('import', 'importCode'.tr),
              ('replay', 'surface_replay_origin'.tr),
              ('practice', 'surface_practice'.tr),
              ('clean', 'surface_clean'.tr),
              ('noHint', 'surface_no_hint'.tr),
              for (final d in Difficulty.values) (d.name, _difficultyLabel(d)),
            ]) DropdownMenuItem(value: item.$1, child: Text(item.$2)),
          ],
          onChanged: (value) {
            if (value != null) setState(() { _recordFilter = value; _historyLimit = 30; });
          },
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 6, children: [
          for (final period in [(0, 'surface_all_time'), (1, 'surface_today_period'),
            (7, 'surface_7_days'), (30, 'surface_30_days')])
            ChoiceChip(label: Text(period.$2.tr), selected: _recordDays == period.$1,
              onSelected: (_) => setState(() { _recordDays = period.$1; _historyLimit = 30; })),
        ]),
        Text('${'surface_total_time'.tr}: ${_time(items.fold<int>(0, (n, r) => n + (r['seconds'] as int)))}'),
        ChallengeStats(records: items, now: _dailyToday),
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
            _stat('${dailyStreak(records, now: _dailyToday)}', 'streak'.tr),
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
        _calendar(records),
        const SizedBox(height: 12),
        _achievementCard(),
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
                subtitle: Text([
                  '${DateTime.parse(e['date']).toLocal()}',
                  if (e['origin'] == 'quick') 'surface_quick_short'.tr,
                  if (e['origin'] == 'import') 'importCode'.tr,
                  if (e['origin'] == 'replay') 'surface_replay_origin'.tr,
                  if (e['dailyDate'] != null) 'daily'.tr,
                  if (e['practiceMode'] == true) 'surface_practice'.tr,
                ].join(' · ')),
                trailing: Text('${'mistakes'.tr} ${e['mistakes']}'),
                onTap: e['frames'] is List || _recordCode(e) != null
                    ? () => _recordActions(e) : null,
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
  Widget _achievementCard() {
    final stats = GrowthProgress(records, _dailyToday);
    final weekStart = _dailyToday.subtract(Duration(days: _dailyToday.weekday - 1));
    final thisWeek = stats.dailyDates.where((d) => d.compareTo(utcDay(weekStart)) >= 0).length;
    final monthGoal = (stats.monthTotal * .8).ceil();
    final seasonal = _dailyToday.month == 12 || _dailyToday.month == 1;
    final seasonStart = DateTime.utc(_dailyToday.month == 12 ? _dailyToday.year : _dailyToday.year - 1, 12);
    final seasonWins = <String>{for (final r in records) if (r['won'] == true && r['mistakes'] == 0 && r['dailyDate'] is String && stats.dailyDates.contains(r['dailyDate']) && (r['dailyDate'] as String).compareTo(utcDay(seasonStart)) >= 0) r['dailyDate'] as String};
    final badges = [
      ('first', Icons.emoji_events, 'surface_first'.tr),
      ('clean', Icons.check_circle, 'surface_clean'.tr),
      ('noHint', Icons.lightbulb_outline, 'surface_no_hint'.tr),
      ('three', Icons.local_fire_department, 'surface_three'.tr),
      ('seven', Icons.auto_awesome, 'surface_seven'.tr),
      ('expert', Icons.workspace_premium, 'surface_expert'.tr),
      ('monthComplete', Icons.calendar_month, 'surface_month_complete'.tr),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('surface_achievements'.tr, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text('${'surface_month'.tr} · ${stats.month}/${stats.monthTotal}'),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: stats.month / stats.monthTotal),
          const SizedBox(height: 12),
          Text('${'surface_week'.tr} · ${stats.week}/$_weeklyGoal'),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: (stats.week / _weeklyGoal).clamp(0.0, 1.0).toDouble()),
          Wrap(spacing: 8, children: [
            for (final goal in [3, 5, 7]) ChoiceChip(
              label: Text('$goal'), selected: _weeklyGoal == goal,
              onSelected: (_) { setState(() => _weeklyGoal = goal); unawaited(_save()); },
            ),
          ]),
          const SizedBox(height: 8),
          Text('${'surface_week_challenge'.tr} · $thisWeek/$_weeklyGoal'),
          LinearProgressIndicator(value: (thisWeek / _weeklyGoal).clamp(0.0, 1.0)),
          if (thisWeek >= _weeklyGoal) Text('surface_goal_done'.tr),
          const SizedBox(height: 8),
          Text('${'surface_month_challenge'.tr} · ${stats.month}/$monthGoal'),
          LinearProgressIndicator(value: (stats.month / monthGoal).clamp(0.0, 1.0)),
          if (stats.month >= monthGoal) Text('surface_goal_done'.tr),
          if (seasonal) ...[
            const SizedBox(height: 8),
            Text('${'surface_season_goal'.tr} · ${seasonWins.length}/10'),
            LinearProgressIndicator(value: (seasonWins.length / 10).clamp(0.0, 1.0)),
            if (seasonWins.length >= 10) Text('surface_goal_done'.tr),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final badge in badges)
              Chip(
                avatar: Icon(stats.achievements.contains(badge.$1) ? badge.$2 : Icons.lock_outline, size: 16),
                label: Text(badge.$3),
                backgroundColor: stats.achievements.contains(badge.$1)
                  ? Theme.of(context).colorScheme.primaryContainer : null,
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _calendar(List<Map<String, dynamic>> items) {
    final current = _dailyToday;
    final currentMonth = DateTime.utc(current.year, current.month);
    final now = _calendarMonth ?? currentMonth;
    final days = DateTime.utc(now.year, now.month + 1, 0).day;
    final offset = DateTime.utc(now.year, now.month, 1).weekday - 1;
    final outcomes = dailyOutcomes(items);
    final scheme = Theme.of(context).colorScheme;
    final weekdays = MaterialLocalizations.of(context).narrowWeekdays;
    final busy = generating || _finishing || _hintBusy || _modal;

    IconData? statusIcon(DailyStatus status) => switch (status) {
      DailyStatus.completed => Icons.check,
      DailyStatus.failed => Icons.close,
      DailyStatus.playing => Icons.play_arrow,
      _ => null,
    };
    Color statusBackground(DailyStatus status) => switch (status) {
      DailyStatus.completed => scheme.primaryContainer,
      DailyStatus.failed => scheme.errorContainer,
      DailyStatus.playing => scheme.secondaryContainer,
      _ => Colors.transparent,
    };
    Color statusForeground(DailyStatus status) => switch (status) {
      DailyStatus.completed => scheme.onPrimaryContainer,
      DailyStatus.failed => scheme.onErrorContainer,
      DailyStatus.playing => scheme.onSecondaryContainer,
      DailyStatus.future => scheme.onSurfaceVariant.withValues(alpha: .45),
      _ => scheme.onSurface,
    };

    return Card(
      key: const ValueKey('dailyCalendar'),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'previousMonth'.tr,
                  onPressed: () => setState(
                    () => _calendarMonth = DateTime.utc(now.year, now.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Flexible(
                  child: Text(
                    '${now.year}-${now.month.toString().padLeft(2, '0')}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: 'nextMonth'.tr,
                  onPressed: !now.isBefore(currentMonth)
                      ? null
                      : () => setState(
                          () => _calendarMonth = DateTime.utc(
                            now.year, now.month + 1,
                          ),
                        ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            TextButton.icon(onPressed: busy ? null : () => _shareCalendar(now), icon: const Icon(Icons.share_outlined), label: Text('share'.tr)),
            Text(
              'dailyCalendarHelp'.tr,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Text(
                      weekdays[(i + 1) % 7],
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 7,
              children: List.generate(days + offset, (i) {
                if (i < offset) return const SizedBox.shrink();
                final day = i - offset + 1;
                final date = DateTime.utc(now.year, now.month, day);
                final key = utcDay(date);
                final status = _dayStatus(date, outcomes);
                final enabled = status != DailyStatus.future && !busy;
                final today = date == current;
                final glyph = statusIcon(status);
                final label = '$key · ${_dailyStatusKey(status).tr}';
                return Padding(
                  padding: const EdgeInsets.all(2),
                  child: Semantics(
                    label: label,
                    button: enabled,
                    enabled: enabled,
                    excludeSemantics: true,
                    onTap: enabled ? () => _openDailyDate(date) : null,
                    child: Material(
                      color: statusBackground(status),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                        side: today
                            ? BorderSide(color: scheme.primary, width: 1.7)
                            : BorderSide.none,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: ValueKey('daily-day-$key'),
                        onTap: enabled ? () => _openDailyDate(date) : null,
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$day',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: today || glyph != null
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                    color: statusForeground(status),
                                  ),
                                ),
                                if (glyph != null)
                                  Icon(
                                    glyph,
                                    size: 12,
                                    color: statusForeground(status),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                for (final status in [
                  DailyStatus.completed,
                  DailyStatus.failed,
                  DailyStatus.playing,
                  DailyStatus.available,
                ])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        statusIcon(status) ?? Icons.circle_outlined,
                        size: 14,
                        color: status == DailyStatus.failed
                            ? scheme.error
                            : scheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _dailyStatusKey(status).tr,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reminder(bool enabled) async {
    if (_busy) return;
    _modal = true;
    try {
      int? minutes;
      if (enabled) {
        final current = _reminderMinutes ?? 9 * 60;
        final time = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
        );
        if (time == null || !mounted) return;
        minutes = time.hour * 60 + time.minute;
      }
      final applied = await _surface.setReminder(minutes);
      if (!mounted) return;
      if (applied) {
        setState(() => _reminderMinutes = minutes);
        await _save();
      } else {
        Get.snackbar('appTitle'.tr, 'surface_permission'.tr);
      }
    } finally {
      _modal = false;
    }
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
                ? AppTranslations.resolveLocale(WidgetsBinding.instance.platformDispatcher.locales)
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
        secondary: const Icon(Icons.volume_up_outlined),
        title: Text('surface_sound'.tr), value: _soundEnabled,
        onChanged: (v) { setState(() => _soundEnabled = v); unawaited(_save()); },
      ),
      SwitchListTile(title: Text('surface_number_first'.tr), value: _numberFirst, onChanged: (v) { setState(() { _numberFirst = v; _armedNumber = null; }); unawaited(_save()); }),
      SwitchListTile(title: Text('surface_focus'.tr), value: _focusMode, onChanged: (v) { setState(() => _focusMode = v); unawaited(_save()); }),
      SwitchListTile(title: Text('surface_hide_completed'.tr), value: _hideCompleted, onChanged: (v) { setState(() => _hideCompleted = v); unawaited(_save()); }),
      ListTile(title: Text('surface_hand'.tr), subtitle: Wrap(spacing: 6, children: [for (final item in ['left','center','right']) ChoiceChip(label: Icon(item == 'left' ? Icons.align_horizontal_left : item == 'right' ? Icons.align_horizontal_right : Icons.align_horizontal_center), selected: _handLayout == item, onSelected: (_) { setState(() => _handLayout = item); unawaited(_save()); })])),
      ListTile(title: Text('surface_grid_style'.tr), subtitle: Wrap(spacing: 6, children: [for (final item in [('classic','surface_font_default'),('soft','surface_grid_soft'),('strong','surface_grid_strong')]) ChoiceChip(label: Text(item.$2.tr), selected: _gridStyle == item.$1, onSelected: (_) { setState(() => _gridStyle = item.$1); unawaited(_save()); })])),
      ListTile(title: Text('surface_font'.tr), subtitle: Wrap(spacing: 6, children: [
        for (final font in [('default', 'surface_font_default'), ('mono', 'surface_font_mono'), ('serif', 'surface_font_serif')])
          ChoiceChip(label: Text(font.$2.tr), selected: _numberFont == font.$1,
            onSelected: (_) { setState(() => _numberFont = font.$1); unawaited(_save()); }),
      ])),
      ListTile(leading: const Icon(Icons.school_outlined), title: Text('surface_guide'.tr), onTap: _guide),
      ListTile(leading: const Icon(Icons.bookmark_outline), title: Text('surface_favorites'.tr), onTap: _showFavorites),
      ListTile(leading: const Icon(Icons.upload_file), title: Text('surface_backup_export'.tr), onTap: () => _backup(false)),
      ListTile(leading: const Icon(Icons.download), title: Text('surface_backup_restore'.tr), onTap: () => _backup(true)),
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
      SwitchListTile(
        key: const ValueKey('dailyReminder'),
        title: Text('surface_reminder'.tr),
        subtitle: Text('surface_local_time'.tr),
        value: _reminderMinutes != null,
        onChanged: _reminder,
      ),
      if (_reminderMinutes != null)
        ListTile(
          leading: const Icon(Icons.schedule),
          title: Text(TimeOfDay(hour: _reminderMinutes! ~/ 60, minute: _reminderMinutes! % 60).format(context)),
          onTap: () => _reminder(true),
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
      if (AdService.testMode && AdService.supported)
        AdTestPanel(service: ads),
      if (ads.privacyRequired)
        ListTile(
          title: Text('privacy'.tr),
          leading: const Icon(Icons.privacy_tip_outlined),
          onTap: ads.showPrivacyOptions,
        ),
      ListTile(
        key: const ValueKey('reportBug'),
        leading: const Icon(Icons.bug_report_outlined),
        title: Text('surface_feedback_bug'.tr),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showFeedbackDialog(context, bug: true),
      ),
      ListTile(
        key: const ValueKey('contactSupport'),
        leading: const Icon(Icons.mail_outline),
        title: Text('surface_feedback_contact'.tr),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showFeedbackDialog(context, bug: false),
      ),
      ListTile(title: Text('saved'.tr), leading: const Icon(Icons.offline_pin)),
      const Divider(height: 30),
      Obx(() => ListTile(leading: const Icon(Icons.hide_source),
        title: Text('surface_remove_ads'.tr),
        subtitle: Text(supportService.bannerRemoved.value ? 'surface_ads_removed'.tr : 'surface_remove_ads_help'.tr),
        trailing: const Icon(Icons.chevron_right), onTap: _openAdRemoval)),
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

  Future<void> _openAdRemoval() async {
    if (_busy) return;
    _modal = true;
    try {
      await supportService.initialize(onComplete: _purchaseMessage);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => Obx(() {
        final product = supportService.removeAdsProduct.value;
        final owned = supportService.bannerRemoved.value;
        final busy = supportService.busy.value;
        return AlertDialog(title: Text('surface_remove_ads'.tr), scrollable: true,
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('surface_remove_ads_help'.tr),
              if (owned) Text('surface_ads_removed'.tr)
              else if (product == null) Text('supportUnavailable'.tr)
              else FilledButton(onPressed: busy ? null : supportService.buyAdRemoval, child: Text(product.price)),
              TextButton(onPressed: busy || !supportService.available.value ? null : supportService.restoreAdRemoval,
                child: Text('surface_restore_purchase'.tr)),
              if (busy) const LinearProgressIndicator(),
            ]),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('close'.tr))]);
      }));
    } finally { _modal = false; }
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
