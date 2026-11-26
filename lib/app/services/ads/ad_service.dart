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
  static bool get supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static String get bannerId => Platform.isAndroid
      ? (kReleaseMode
            ? const String.fromEnvironment(
                'ADMOB_ANDROID_BANNER',
                defaultValue: 'ca-app-pub-3940256099942544/6300978111',
              )
            : 'ca-app-pub-3940256099942544/6300978111')
      : (kReleaseMode
            ? const String.fromEnvironment(
                'ADMOB_IOS_BANNER',
                defaultValue: 'ca-app-pub-3940256099942544/2934735716',
              )
            : 'ca-app-pub-3940256099942544/2934735716');
  static String get rewardId => Platform.isAndroid
      ? (kReleaseMode
            ? const String.fromEnvironment(
                'ADMOB_ANDROID_REWARD',
                defaultValue: 'ca-app-pub-3940256099942544/5224354917',
              )
            : 'ca-app-pub-3940256099942544/5224354917')
      : (kReleaseMode
            ? const String.fromEnvironment(
                'ADMOB_IOS_REWARD',
                defaultValue: 'ca-app-pub-3940256099942544/1712485313',
              )
            : 'ca-app-pub-3940256099942544/1712485313');

  Future<void> start() async {
    if (!supported) return;
    final done = Completer<void>();
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          ConsentForm.loadAndShowConsentFormIfRequired((error) {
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
    if (!supported) return;
    final done = Completer<void>();
    try {
      ConsentForm.showPrivacyOptionsForm((error) {
        if (!done.isCompleted) done.complete();
      });
      await done.future.timeout(const Duration(seconds: 30));
      await _refresh();
    } catch (_) {}
  }

  Future<bool> reward() async {
    if (!ready || _rewardBusy) return false;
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
          onAdFailedToLoad: (_) => finish(false),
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
  @override
  void initState() {
    super.initState();
    widget.service.addListener(_update);
    _update();
  }

  void _update() {
    if (!widget.service.ready) {
      _ad?.dispose();
      _ad = null;
      if (mounted) setState(() => _loaded = false);
      return;
    }
    if (_ad != null) return;
    _ad = BannerAd(
      size: AdSize.banner,
      adUnitId: AdService.bannerId,
      request: const AdRequest(nonPersonalizedAds: true),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted && identical(ad, _ad)) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          if (identical(ad, _ad)) {
            _ad = null;
            if (mounted) setState(() => _loaded = false);
          }
        },
      ),
    )..load();
  }

  @override
  void dispose() {
    widget.service.removeListener(_update);
    _ad?.dispose();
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
