import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Presentation only: result saving and game navigation remain in AppShell.
class GameOverView extends StatelessWidget {
  const GameOverView({
    super.key,
    required this.difficulty,
    required this.elapsed,
    required this.mistakes,
    required this.hints,
    required this.onTryAgain,
    required this.onShare,
    required this.onReplay,
    required this.onPuzzleCode,
    required this.onRecords,
    this.onRetrySave,
    this.saving = false,
  });

  final String difficulty;
  final String elapsed;
  final int mistakes;
  final int hints;
  final VoidCallback? onTryAgain;
  final VoidCallback? onShare;
  final VoidCallback? onReplay;
  final VoidCallback? onPuzzleCode;
  final VoidCallback onRecords;
  final VoidCallback? onRetrySave;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, bounds) {
        final compact = bounds.maxHeight < 630;
        final wide = bounds.maxWidth >= 700 && compact;
        final illustration = _HopefulMascot(
          size: wide ? 174 : (compact ? 122 : 168),
        );
        final message = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'lossTitle'.tr,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'lossLimit'.tr,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'lossEncourage'.tr,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
          ],
        );
        return Center(
          child: SingleChildScrollView(
            key: const ValueKey('gameOverScroll'),
            padding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: compact ? 8 : 20,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 680 : 420),
              child: Container(
                key: const ValueKey('warmGameOver'),
                padding: EdgeInsets.all(compact ? 12 : 20),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (wide)
                      Row(
                        children: [
                          illustration,
                          const SizedBox(width: 16),
                          Expanded(child: message),
                        ],
                      )
                    else ...[
                      illustration,
                      const SizedBox(height: 4),
                      message,
                    ],
                    SizedBox(height: compact ? 10 : 18),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0xff303e38)
                            : const Color(0xffe8f4ec),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Column(
                          children: [
                            Text(
                              difficulty,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 18,
                              runSpacing: 10,
                              children: [
                                _ResultMetric(
                                  icon: Icons.timer_outlined,
                                  value: elapsed,
                                  label: 'time'.tr,
                                ),
                                _ResultMetric(
                                  icon: Icons.favorite_border,
                                  value: '$mistakes/3',
                                  label: 'mistakes'.tr,
                                ),
                                _ResultMetric(
                                  icon: Icons.lightbulb_outline,
                                  value: '$hints',
                                  label: 'hints'.tr,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const ValueKey('lossTryAgain'),
                        onPressed: onTryAgain,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'lossTryAgain'.tr,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                    if (saving)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: LinearProgressIndicator(),
                      )
                    else if (onRetrySave != null)
                      TextButton.icon(
                        onPressed: onRetrySave,
                        icon: const Icon(Icons.save_outlined),
                        label: Text('retry'.tr),
                      ),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 2,
                      children: [
                        TextButton(
                          key: const ValueKey('lossReplay'),
                          onPressed: onReplay,
                          child: Text('replay'.tr, textAlign: TextAlign.center),
                        ),
                        TextButton(
                          key: const ValueKey('lossShare'),
                          onPressed: onShare,
                          child: Text('share'.tr, textAlign: TextAlign.center),
                        ),
                        TextButton(
                          key: const ValueKey('lossPuzzleCode'),
                          onPressed: onPuzzleCode,
                          child: Text(
                            'puzzleCode'.tr,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        TextButton(
                          key: const ValueKey('lossRecords'),
                          onPressed: onRecords,
                          child: Text(
                            'records'.tr,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ResultMetric extends StatelessWidget {
  const _ResultMetric({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(height: 3),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// A small, original Sudoku mascot. Finite animation, no image assets or timers.
class _HopefulMascot extends StatelessWidget {
  const _HopefulMascot({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget paint(double progress) => CustomPaint(
      key: const ValueKey('lossMascot'),
      size: Size.square(size),
      painter: _MascotPainter(progress: progress, dark: dark),
    );

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: MediaQuery.disableAnimationsOf(context)
            ? paint(1)
            : TweenAnimationBuilder<double>(
                key: const ValueKey('lossMascotAnimation'),
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 1400),
                builder: (context, progress, _) => paint(progress),
              ),
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  const _MascotPainter({required this.progress, required this.dark});
  final double progress;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 180, size.height / 180);
    final fill = Paint()..isAntiAlias = true;
    final line = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2.8
      ..color = const Color(0xff38665a);
    final ink = const Color(0xff254e45);

    // Soft backdrop and ground shadow help the mascot read in both themes.
    fill.color = dark ? const Color(0xff354b42) : const Color(0xffffefdb);
    canvas.drawCircle(const Offset(90, 86), 76, fill);
    fill.color = dark ? const Color(0xff203b32) : const Color(0xffdecfc0);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(90, 155), width: 84, height: 11),
      fill,
    );

    final entrance = Curves.easeOutBack.transform(
      (progress / .56).clamp(0.0, 1.0).toDouble(),
    );
    final smile = Curves.easeInOut.transform(
      ((progress - .31) / .44).clamp(0.0, 1.0).toDouble(),
    );
    final bounce = math.sin(entrance * math.pi) * 9;
    canvas.save();
    canvas.translate(90, 89 - bounce);
    canvas.rotate(-.13 * (1 - entrance));
    canvas.scale(.75 + .25 * entrance);
    canvas.translate(-90, -89);

    // Two little feet and arms.
    fill.color = const Color(0xff77ae93);
    for (final x in [67.0, 113.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, 143), width: 25, height: 16),
          const Radius.circular(8),
        ),
        fill,
      );
    }
    canvas.drawLine(const Offset(44, 104), const Offset(30, 113), line);
    canvas.drawLine(
      const Offset(136, 104),
      Offset(148, 111 - 15 * smile),
      line,
    );
    fill.color = const Color(0xff9ed9b8);
    canvas.drawCircle(const Offset(29, 114), 5, fill);
    canvas.drawCircle(Offset(149, 111 - 15 * smile), 5, fill);

    // Rounded 3×3 tile: Sudoku motif across the top, face at the bottom.
    final tile = RRect.fromRectAndRadius(
      const Rect.fromLTWH(43, 35, 94, 107),
      const Radius.circular(24),
    );
    fill.color = const Color(0xffb9ecd0);
    canvas.drawRRect(tile, fill);
    canvas.drawRRect(tile, line);
    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 3; c++) {
        fill.color = (r + c) % 3 == 0
            ? const Color(0xff69b393)
            : const Color(0xffe9faf0);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(65.0 + c * 18, 49.0 + r * 14, 14, 11),
            const Radius.circular(3),
          ),
          fill,
        );
      }
    }

    final blink = (1 - (progress - .39).abs() / .055)
        .clamp(0.0, 1.0)
        .toDouble();
    fill.color = ink;
    for (final x in [72.0, 108.0]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, 105),
          width: 7,
          height: 10 - 8 * blink,
        ),
        fill,
      );
    }
    fill.color = const Color(0xffeda493);
    canvas.drawOval(const Rect.fromLTWH(55, 111, 15, 8), fill);
    canvas.drawOval(const Rect.fromLTWH(110, 111, 15, 8), fill);
    line.color = ink;
    final mouth = Path()
      ..moveTo(82, 121)
      ..quadraticBezierTo(90, 111 + 20 * smile, 98, 121);
    canvas.drawPath(mouth, line);
    canvas.restore();

    // Little heart and stars appear as the expression recovers.
    final glow = Curves.easeOut.transform(
      ((progress - .45) / .55).clamp(0.0, 1.0).toDouble(),
    );
    if (glow > 0) {
      fill.color = const Color(0xffe69d93);
      canvas.save();
      canvas.translate(145, 40 - 8 * glow);
      canvas.scale(glow);
      final heart = Path()
        ..moveTo(0, 11)
        ..cubicTo(-20, -3, -9, -17, 0, -7)
        ..cubicTo(9, -17, 20, -3, 0, 11)
        ..close();
      canvas.drawPath(heart, fill);
      canvas.restore();
      fill.color = const Color(0xffe5ad57);
      for (final star in [const Offset(34, 54), const Offset(153, 80)]) {
        final radius = 7 * glow;
        final path = Path()
          ..moveTo(star.dx, star.dy - radius)
          ..quadraticBezierTo(
            star.dx + 1,
            star.dy - 1,
            star.dx + radius,
            star.dy,
          )
          ..quadraticBezierTo(
            star.dx + 1,
            star.dy + 1,
            star.dx,
            star.dy + radius,
          )
          ..quadraticBezierTo(
            star.dx - 1,
            star.dy + 1,
            star.dx - radius,
            star.dy,
          )
          ..quadraticBezierTo(
            star.dx - 1,
            star.dy - 1,
            star.dx,
            star.dy - radius,
          )
          ..close();
        canvas.drawPath(path, fill);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MascotPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.dark != dark;
}
