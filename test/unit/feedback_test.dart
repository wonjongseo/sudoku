import 'package:daily_sudoku/app/ui/feedback_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('daily_sudoku/surface');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('feedback email preserves Unicode and reserved characters', () {
    const subject = 'Daily Sudoku - 문의 & 不具合';
    const body = '再現手順\nA+B & C? #1';
    final uri = feedbackMailUri(subject, body);
    expect(uri.scheme, 'mailto');
    expect(uri.path, feedbackAddress);
    expect(uri.queryParameters, {'subject': subject, 'body': body});
    expect(uri.toString(), contains('%20'));
  });

  test('email launch returns native success or failure', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'openSupportEmail');
      expect(Uri.parse(call.arguments as String).path, feedbackAddress);
      return true;
    });
    expect(await openFeedbackEmail('Bug', 'Steps'), isTrue);
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    expect(await openFeedbackEmail('Bug', 'Steps'), isFalse);
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
    expect(await openFeedbackEmail('Bug', 'Steps'), isFalse);
    messenger.setMockMethodCallHandler(channel, null);
    expect(await openFeedbackEmail('Bug', 'Steps'), isFalse);
  });
}
