import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';

import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Optional consumable support: never grants game advantages.
class SupportService extends GetxController {
  static const productIds = <String>{
    'com.dailygrid.sudoku.support.small',
    'com.dailygrid.sudoku.support.medium',
    'com.dailygrid.sudoku.support.large',
  };

  static const removeAdsId = 'com.dailygrid.sudoku.remove_ads';
  static const _entitlementKey = 'store_banner_removed_v1';
  final bannerRemoved = false.obs;
  final entitlementLoaded = false.obs;
  final removeAdsProduct = Rxn<ProductDetails>();

  SupportService({bool? enabled})
    : _enabled = enabled ?? (!kIsWeb && (Platform.isAndroid || Platform.isIOS));
  final bool _enabled;
  InAppPurchase get _store => InAppPurchase.instance;
  final products = <ProductDetails>[].obs;
  final available = false.obs;
  final busy = false.obs;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  void Function(bool)? _onComplete;
  Future<void>? _query;
  bool _handling = false;
  Future<void> _purchaseQueue = Future.value();
  bool _checkingEntitlement = false;
  int _purchaseRevision = 0;

  Future<void> initialize({required void Function(bool) onComplete}) async {
    _onComplete = onComplete;
    if (!_enabled) {
      entitlementLoaded.value = true;
      return;
    }
    if (!entitlementLoaded.value) {
      try {
        bannerRemoved.value =
            (await SharedPreferences.getInstance()).getBool(_entitlementKey) ??
            false;
      } catch (_) {}
      entitlementLoaded.value = true;
    }
    try {
      _subscription ??= _store.purchaseStream.listen(
        (purchases) {
          // The stream may emit again before an async completion finishes.
          _purchaseQueue = _purchaseQueue.then(
            (_) => _handlePurchases(purchases),
          );
        },
        onError: (_) {
          busy.value = false;
          _onComplete?.call(false);
        },
      );
    } catch (_) {
      available.value = false;
      products.clear();
      return;
    }
    final future = _query ??= _loadProducts();
    try {
      await future;
      await refreshEntitlement();
    } finally {
      if (identical(_query, future)) _query = null;
    }
  }

  Future<void> _handlePurchases(List<PurchaseDetails> purchases) async {
    if (purchases.isEmpty) return;
    _handling = true;
    try {
      for (final purchase in purchases) {
        final removal = purchase.productID == removeAdsId;
        if (!removal && !productIds.contains(purchase.productID)) continue;
        if (purchase.status == PurchaseStatus.pending) {
          busy.value = true;
          continue;
        }
        final success =
            purchase.status == PurchaseStatus.purchased ||
            purchase.status == PurchaseStatus.restored;
        if (removal && success) {
          _purchaseRevision++;
          // iOS 15+ uses the OS verified transaction instead of an unverified callback.
          final iosStatus = Platform.isIOS ? await _iosEntitlement() : null;
          final verified = Platform.isIOS
              ? (iosStatus == 1
                    ? true
                    : iosStatus == 0
                    ? false
                    : null)
              : await _queryEntitlement();
          if (verified == true || (verified == null && !Platform.isIOS)) {
            await _cacheEntitlement(true);
          } else if (verified == false) {
            await _cacheEntitlement(false);
          } else {
            // StoreKit 1 compatibility: only a non-empty store verification payload.
            if (iosStatus != -2 ||
                purchase.verificationData.serverVerificationData.isEmpty) {
              busy.value = false;
              _onComplete?.call(false);
              continue;
            }
            await _cacheEntitlement(true);
          }
        }
        if (purchase.pendingCompletePurchase) {
          await _store.completePurchase(purchase);
        }
        busy.value = false;
        _onComplete?.call(success);
      }
    } catch (_) {
      busy.value = false;
      _onComplete?.call(false);
    } finally {
      _handling = false;
    }
  }

  Future<void> _cacheEntitlement(bool owned) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_entitlementKey, owned)) {
      throw StateError('Entitlement save failed');
    }
    bannerRemoved.value = owned;
  }

  Future<int?> _iosEntitlement() async {
    try {
      return await const MethodChannel('daily_sudoku/surface')
          .invokeMethod<int>('bannerEntitlement')
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      return null;
    }
  }

  Future<bool?> _queryEntitlement() async {
    if (!_enabled) return null;
    try {
      if (Platform.isIOS) {
        final status = await _iosEntitlement();
        return status == 1
            ? true
            : status == 0
            ? false
            : null;
      }
      if (Platform.isAndroid) {
        final addition = _store
            .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
        final response = await addition.queryPastPurchases().timeout(
          const Duration(seconds: 8),
        );
        if (response.error != null) return null;
        final matching = response.pastPurchases.where(
          (p) => p.productID == removeAdsId,
        );
        if (matching.any((p) => p.status == PurchaseStatus.pending)) {
          return null;
        }
        return matching.any(
          (p) =>
              p.status == PurchaseStatus.purchased ||
              p.status == PurchaseStatus.restored,
        );
      }
    } catch (_) {}
    return null;
  }

  /// Do not revoke cached ownership on timeout, offline errors or ambiguous iOS state.
  Future<void> refreshEntitlement() async {
    if (!_enabled ||
        !entitlementLoaded.value ||
        !available.value ||
        busy.value ||
        _handling ||
        _checkingEntitlement) {
      return;
    }
    _checkingEntitlement = true;
    final revision = _purchaseRevision;
    try {
      final owned = await _queryEntitlement();
      if (owned != null &&
          revision == _purchaseRevision &&
          !_handling &&
          !busy.value &&
          owned != bannerRemoved.value) {
        await _cacheEntitlement(owned);
      }
    } catch (_) {
    } finally {
      _checkingEntitlement = false;
    }
  }

  Future<void> _loadProducts() async {
    try {
      available.value = await _store.isAvailable();
      if (!available.value) {
        products.clear();
        removeAdsProduct.value = null;
        return;
      }
      final response = await _store.queryProductDetails({
        ...productIds,
        removeAdsId,
      });
      final removal = response.productDetails
          .where((p) => p.id == removeAdsId)
          .toList();
      removeAdsProduct.value = removal.isEmpty ? null : removal.first;
      products.assignAll(
        response.productDetails.where((p) => productIds.contains(p.id)),
      );
    } catch (_) {
      available.value = false;
      products.clear();
      removeAdsProduct.value = null;
    }
  }

  Future<void> support(ProductDetails product) async {
    if (!_enabled ||
        busy.value ||
        _handling ||
        !available.value ||
        !productIds.contains(product.id)) {
      return;
    }
    busy.value = true;
    try {
      final result = await _store.buyConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
        autoConsume: true,
      );
      if (!result) {
        busy.value = false;
        _onComplete?.call(false);
      }
    } catch (_) {
      busy.value = false;
      _onComplete?.call(false);
    }
  }

  Future<void> buyAdRemoval() async {
    final product = removeAdsProduct.value;
    if (!_enabled ||
        busy.value ||
        _handling ||
        bannerRemoved.value ||
        !available.value ||
        product == null) {
      return;
    }
    busy.value = true;
    try {
      final launched = await _store.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      if (!launched) {
        busy.value = false;
        _onComplete?.call(false);
      }
    } catch (_) {
      busy.value = false;
      _onComplete?.call(false);
    }
  }

  Future<void> restoreAdRemoval() async {
    if (!_enabled || busy.value || _handling || !available.value) return;
    busy.value = true;
    try {
      await _store.restorePurchases();
    } catch (_) {
      _onComplete?.call(false);
    } finally {
      busy.value = false;
    }
    await refreshEntitlement();
  }

  @override
  void onClose() {
    _subscription?.cancel();
    _onComplete = null;
    super.onClose();
  }
}
