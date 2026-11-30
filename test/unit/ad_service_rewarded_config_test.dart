import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('registered Android and iOS rewarded units are valid in release', () {
    for (final id in [
      'ca-app-pub-9712392194582442/6691236005',
      'ca-app-pub-9712392194582442/7899220943',
    ]) {
      expect(AdService.isUnitUsable(id, release: true), isTrue);
    }
  });

  test('rewarded mock units are valid only outside release', () {
    for (final id in [
      'ca-app-pub-3940256099942544/5224354917',
      'ca-app-pub-3940256099942544/1712485313',
    ]) {
      expect(AdService.isUnitUsable(id, release: false), isTrue);
      expect(AdService.isUnitUsable(id, release: true), isFalse);
    }
    expect(AdService.isUnitUsable('', release: true), isFalse);
  });
}
