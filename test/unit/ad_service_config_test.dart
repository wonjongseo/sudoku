import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const banner = 'ca-app-pub-9712392194582442/9445090537';
  const testBanner = 'ca-app-pub-3940256099942544/2934735716';
  const testReward = 'ca-app-pub-3940256099942544/1712485313';

  test('release banner can be enabled without a rewarded ad unit', () {
    expect(AdService.isUnitUsable(banner, release: true), isTrue);
    expect(AdService.isUnitUsable('', release: true), isFalse);
    expect(AdService.isUnitUsable(testReward, release: true), isFalse);
  });

  test('release refuses test units and invalid or app-level IDs', () {
    for (final id in [
      testBanner,
      testReward,
      'REPLACE_ME',
      'ca-app-pub-9712392194582442~1758172208',
      ' ',
    ]) {
      expect(AdService.isUnitUsable(id, release: true), isFalse);
    }
  });

  test('Google demo units are usable during development', () {
    expect(AdService.isUnitUsable(testBanner, release: false), isTrue);
    expect(AdService.isUnitUsable(testReward, release: false), isTrue);
  });
}
