import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import '../core/enums/difficulty.dart';
import '../features/challenge_tools.dart';
import '../features/puzzle_features.dart';

Future<void> playGameSound(String event) async {
  try {
    final played = await const MethodChannel(
      'daily_sudoku/surface',
    ).invokeMethod<bool>('gameSound', event);
    if (played == true) return;
  } catch (_) {}
  try {
    await SystemSound.play(
      event == 'wrong' || event == 'lose'
          ? SystemSoundType.alert
          : SystemSoundType.click,
    );
  } catch (_) {}
}

class PuzzleCreatorView extends StatefulWidget {
  const PuzzleCreatorView({super.key, this.initialBoard});
  final List<int>? initialBoard;
  @override
  State<PuzzleCreatorView> createState() => _PuzzleCreatorViewState();
}

class _PuzzleCreatorViewState extends State<PuzzleCreatorView> {
  final board = List<int>.filled(81, 0);
  int selected = 0;
  bool busy = false;
  Difficulty difficulty = Difficulty.medium;
  String? code;
  @override
  void initState() {
    super.initState();
    final initial = widget.initialBoard;
    if (initial != null && initial.length == 81) board.setAll(0, initial);
  }

  Future<void> validate() async {
    setState(() => busy = true);
    try {
      final result = await compute(
        PuzzleCode.decode,
        PuzzleCode.encode(board, difficulty),
      );
      if (mounted) {
        setState(() => code = PuzzleCode.encode(result.$1, result.$2));
      }
    } catch (_) {
      if (mounted) Get.snackbar('surface_creator'.tr, 'invalidCode'.tr);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('surface_creator'.tr)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('surface_creator_help'.tr),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: 81,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 9,
                        ),
                    itemBuilder: (_, i) => InkWell(
                      onTap: busy ? null : () => setState(() => selected = i),
                      child: Container(
                        decoration: BoxDecoration(
                          color: selected == i
                              ? colors.primaryContainer
                              : colors.surface,
                          border: Border(
                            left: BorderSide(
                              color: colors.outline,
                              width: i % 3 == 0 ? 2 : .5,
                            ),
                            top: BorderSide(
                              color: colors.outline,
                              width: i ~/ 9 % 3 == 0 ? 2 : .5,
                            ),
                            right: BorderSide(
                              color: colors.outline,
                              width: i % 9 == 8 ? 2 : 0,
                            ),
                            bottom: BorderSide(
                              color: colors.outline,
                              width: i ~/ 9 == 8 ? 2 : 0,
                            ),
                          ),
                        ),
                        child: Center(
                          child: Text(board[i] == 0 ? '' : '${board[i]}'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (var n = 1; n <= 9; n++)
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            board[selected] = n;
                            code = null;
                          }),
                    child: Text('$n'),
                  ),
                IconButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          board[selected] = 0;
                          code = null;
                        }),
                  icon: const Icon(Icons.backspace_outlined),
                  tooltip: 'erase'.tr,
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final d in Difficulty.values)
                  ChoiceChip(
                    label: Text(d.translationKey.tr),
                    selected: difficulty == d,
                    onSelected: busy
                        ? null
                        : (_) => setState(() {
                            difficulty = d;
                            code = null;
                          }),
                  ),
              ],
            ),
            FilledButton(
              onPressed: busy ? null : validate,
              child: Text('apply'.tr),
            ),
            if (busy) const LinearProgressIndicator(),
            if (code != null) ...[
              SelectableText(code!),
              FilledButton(
                onPressed: () => Navigator.pop(context, code),
                child: Text('play'.tr),
              ),
              OutlinedButton(
                onPressed: () async {
                  final box = context.findRenderObject() as RenderBox?;
                  try {
                    await SharePlus.instance.share(
                      ShareParams(
                        text: code!,
                        sharePositionOrigin: box == null
                            ? null
                            : box.localToGlobal(Offset.zero) & box.size,
                      ),
                    );
                  } catch (_) {}
                },
                child: Text('surface_friend_challenge'.tr),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ChallengeStats extends StatelessWidget {
  const ChallengeStats({super.key, required this.records, required this.now});
  final List<Map<String, dynamic>> records;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final heat = mistakeHeat(records);
    final peak = heat.fold<int>(0, (a, b) => math.max(a, b));
    final colors = Theme.of(context).colorScheme;
    final season = now.month == 12 || now.month == 1;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'surface_mistake_analysis'.tr,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('surface_mistake_help'.tr),
            if (peak == 0)
              const Text('—')
            else
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 81,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 9,
                          ),
                      itemBuilder: (_, i) => Container(
                        margin: const EdgeInsets.all(1),
                        color: Color.lerp(
                          colors.surfaceContainerHighest,
                          colors.errorContainer,
                          heat[i] / peak,
                        ),
                        child: Center(
                          child: Text(
                            heat[i] == 0 ? '' : '${heat[i]}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text('${'surface_endless'.tr}: ${endlessRun(records)}'),
            if (season)
              Text(
                'surface_season'.tr,
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<XFile> calendarShareCard(
  DateTime month,
  Set<String> wins,
  String title,
  String caption,
  List<String> weekdays,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 720, 760),
    Paint()..color = const Color(0xffe4f3eb),
  );
  void text(String value, double x, double y, double size, Color color) {
    final p = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 650);
    p.paint(canvas, Offset(x - p.width / 2, y));
    p.dispose();
  }

  const ink = Color(0xff123f3a);
  text(title, 360, 30, 38, ink);
  text(
    '${month.year}-${month.month.toString().padLeft(2, '0')}',
    360,
    85,
    32,
    ink,
  );
  final count = DateTime.utc(month.year, month.month + 1, 0).day;
  final start = DateTime.utc(month.year, month.month).weekday - 1;
  int done = 0;
  for (var i = 0; i < 7; i++) {
    text(weekdays[(i + 1) % 7], 72 + 96.0 * i, 150, 22, ink);
  }
  for (var day = 1; day <= count; day++) {
    final index = start + day - 1;
    final x = 72 + 96.0 * (index % 7), y = 205 + 78.0 * (index ~/ 7);
    final won = wins.contains(
      utcDay(DateTime.utc(month.year, month.month, day)),
    );
    if (won) done++;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y + 18), width: 82, height: 64),
        const Radius.circular(12),
      ),
      Paint()..color = won ? ink : Colors.white,
    );
    text('$day', x, y, 25, won ? Colors.white : ink);
  }
  text('$caption · $done/$count', 360, 690, 27, ink);
  final picture = recorder.endRecording();
  final image = await picture.toImage(720, 760);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw StateError('Image encoding failed');
    return XFile.fromData(
      bytes.buffer.asUint8List(),
      mimeType: 'image/png',
      name: 'daily-sudoku-calendar.png',
    );
  } finally {
    image.dispose();
    picture.dispose();
  }
}

class HintExplanation extends StatefulWidget {
  const HintExplanation({
    super.key,
    required this.explanation,
    required this.location,
    required this.answer,
  });
  final String explanation, location, answer;
  @override
  State<HintExplanation> createState() => _HintExplanationState();
}

class _HintExplanationState extends State<HintExplanation> {
  bool revealed = false;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.explanation),
        const SizedBox(height: 8),
        Text(widget.location),
        if (revealed)
          Text(widget.answer)
        else
          TextButton(
            onPressed: () => setState(() => revealed = true),
            child: Text('surface_reveal_step'.tr),
          ),
      ],
    ),
  );
}
