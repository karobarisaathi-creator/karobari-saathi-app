// lib/features/quick_bill/widgets/quick_bill_item_grid_card.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/core/theme/app_theme.dart';

// ═══════════════════════════════════════════════════════════════
// QuickBillItemGridCard - Full Width Light Item Card
// (Full width, zero border-radius, top & bottom divider lines)
// ═══════════════════════════════════════════════════════════════
class QuickBillItemGridCard extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final double rate;
  final String unit;
  final double stock; // کل دستیاب اسٹاک (0 = لامحدود)
  final double quantity; // موجودہ منتخب مقدار
  final bool stopWhenOut; // اسٹاک ختم ہونے پر روکیں
  final bool hasImageOnly; // صرف تصویر دکھانی ہے؟

  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback? onQuantityTap;
  final Color accentColor;

  const QuickBillItemGridCard({
    super.key,
    required this.name,
    this.imageUrl,
    required this.rate,
    required this.unit,
    required this.stock,
    required this.quantity,
    this.stopWhenOut = true,
    this.hasImageOnly = false,
    this.accentColor = AppTheme.slateColor,
    required this.onIncrement,
    required this.onDecrement,
    this.onQuantityTap,
  });

  // لامحدود اسٹاک کی نمائندگی
  static const double _unlimitedStock = 1000000000;

  @override
  Widget build(BuildContext context) {
    final selected = quantity > 0;
    final isUnlimited = stock >= _unlimitedStock;
    final remaining =
        isUnlimited ? _unlimitedStock : (stock - quantity).clamp(0.0, stock);
    final out = !isUnlimited && remaining <= 0;
    final low = !isUnlimited && remaining <= 3 && remaining > 0;
    final stockLimitReached = stopWhenOut && !isUnlimited && quantity >= stock;

    // سفید بیک گراؤنڈ (Light Theme Background)
    final cardBg = selected
        ? AppTheme.primaryColor.withValues(alpha: 0.14)
        : AppTheme.scaffoldBackground;

    return Opacity(
      opacity: out ? 0.55 : 1.0,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppTheme.primaryColor.withValues(alpha: 0.45),
            width: 0.75,
          ),
        ),
        child: Row(
          children: [
            // ── 1. گول سرکل والی تصویر (Circle Avatar Image) ──
            _buildCircularAvatarImage(selected),

            const SizedBox(width: 14),

            // ── 2. نام اور قیمت (Item Name & Price/Rate) ──
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  UrduAwareText(
                    name,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.darkColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      UrduAwareText(
                        Formatters.formatAmountWithCurrency(rate),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      if (unit.trim().isNotEmpty) ...[
                        const SizedBox(width: 4),
                        UrduAwareText(
                          '/ ${unit.trim()}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (!isUnlimited) ...[
                    const SizedBox(height: 2),
                    UrduAwareText(
                      'اسٹاک: ${remaining.toStringAsFixed(stock % 1 == 0 ? 0 : 1)}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: out
                            ? AppTheme.expenseColor
                            : (low
                                ? AppTheme.verifiedGold
                                : AppTheme.textSecondary),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(width: 10),

            // ── 3. اسٹیپر بٹنز (- 1 +) (Right Side Stepper Controls) ──
            _buildPillStepperControls(selected, stockLimitReached),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // گول سرکل تھمب نیل / تصویر (Circular Avatar Image)
  // ═══════════════════════════════════════════════════════════
  Widget _buildCircularAvatarImage(bool selected) {
    final path = imageUrl?.trim();

    Widget buildFallbackIcon() {
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: AppTheme.backgroundColor,
          shape: BoxShape.circle,
          border: Border.all(
            color: AppTheme.inputBorder.withValues(alpha: 0.35),
            width: 1.5,
          ),
        ),
        child: Icon(
          PhosphorIcons.package(),
          size: 24,
          color: AppTheme.themeColor,
        ),
      );
    }

    if (path == null ||
        path.isEmpty ||
        path == '?' ||
        path == '؟' ||
        path.length < 5) {
      return buildFallbackIcon();
    }

    final uri = Uri.tryParse(path);
    final isRemote =
        uri != null && (uri.scheme == 'https' || uri.scheme == 'http');

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppTheme.inputBorder.withValues(alpha: 0.50),
          width: 1.5,
        ),
      ),
      child: ClipOval(
        child: isRemote
            ? Image.network(
                path,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => buildFallbackIcon(),
              )
            : Image.file(
                File(path),
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => buildFallbackIcon(),
              ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // پیل شیپ اسٹیپر کنٹرولز (- 1 +) (Pill Shaped Stepper Controls)
  // ═══════════════════════════════════════════════════════════
  Widget _buildPillStepperControls(bool selected, bool stockLimitReached) {
    final quantityStr = quantity == quantity.roundToDouble()
        ? quantity.toInt().toString()
        : quantity.toStringAsFixed(1);

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.inputBorder.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // مائنس (-) بٹن
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: quantity > 0 ? onDecrement : null,
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: quantity > 0
                      ? AppTheme.themeColor.withValues(alpha: 0.12)
                      : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  PhosphorIcons.minus(PhosphorIconsStyle.bold),
                  size: 14,
                  color: quantity > 0
                      ? AppTheme.themeColor
                      : AppTheme.textSecondary.withValues(alpha: 0.45),
                ),
              ),
            ),
          ),

          // مقدار (Quantity)
          InkWell(
            onTap: onQuantityTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: UrduAwareText(
                quantityStr,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.darkColor,
                ),
              ),
            ),
          ),

          // پلس (+) بٹن
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: !stockLimitReached ? onIncrement : null,
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: !stockLimitReached
                      ? AppTheme.themeColor.withValues(alpha: 0.12)
                      : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  PhosphorIcons.plus(PhosphorIconsStyle.bold),
                  size: 14,
                  color: !stockLimitReached
                      ? AppTheme.themeColor
                      : AppTheme.textSecondary.withValues(alpha: 0.45),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
