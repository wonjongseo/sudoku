import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:daily_sudoku/app/ui/ad_test_panel.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:daily_sudoku/app/core/app_translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdService extends AdService {
  _FakeAdService({required this.earned}) {
    ready = true;
  }

  final bool earned;
  int calls = 0;

  @override
  Future<bool> reward() async {
    calls++;
    return earned;
  }
}

void main() {
  tearDown(Get.reset);
  test('demo mode honors an explicit release opt-in', () {
    const requested = bool.fromEnvironment('ADMOB_TEST_MODE');
    expect(AdService.forceTestAds, requested);
    expect(AdService.testMode, !kReleaseMode || requested);
    if (AdService.testMode) {
      expect(
        AdService.bannerId.startsWith('ca-app-pub-3940256099942544/'),
        isTrue,
      );
      expect(
        AdService.rewardId.startsWith('ca-app-pub-3940256099942544/'),
        isTrue,
      );
    }
  });

  testWidgets('test reward callback reports success', (tester) async {
    final service = _FakeAdService(earned: true);
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('ko'),
        home: Scaffold(body: AdTestPanel(service: service)),
      ),
    );
    await tester.tap(find.text('보상형 광고 테스트'));
    await tester.pumpAndSettle();
    expect(service.calls, 1);
    expect(find.text('보상 콜백 수신 성공 (실제 게임 보상 없음)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    service.dispose();
  });

  testWidgets('failed or incomplete ad reports no reward', (tester) async {
    final service = _FakeAdService(earned: false);
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('ko'),
        home: Scaffold(body: AdTestPanel(service: service)),
      ),
    );
    await tester.tap(find.text('보상형 광고 테스트'));
    await tester.pumpAndSettle();
    expect(service.calls, 1);
    expect(find.text('보상 없음: 광고 로딩 실패 또는 시청 미완료'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    service.dispose();
  });
}
