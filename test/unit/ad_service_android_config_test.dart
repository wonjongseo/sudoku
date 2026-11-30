import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android production banner is usable without rewarded ID', () {
    expect(
      AdService.isUnitUsable(
        'ca-app-pub-9712392194582442/3166923960',
        release: true,
      ),
      isTrue,
    );
    expect(AdService.isUnitUsable('', release: true), isFalse);
  });

  test('Android test ad units cannot run in release', () {
    for (final id in [
      'ca-app-pub-3940256099942544/6300978111',
      'ca-app-pub-3940256099942544/5224354917',
    ]) {
      expect(AdService.isUnitUsable(id, release: true), isFalse);
      expect(AdService.isUnitUsable(id, release: false), isTrue);
    }
  });

  test('An AdMob App ID is not an ad unit ID', () {
    expect(
      AdService.isUnitUsable(
        'ca-app-pub-9712392194582442~3057957803',
        release: true,
      ),
      isFalse,
    );
  });
}
