import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

Future<void> showPuzzleCode(BuildContext context, String code) async {
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('puzzleCode'.tr),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(data: code, size: 200, backgroundColor: Colors.white),
            SelectableText(code),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('close'.tr),
        ),
        FilledButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (context.mounted) Navigator.pop(context);
          },
          child: Text('copyCode'.tr),
        ),
      ],
    ),
  );
}

class PuzzleScanner extends StatefulWidget {
  const PuzzleScanner({super.key});
  @override
  State<PuzzleScanner> createState() => _PuzzleScannerState();
}

class _PuzzleScannerState extends State<PuzzleScanner> {
  bool _done = false;
  final controller = MobileScannerController(formats: [BarcodeFormat.qrCode]);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('scanCode'.tr)),
    body: MobileScanner(
      controller: controller,
      onDetect: (capture) {
        if (_done) return;
        for (final barcode in capture.barcodes) {
          final value = barcode.rawValue;
          if (value == null) continue;
          _done = true;
          Navigator.pop(context, value);
          break;
        }
      },
    ),
  );
}

/// Replays persisted state frames without changing the active game.
class ReplayPage extends StatefulWidget {
  const ReplayPage({
    required this.frames,
    required this.puzzle,
    this.notes = const [],
    this.allowRestore = false,
    super.key,
  });
  final List<List<int>> frames;
  final List<int> puzzle;
  final List<List<List<int>>> notes;
  final bool allowRestore;
  @override
  State<ReplayPage> createState() => _ReplayPageState();
}

class _ReplayPageState extends State<ReplayPage> {
  int step = 0;
  @override
  Widget build(BuildContext context) {
    final board = widget.frames[step];
    return Scaffold(
      appBar: AppBar(title: Text('replay'.tr)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GridView.count(
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 9,
                    children: [
                      for (var i = 0; i < 81; i++)
                        Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                              right: BorderSide(
                                color: Theme.of(context).colorScheme.outline,
                                width: i % 3 == 2 ? 2 : .5,
                              ),
                              bottom: BorderSide(
                                color: Theme.of(context).colorScheme.outline,
                                width: i ~/ 9 % 3 == 2 ? 2 : .5,
                              ),
                            ),
                          ),
                          child: Text(
                            board[i] == 0
                                ? (widget.notes.length > step &&
                                          widget.notes[step].length == 81
                                      ? widget.notes[step][i].join(' ')
                                      : '')
                                : '${board[i]}',
                            style: TextStyle(
                              fontSize: board[i] == 0 ? 9 : null,
                              fontWeight: widget.puzzle[i] != 0
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Text(
              '${step + 1} / ${widget.frames.length}',
              textAlign: TextAlign.center,
            ),
            if (widget.frames.length > 1)
              Slider(
                value: step.toDouble(),
                min: 0,
                max: (widget.frames.length - 1).toDouble(),
                divisions: widget.frames.length - 1,
                onChanged: (value) => setState(() => step = value.round()),
              ),
            if (widget.allowRestore)
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, step),
                icon: const Icon(Icons.restore),
                label: Text('apply'.tr),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'undo'.tr,
                  onPressed: step == 0 ? null : () => setState(() => step--),
                  icon: const Icon(Icons.skip_previous),
                ),
                IconButton(
                  tooltip: 'redo'.tr,
                  onPressed: step == widget.frames.length - 1
                      ? null
                      : () => setState(() => step++),
                  icon: const Icon(Icons.skip_next),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
