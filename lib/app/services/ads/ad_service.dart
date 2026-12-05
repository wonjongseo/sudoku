import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdService extends ChangeNotifier {
  bool ready = false;
  bool _initialized = false;
  bool privacyRequired = false;
  bool _rewardBusy = false;
  bool _consentResolved = false;
  Future<void>? _starting;
  DateTime? _lastConsentAttempt;

  // Initialize when at least one ad format is available.
  // Only explicit test builds may request sample ad units in release.
  static const bool forceTestAds = bool.fromEnvironment(
    'ADMOB_TEST_MODE',
    defaultValue: false,
  );
  static const bool testMode = !kReleaseMode || forceTestAds;

  static bool get configured => bannerConfigured || rewardConfigured;

  static bool get bannerConfigured =>
      supported && isUnitUsable(bannerId, release: !testMode);

  static bool get rewardConfigured =>
      supported && isUnitUsable(rewardId, release: !testMode);

  @visibleForTesting
  static bool isUnitUsable(String id, {required bool release}) =>
      RegExp(r'^ca-app-pub-[0-9]+/[0-9]+$').hasMatch(id) &&
      (!release || !id.startsWith('ca-app-pub-3940256099942544/'));
  static bool get supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static String get bannerId => Platform.isAndroid
      ? (!testMode
            ? const String.fromEnvironment(
                'ADMOB_ANDROID_BANNER',
                defaultValue: 'ca-app-pub-9712392194582442/3166923960',
              )
            : 'ca-app-pub-3940256099942544/6300978111')
      : (!testMode
            ? const String.fromEnvironment(
                'ADMOB_IOS_BANNER',
                defaultValue: 'ca-app-pub-9712392194582442/9445090537',
              )
            : 'ca-app-pub-3940256099942544/2934735716');
  static String get rewardId => Platform.isAndroid
      ? (!testMode
            ? const String.fromEnvironment(
                'ADMOB_ANDROID_REWARD',
                defaultValue: 'ca-app-pub-9712392194582442/6691236005',
              )
            : 'ca-app-pub-3940256099942544/5224354917')
      : (!testMode
            ? const String.fromEnvironment(
                'ADMOB_IOS_REWARD',
                defaultValue: 'ca-app-pub-9712392194582442/7899220943',
              )
            : 'ca-app-pub-3940256099942544/1712485313');

  Future<void> start() async {
    if (!configured || (testMode ? ready : _consentResolved)) return;
    if (_starting != null) return _starting!;
    final task = testMode ? _startTestAds() : _startConsent();
    _starting = task;
    try {
      await task;
    } finally {
      if (identical(_starting, task)) _starting = null;
    }
  }

  Future<void> resume() async {
    if (!configured || ready || _starting != null) return;
    if (_lastConsentAttempt != null &&
        DateTime.now().difference(_lastConsentAttempt!) <
            const Duration(seconds: 30)) {
      return;
    }
    try {
      if (_consentResolved) {
        _lastConsentAttempt = DateTime.now();
        await _refresh();
      } else {
        await start();
      }
    } catch (_) {
      // Retry on a future foreground event; gameplay remains available.
    }
  }

  // Sample ad units are independent of the publisher's AdMob account.
  // This path is for local development only, never production traffic.
  Future<void> _startTestAds() async {
    if (!testMode ||
        !supported ||
        !bannerId.startsWith('ca-app-pub-3940256099942544/') ||
        !rewardId.startsWith('ca-app-pub-3940256099942544/')) {
      return;
    }
    _lastConsentAttempt = DateTime.now();
    privacyRequired = false;
    try {
      if (!_initialized) {
        await MobileAds.instance.initialize();
        _initialized = true;
      }
      ready = true;
      debugPrint('[AdMob TEST] SDK initialized. Sample IDs only.');
    } catch (error) {
      ready = false;
      debugPrint('[AdMob TEST] SDK initialization failed: $error');
    }
    notifyListeners();
  }

  Future<void> _startConsent() async {
    _lastConsentAttempt = DateTime.now();
    final done = Completer<void>();
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          ConsentForm.loadAndShowConsentFormIfRequired((error) {
            _consentResolved = error == null;
            if (!done.isCompleted) done.complete();
          });
        },
        (error) {
          if (!done.isCompleted) done.complete();
        },
      );
      await done.future.timeout(const Duration(seconds: 30));
      await _refresh();
    } catch (_) {
      // Offline play must remain available even if consent/ads fail.
    }
  }

  Future<void> _refresh() async {
    privacyRequired =
        await ConsentInformation.instance
            .getPrivacyOptionsRequirementStatus() ==
        PrivacyOptionsRequirementStatus.required;
    final canRequest = await ConsentInformation.instance.canRequestAds();
    if (canRequest && !_initialized) {
      await MobileAds.instance.initialize();
      _initialized = true;
    }
    ready = canRequest && _initialized;
    notifyListeners();
  }

  Future<void> showPrivacyOptions() async {
    if (testMode || !configured || _starting != null) return;
    final done = Completer<void>();
    ready = false;
    notifyListeners();
    try {
      ConsentForm.showPrivacyOptionsForm((error) {
        if (!done.isCompleted) done.complete();
      });
      await done.future.timeout(const Duration(seconds: 30));
      await _refresh();
    } catch (_) {
      _consentResolved = false;
    }
  }

  Future<bool> reward() async {
    if (!ready || !rewardConfigured || _rewardBusy) return false;
    _rewardBusy = true;
    final done = Completer<bool>();
    Timer? loadTimeout;
    var earned = false;
    var expired = false;
    void finish(bool result) {
      if (!done.isCompleted) done.complete(result);
    }

    try {
      loadTimeout = Timer(const Duration(seconds: 20), () {
        expired = true;
        finish(false);
      });
      await RewardedAd.load(
        adUnitId: rewardId,
        request: const AdRequest(nonPersonalizedAds: true),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdFailedToLoad: (error) {
            if (testMode) {
              debugPrint(
                '[AdMob TEST] Reward load failed: ${error.code} ${error.message}',
              );
            }
            finish(false);
          },
          onAdLoaded: (ad) async {
            loadTimeout?.cancel();
            if (expired) {
              ad.dispose();
              return;
            }
            ad.fullScreenContentCallback = FullScreenContentCallback(
              onAdDismissedFullScreenContent: (ad) {
                ad.dispose();
                finish(earned);
              },
              onAdFailedToShowFullScreenContent: (ad, error) {
                ad.dispose();
                finish(false);
              },
            );
            try {
              await ad.show(onUserEarnedReward: (_, reward) => earned = true);
            } catch (_) {
              ad.dispose();
              finish(false);
            }
          },
        ),
      );
      // Do not time out and grant a reward while an ad is on screen.
      return await done.future;
    } catch (_) {
      expired = true;
      return false;
    } finally {
      loadTimeout?.cancel();
      _rewardBusy = false;
    }
  }
}

class SudokuBanner extends StatefulWidget {
  const SudokuBanner({required this.service, super.key});
  final AdService service;
  @override
  State<SudokuBanner> createState() => _SudokuBannerState();
}

class _SudokuBannerState extends State<SudokuBanner> {
  BannerAd? _ad;
  bool _loaded = false;
  Timer? _retry;
  int _failures = 0;

  void _scheduleRetry() {
    if (!mounted ||
        !widget.service.ready ||
        !AdService.bannerConfigured ||
        _retry != null) {
      return;
    }
    // Bound retries to 1 minute, avoiding a tight loop when offline.
    final delay = (5 * (1 << _failures.clamp(0, 4))).clamp(5, 60);
    _failures++;
    _retry = Timer(Duration(seconds: delay), () {
      _retry = null;
      if (mounted) _update();
    });
  }

  void _onLoadFailure(Ad ad) {
    if (!identical(ad, _ad)) return;
    ad.dispose();
    _ad = null;
    if (mounted) {
      setState(() => _loaded = false);
      _scheduleRetry();
    }
  }

  @override
  void initState() {
    super.initState();
    widget.service.addListener(_update);
    _update();
  }

  void _update() {
    if (!widget.service.ready || !AdService.bannerConfigured) {
      _retry?.cancel();
      _retry = null;
      _failures = 0;
      _ad?.dispose();
      _ad = null;
      if (mounted) setState(() => _loaded = false);
      return;
    }
    if (_ad != null || _retry != null) return;
    final ad = BannerAd(
      size: AdSize.banner,
      adUnitId: AdService.bannerId,
      request: const AdRequest(nonPersonalizedAds: true),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted && identical(ad, _ad)) {
            _failures = 0;
            if (AdService.testMode) {
              debugPrint('[AdMob TEST] Banner loaded.');
            }
            setState(() => _loaded = true);
          }
        },
        onAdFailedToLoad: (ad, error) {
          if (AdService.testMode) {
            debugPrint(
              '[AdMob TEST] Banner load failed: ${error.code} ${error.message}',
            );
          }
          _onLoadFailure(ad);
        },
      ),
    );
    _ad = ad;
    unawaited(ad.load().catchError((Object _) => _onLoadFailure(ad)));
  }

  @override
  void dispose() {
    widget.service.removeListener(_update);
    _retry?.cancel();
    _ad?.dispose();
    _ad = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _loaded &&
          _ad != null &&
          MediaQuery.sizeOf(context).width >= _ad!.size.width
      ? Center(
          child: SizedBox(
            width: _ad!.size.width.toDouble(),
            height: _ad!.size.height.toDouble(),
            child: AdWidget(ad: _ad!),
          ),
        )
      : const SizedBox.shrink();
}
