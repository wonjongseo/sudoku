import 'dart:async';

import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// Optional consumable support: never grants game advantages.
class SupportService extends GetxController {
  static const productIds = <String>{
    'com.dailygrid.sudoku.support.small',
    'com.dailygrid.sudoku.support.medium',
    'com.dailygrid.sudoku.support.large',
  };

  final InAppPurchase _store = InAppPurchase.instance;
  final products = <ProductDetails>[].obs;
  final available = false.obs;
  final busy = false.obs;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  void Function(bool)? _onComplete;
  Future<void>? _query;
  bool _handling = false;

  Future<void> initialize({required void Function(bool) onComplete}) async {
    _onComplete = onComplete;
    _subscription ??= _store.purchaseStream.listen(
      (purchases) async {
        if (purchases.isEmpty) return;
        _handling = true;
        try {
          for (final purchase in purchases) {
            if (!productIds.contains(purchase.productID)) continue;
            if (purchase.status == PurchaseStatus.pending) {
              busy.value = true;
              continue;
            }
            final success =
                purchase.status == PurchaseStatus.purchased ||
                purchase.status == PurchaseStatus.restored;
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
      },
      onError: (_) {
        busy.value = false;
        _onComplete?.call(false);
      },
    );
    final future = _query ??= _loadProducts();
    try {
      await future;
    } finally {
      if (identical(_query, future)) _query = null;
    }
  }

  Future<void> _loadProducts() async {
    try {
      available.value = await _store.isAvailable();
      if (!available.value) {
        products.clear();
        return;
      }
      final response = await _store.queryProductDetails(productIds);
      products.assignAll(
        response.productDetails.where((p) => productIds.contains(p.id)),
      );
    } catch (_) {
      available.value = false;
      products.clear();
    }
  }

  Future<void> support(ProductDetails product) async {
    if (busy.value ||
        _handling ||
        !available.value ||
        !productIds.contains(product.id))
      return;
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

  @override
  void onClose() {
    _subscription?.cancel();
    super.onClose();
  }
}
