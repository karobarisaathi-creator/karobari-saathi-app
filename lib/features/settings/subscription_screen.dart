import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/subscription_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  late final SubscriptionService _subscriptionService;
  String _selectedPlan = SubscriptionService.yearlyPlanId;

  @override
  void initState() {
    super.initState();
    _subscriptionService = SubscriptionService();
    unawaited(_subscriptionService.loadPlans());
  }

  @override
  void dispose() {
    _subscriptionService.dispose();
    super.dispose();
  }

  String _localizedError(String? error, bool isUrdu) {
    switch (error) {
      case 'google_play_only':
        return isUrdu
            ? 'سبسکرپشن خریداری فی الحال صرف اینڈرائیڈ پر دستیاب ہے۔'
            : 'Subscriptions are currently available on Android only.';
      case 'store_unavailable':
        return isUrdu
            ? 'گوگل پلے اسٹور دستیاب نہیں۔ دوبارہ کوشش کریں۔'
            : 'Google Play is unavailable. Try again.';
      case 'plans_not_configured':
        return isUrdu
            ? 'ماہانہ اور سالانہ پلان ابھی Play Console میں دستیاب نہیں۔'
            : 'Monthly and yearly plans are not available in Play Console yet.';
      case 'plans_unavailable':
        return isUrdu
            ? 'پلان لوڈ نہیں ہو سکے۔ انٹرنیٹ چیک کرکے دوبارہ کوشش کریں۔'
            : 'Could not load plans. Check your connection and try again.';
      case 'purchase_not_started':
      case 'purchase_failed':
        return isUrdu
            ? 'خریداری شروع نہیں ہو سکی۔ دوبارہ کوشش کریں۔'
            : 'The purchase could not be started. Try again.';
      case 'restore_failed':
        return isUrdu
            ? 'پچھلی خریداری بحال نہیں ہو سکی۔ دوبارہ کوشش کریں۔'
            : 'Purchases could not be restored. Try again.';
      case 'verification_failed':
        return isUrdu
            ? 'خریداری کی تصدیق نہیں ہو سکی۔ انٹرنیٹ چیک کرکے بحال کریں۔'
            : 'Purchase verification failed. Check your connection and restore.';
      default:
        return '';
    }
  }

  Future<void> _buySelectedPlan() async {
    try {
      await _subscriptionService.purchasePlan(_selectedPlan);
    } catch (_) {
      if (mounted && _subscriptionService.errorMessage == null) {
        setState(() {});
      }
    }
  }

  Future<void> _restorePurchases() async {
    try {
      await _subscriptionService.restorePurchases();
    } catch (_) {
      if (mounted && _subscriptionService.errorMessage == null) {
        setState(() {});
      }
    }
  }

  Future<void> _manageSubscription(bool isUrdu) async {
    final uri = Uri.https(
      'play.google.com',
      '/store/account/subscriptions',
      {
        'package': 'com.zalooq.account_app',
        'sku': SubscriptionService.productId
      },
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isUrdu
                ? 'Google Play سبسکرپشن صفحہ نہیں کھل سکا۔'
                : 'Could not open Google Play subscriptions.',
          ),
        ),
      );
    }
  }

  DateTime? _expiryDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  Widget _buildStatusCard(bool isUrdu, String fontFamily) {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      return _infoCard(
        isUrdu
            ? 'سبسکرپشن دیکھنے کے لیے لاگ ان کریں۔'
            : 'Sign in to view your subscription.',
        fontFamily,
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _infoCard(
            isUrdu
                ? 'سبسکرپشن کی حالت لوڈ نہیں ہو سکی۔'
                : 'Could not load subscription status.',
            fontFamily,
          );
        }
        if (!snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final data = snapshot.data?.data() ?? const <String, dynamic>{};
        final subscription = data['subscription'];
        final expiry =
            subscription is Map ? _expiryDate(subscription['expiresAt']) : null;
        final isPremium = data['isPremium'] == true &&
            (expiry == null || expiry.isAfter(DateTime.now()));

        return _infoCard(
          isPremium
              ? (isUrdu
                  ? 'آپ کا پرو اکاؤنٹ فعال ہے'
                  : 'Your Pro subscription is active')
              : (isUrdu
                  ? 'آپ فی الحال مفت پلان استعمال کر رہے ہیں'
                  : 'You are currently on the Free plan'),
          fontFamily,
          trailing: isPremium && expiry != null
              ? UrduAwareText(
                  '${isUrdu ? 'تاریخِ اختتام' : 'Renews/ends'}: ${DateFormat('dd/MM/yyyy').format(expiry)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                    fontFamily: fontFamily,
                  ),
                )
              : null,
        );
      },
    );
  }

  Widget _infoCard(String message, String fontFamily, {Widget? trailing}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.backgroundColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UrduAwareText(
            message,
            style: TextStyle(
              color: AppTheme.darkColor,
              fontWeight: FontWeight.bold,
              fontFamily: fontFamily,
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(height: 6),
            trailing,
          ],
        ],
      ),
    );
  }

  Widget _buildPlanOption({
    required bool isUrdu,
    required String fontFamily,
    required String planId,
    required String title,
    required String subtitle,
    required GooglePlayProductDetails? product,
  }) {
    final selected = _selectedPlan == planId;
    return InkWell(
      onTap: () => setState(() => _selectedPlan = planId),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.themeColor.withValues(alpha: 0.06)
              : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppTheme.themeColor : Colors.grey.shade300,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? AppTheme.themeColor : Colors.grey,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UrduAwareText(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                      fontFamily: fontFamily,
                    ),
                  ),
                  UrduAwareText(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontFamily: fontFamily,
                    ),
                  ),
                ],
              ),
            ),
            UrduAwareText(
              product?.price ?? (isUrdu ? 'لوڈ ہو رہا ہے' : 'Loading'),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isUrdu = Provider.of<LanguageService>(context).isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: ScreenAppBar(
        title: isUrdu ? 'پرو سبسکرپشن' : 'Karobari Pro',
        isUrdu: isUrdu,
      ),
      body: AnimatedBuilder(
        animation: _subscriptionService,
        builder: (context, _) {
          final currentProduct = _subscriptionService.plan(_selectedPlan);
          final localizedError = _localizedError(
            _subscriptionService.errorMessage,
            isUrdu,
          );
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.darkColor,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      PhosphorIcons.star(),
                      color: AppTheme.themeColor,
                      size: 30,
                    ),
                    const SizedBox(height: 10),
                    UrduAwareText(
                      isUrdu
                          ? 'اپنے کام کو آسانی سے سنبھالیں'
                          : 'Get more from Karobari Saathi',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 8),
                    UrduAwareText(
                      isUrdu
                          ? 'پرو پلان میں اسٹاک بارکوڈ اسکینر کی روزانہ حد ختم ہو جاتی ہے۔'
                          : 'Pro removes the daily limit on stock barcode scanning.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        height: 1.4,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _buildStatusCard(isUrdu, fontFamily),
              const SizedBox(height: 16),
              UrduAwareText(
                isUrdu ? 'اپنا پلان منتخب کریں' : 'Choose a plan',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(height: 8),
              _buildPlanOption(
                isUrdu: isUrdu,
                fontFamily: fontFamily,
                planId: SubscriptionService.monthlyPlanId,
                title: isUrdu ? 'ماہانہ' : 'Monthly',
                subtitle: isUrdu ? 'ہر ماہ خودکار تجدید' : 'Renews every month',
                product: _subscriptionService
                    .plan(SubscriptionService.monthlyPlanId),
              ),
              const SizedBox(height: 8),
              _buildPlanOption(
                isUrdu: isUrdu,
                fontFamily: fontFamily,
                planId: SubscriptionService.yearlyPlanId,
                title: isUrdu ? 'سالانہ' : 'Yearly',
                subtitle: isUrdu ? 'ہر سال خودکار تجدید' : 'Renews every year',
                product:
                    _subscriptionService.plan(SubscriptionService.yearlyPlanId),
              ),
              if (localizedError.isNotEmpty) ...[
                const SizedBox(height: 10),
                _infoCard(localizedError, fontFamily),
                if (!_subscriptionService.isLoading &&
                    _subscriptionService.isStoreAvailable &&
                    _subscriptionService.plan(
                          SubscriptionService.monthlyPlanId,
                        ) ==
                        null &&
                    _subscriptionService.plan(
                          SubscriptionService.yearlyPlanId,
                        ) ==
                        null)
                  TextButton.icon(
                    onPressed: _subscriptionService.loadPlans,
                    icon: const Icon(Icons.refresh),
                    label: UrduAwareText(
                        isUrdu ? 'دوبارہ کوشش کریں' : 'Try again'),
                  ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: currentProduct == null ||
                          _subscriptionService.isPurchasing ||
                          _subscriptionService.isLoading
                      ? null
                      : _buySelectedPlan,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.themeColor,
                    foregroundColor: Colors.white,
                  ),
                  child: _subscriptionService.isPurchasing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : UrduAwareText(
                          isUrdu ? 'سبسکرپشن خریدیں' : 'Subscribe',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontFamily: fontFamily,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 6),
              UrduAwareText(
                isUrdu
                    ? 'ادائیگی Google Play کے ذریعے ہوگی۔ آپ Play Store کی سبسکرپشن سیٹنگز سے کسی بھی وقت منسوخ کر سکتے ہیں۔'
                    : 'Payment is handled by Google Play. You can cancel any time in Play Store subscription settings.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _subscriptionService.isPurchasing
                        ? null
                        : _restorePurchases,
                    child: UrduAwareText(
                      isUrdu ? 'خریداری بحال کریں' : 'Restore purchases',
                      style: TextStyle(fontFamily: fontFamily),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _manageSubscription(isUrdu),
                    child: UrduAwareText(
                      isUrdu ? 'سبسکرپشن منظم کریں' : 'Manage subscription',
                      style: TextStyle(fontFamily: fontFamily),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
