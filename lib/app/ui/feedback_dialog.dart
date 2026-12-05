import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

const feedbackAddress = 'visionwill3322@gmail.com';
const _channel = MethodChannel('daily_sudoku/surface');

Uri feedbackMailUri(String subject, String body) => Uri(
  scheme: 'mailto',
  path: feedbackAddress,
  query:
      'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
);

Future<bool> openFeedbackEmail(String subject, String body) async {
  try {
    return await _channel.invokeMethod<bool>(
          'openSupportEmail',
          feedbackMailUri(subject, body).toString(),
        ) ??
        false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}

Future<void> showFeedbackDialog(
  BuildContext context, {
  required bool bug,
}) async {
  final title = (bug ? 'surface_feedback_bug' : 'surface_feedback_contact').tr;
  final subject = 'Daily Sudoku - $title';
  final body = [
    'surface_feedback_details'.tr,
    '',
    if (bug) ...[
      'surface_feedback_steps'.tr,
      '',
      'surface_feedback_environment'.tr,
      '',
    ],
  ].join('\n\n');
  final template = '$feedbackAddress\n$subject\n\n$body';
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      String? message;
      bool busy = false;
      return StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SelectableText(template),
                const SizedBox(height: 12),
                Text('surface_feedback_note'.tr),
                if (message != null) ...[
                  const SizedBox(height: 12),
                  Semantics(liveRegion: true, child: Text(message!)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialogContext),
              child: Text('close'.tr),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      try {
                        await Clipboard.setData(ClipboardData(text: template));
                        if (context.mounted) {
                          update(() => message = 'surface_feedback_copied'.tr);
                        }
                      } on PlatformException {
                        if (context.mounted) {
                          update(
                            () => message = 'surface_feedback_copy_failed'.tr,
                          );
                        }
                      } on MissingPluginException {
                        if (context.mounted) {
                          update(
                            () => message = 'surface_feedback_copy_failed'.tr,
                          );
                        }
                      }
                    },
              child: Text('surface_feedback_copy'.tr),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      update(() {
                        busy = true;
                        message = null;
                      });
                      final opened = await openFeedbackEmail(subject, body);
                      if (!context.mounted) return;
                      update(() {
                        busy = false;
                        if (!opened) {
                          message = 'surface_feedback_unavailable'.tr;
                        }
                      });
                    },
              child: Text('surface_feedback_open'.tr),
            ),
          ],
        ),
      );
    },
  );
}
