import 'dart:async';
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

class SubscriptionService extends ChangeNotifier {
  static const String productId = 'karobari_pro';
  static const String monthlyPlanId = 'monthly';
  static const String yearlyPlanId = 'yearly';

  final InAppPurchase _purchase = InAppPurchase.instance;
  final Map<String, GooglePlayProductDetails> _plans = {};
  late final StreamSubscription<List<PurchaseDetails>> _purchaseSubscription;

  bool isStoreAvailable = false;
  bool isLoading = false;
  bool isPurchasing = false;
  bool _isDisposed = false;
  String? errorMessage;

  SubscriptionService() {
    _purchaseSubscription = _purchase.purchaseStream.listen(
      _handlePurchaseUpdates,
      onError: _handlePurchaseStreamError,
    );
  }

  GooglePlayProductDetails? plan(String basePlanId) => _plans[basePlanId];

  Future<void> loadPlans() async {
    isLoading = true;
    errorMessage = null;
    _notify();
    try {
      if (defaultTargetPlatform != TargetPlatform.android) {
        isStoreAvailable = false;
        errorMessage = 'google_play_only';
        return;
      }

      isStoreAvailable = await _purchase.isAvailable();
      if (!isStoreAvailable) {
        errorMessage = 'store_unavailable';
        return;
      }

      final response = await _purchase.queryProductDetails({productId});
      if (response.error != null) {
        errorMessage = 'plans_unavailable';
        debugPrint(
          'Google Play subscription query failed: ${response.error!.message}',
        );
        return;
      }

      _plans.clear();
      for (final detail in response.productDetails) {
        if (detail is! GooglePlayProductDetails ||
            detail.id != productId ||
            detail.subscriptionIndex == null) {
          continue;
        }
        final offers = detail.productDetails.subscriptionOfferDetails;
        final index = detail.subscriptionIndex!;
        if (offers == null || index >= offers.length) continue;

        final basePlanId = offers[index].basePlanId;
        if (basePlanId != monthlyPlanId && basePlanId != yearlyPlanId) {
          continue;
        }

        final previous = _plans[basePlanId];
        if (previous == null || offers[index].offerId == null) {
          _plans[basePlanId] = detail;
        }
      }

      if (_plans.isEmpty) {
        errorMessage = response.notFoundIDs.contains(productId)
            ? 'plans_not_configured'
            : 'plans_unavailable';
      }
    } catch (error, stackTrace) {
      errorMessage = 'plans_unavailable';
      debugPrint('Unable to load Google Play plans: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      isLoading = false;
      _notify();
    }
  }

  Future<void> purchasePlan(String basePlanId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      errorMessage = 'purchase_failed';
      _notify();
      throw StateError('Sign in before purchasing a subscription.');
    }
    final product = _plans[basePlanId];
    if (product == null || product.offerToken == null) {
      errorMessage = 'plans_unavailable';
      _notify();
      throw StateError('This subscription plan is not available.');
    }

    errorMessage = null;
    isPurchasing = true;
    _notify();
    try {
      final obfuscatedAccountId =
          sha256.convert(utf8.encode(user.uid)).toString();
      final purchaseParam = GooglePlayPurchaseParam(
        productDetails: product,
        offerToken: product.offerToken,
        applicationUserName: obfuscatedAccountId,
      );
      final launched =
          await _purchase.buyNonConsumable(purchaseParam: purchaseParam);
      if (!launched) {
        isPurchasing = false;
        errorMessage = 'purchase_not_started';
        _notify();
      }
    } catch (error, stackTrace) {
      isPurchasing = false;
      errorMessage = 'purchase_failed';
      debugPrint('Unable to start Google Play purchase: $error');
      debugPrintStack(stackTrace: stackTrace);
      _notify();
      rethrow;
    }
  }

  Future<void> restorePurchases() async {
    errorMessage = null;
    isPurchasing = true;
    _notify();
    try {
      await _purchase.restorePurchases();
      isPurchasing = false;
      _notify();
    } catch (error, stackTrace) {
      errorMessage = 'restore_failed';
      debugPrint('Unable to restore Google Play purchases: $error');
      debugPrintStack(stackTrace: stackTrace);
      isPurchasing = false;
      _notify();
      rethrow;
    }
  }

  Future<void> _handlePurchaseUpdates(
    List<PurchaseDetails> purchases,
  ) async {
    for (final purchase in purchases) {
      if (purchase.productID != productId) continue;

      try {
        switch (purchase.status) {
          case PurchaseStatus.pending:
            isPurchasing = true;
            break;
          case PurchaseStatus.error:
            errorMessage = 'purchase_failed';
            isPurchasing = false;
            break;
          case PurchaseStatus.canceled:
            isPurchasing = false;
            break;
          case PurchaseStatus.purchased:
          case PurchaseStatus.restored:
            isPurchasing = true;
            _notify();
            await _verifyPurchase(purchase);
            isPurchasing = false;
            break;
        }

        if (purchase.pendingCompletePurchase &&
            purchase.status != PurchaseStatus.pending) {
          await _purchase.completePurchase(purchase);
        }
      } catch (error, stackTrace) {
        errorMessage = 'verification_failed';
        isPurchasing = false;
        debugPrint('Google Play purchase processing failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        _notify();
      }
    }
  }

  Future<void> _verifyPurchase(PurchaseDetails purchase) async {
    final token = purchase.verificationData.serverVerificationData;
    if (token.isEmpty) {
      throw StateError('Google Play returned an empty purchase token.');
    }

    final result = await FirebaseFunctions.instance
        .httpsCallable('verifyGooglePlaySubscription')
        .call<Map<String, dynamic>>({
      'purchaseToken': token,
      'productId': productId,
    });
    if (result.data['productId'] != productId) {
      throw StateError('The verified purchase is not a supported plan.');
    }
  }

  void _handlePurchaseStreamError(Object error, StackTrace stackTrace) {
    errorMessage = 'purchase_failed';
    isPurchasing = false;
    debugPrint('Google Play purchase stream failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    _notify();
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(_purchaseSubscription.cancel());
    super.dispose();
  }
}
