import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';

import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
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

  Future<void> initialize({required void Function(bool) onComplete}) async {
    _onComplete = onComplete;
    if (!_enabled) { entitlementLoaded.value = true; return; }
    if (!entitlementLoaded.value) {
      try { bannerRemoved.value = (await SharedPreferences.getInstance()).getBool(_entitlementKey) ?? false; } catch (_) {}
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
          // Store callbacks are the local authority. No entitlement from backup or a typed code.
          final prefs = await SharedPreferences.getInstance();
          if (!await prefs.setBool(_entitlementKey, true)) throw StateError('Entitlement save failed');
          bannerRemoved.value = true;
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

  Future<void> _loadProducts() async {
    try {
      available.value = await _store.isAvailable();
      if (!available.value) {
        products.clear();
        removeAdsProduct.value = null;
        return;
      }
      final response = await _store.queryProductDetails({...productIds, removeAdsId});
      final removal = response.productDetails.where((p) => p.id == removeAdsId).toList();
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
    if (!_enabled || busy.value || _handling || bannerRemoved.value ||
        !available.value || product == null) return;
    busy.value = true;
    try {
      final launched = await _store.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product));
      if (!launched) { busy.value = false; _onComplete?.call(false); }
    } catch (_) { busy.value = false; _onComplete?.call(false); }
  }

  Future<void> restoreAdRemoval() async {
    if (!_enabled || busy.value || _handling || !available.value) return;
    busy.value = true;
    try { await _store.restorePurchases(); }
    catch (_) { _onComplete?.call(false); }
    finally { busy.value = false; }
  }

  @override
  void onClose() {
    _subscription?.cancel();
    _onComplete = null;
    super.onClose();
  }
}
