import 'dart:async';

import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// 광고나 플레이 혜택을 제공하지 않는 선택형 일회 후원 결제.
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

  Future<void> initialize({required void Function(bool) onComplete}) async {
    _subscription ??= _store.purchaseStream.listen(
      (purchases) async {
        for (final purchase in purchases) {
          if (purchase.status == PurchaseStatus.purchased ||
              purchase.status == PurchaseStatus.restored) {
            onComplete(true);
          } else if (purchase.status == PurchaseStatus.error ||
              purchase.status == PurchaseStatus.canceled) {
            onComplete(false);
          }
          if (purchase.pendingCompletePurchase) {
            await _store.completePurchase(purchase);
          }
        }
        busy.value = false;
      },
      onError: (_) {
        busy.value = false;
        onComplete(false);
      },
    );
    try {
      available.value = await _store.isAvailable();
      if (!available.value) return;
      final response = await _store.queryProductDetails(productIds);
      products.assignAll(response.productDetails);
    } catch (_) {
      available.value = false;
      products.clear();
    }
  }

  Future<void> support(ProductDetails product) async {
    if (busy.value) return;
    busy.value = true;
    final result = await _store.buyConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
      autoConsume: true,
    );
    if (!result) busy.value = false;
  }

  @override
  void onClose() {
    _subscription?.cancel();
    super.onClose();
  }
}
