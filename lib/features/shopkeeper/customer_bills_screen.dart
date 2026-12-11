// lib/features/shopkeeper/customer_bills_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:intl/intl.dart';
import 'dart:ui' as ui;
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/stock_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/models/transaction_model.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/core/utils/receipt_dialog_helper.dart';
import 'package:account_app/core/utils/party_ledger_metrics.dart';
import 'package:account_app/core/constants/quick_bill_constants.dart';

class CustomerBillsScreen extends StatefulWidget {
  const CustomerBillsScreen({super.key});

  @override
  State<CustomerBillsScreen> createState() => _CustomerBillsScreenState();
}

class _CustomerBillsScreenState extends State<CustomerBillsScreen> {
  double _getTxDisplayAmount(Transaction tx) {
    if (tx.subtotal > 0) {
      return (tx.subtotal - tx.discountAmount).clamp(0.0, double.infinity);
    }
    final combined = tx.receivedAmount + tx.pendingAmount;
    if (combined > 0) return combined;
    return tx.amount.abs();
  }

  double _calculateTxProfit(Transaction tx, StockService stockService) {
    double profit = 0;
    for (final item in tx.items) {
      double cost = 0;
      if (item.stockItemId != null && item.stockItemId!.isNotEmpty) {
        final stockItem = stockService.items
            .where((i) => i.id == item.stockItemId)
            .firstOrNull;
        if (stockItem != null) {
          cost = stockItem.purchasePrice;
        } else {
          cost = stockService.calculateWeightedAverageCost(item.stockItemId!);
        }
      }
      final itemProfit = (item.rate - cost) * item.quantity;
      profit += itemProfit;
    }
    return profit;
  }

  Widget _buildSummaryHeroContent({
    required bool isUrdu,
    required String? fontFamily,
    required double todaySales,
    required double todayCashSales,
    required double todayCreditSales,
    required double todayProfit,
    required int todayCount,
    required double monthSales,
    required double monthCashSales,
    required double monthCreditSales,
    required double monthProfit,
    required int monthCount,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UrduAwareText(
            isUrdu
                ? 'روزانہ اور ماہانہ نقد و ادھار سیل'
                : 'Daily & monthly cash and credit breakdown',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppTheme.lightColor,
              fontFamily: fontFamily,
            ),
          ),
          const SizedBox(height: 8),
          Divider(
              color: AppTheme.lightColor.withValues(alpha: 0.25), height: 1),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── TODAY'S COLUMN ──
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(PhosphorIcons.sunDim(PhosphorIconsStyle.fill),
                            color: AppTheme.verifiedGold, size: 16),
                        const SizedBox(width: 5),
                        UrduAwareText(
                          isUrdu ? 'آج کی سیل' : "Today's Sales",
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.lightColor.withValues(alpha: 0.95),
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    UrduAwareText(
                      Formatters.formatAmountWithCurrency(todaySales),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.lightColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        UrduAwareText(
                          isUrdu ? 'نقد سیل:' : 'Cash:',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontFamily: fontFamily,
                              color:
                                  AppTheme.lightColor.withValues(alpha: 0.95)),
                        ),
                        UrduAwareText(
                          Formatters.formatAmountWithCurrency(todayCashSales),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.lightColor),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        UrduAwareText(
                          isUrdu ? 'ادھار سیل:' : 'Credit:',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontFamily: fontFamily,
                              color:
                                  AppTheme.lightColor.withValues(alpha: 0.95)),
                        ),
                        UrduAwareText(
                          Formatters.formatAmountWithCurrency(todayCreditSales),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.lightColor),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        UrduAwareText(
                          isUrdu ? 'خالص نفع:' : 'Profit:',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontFamily: fontFamily,
                              color:
                                  AppTheme.lightColor.withValues(alpha: 0.95)),
                        ),
                        UrduAwareText(
                          Formatters.formatAmountWithCurrency(todayProfit),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.lightColor),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: 105,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: AppTheme.lightColor.withValues(alpha: 0.25),
              ),
              // ── MONTH'S COLUMN ──
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(PhosphorIcons.calendar(PhosphorIconsStyle.fill),
                            color: AppTheme.lightColor, size: 16),
                        const SizedBox(width: 5),
                        UrduAwareText(
                          isUrdu ? 'اس مہینے کی سیل' : 'This Month Sales',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.lightColor.withValues(alpha: 0.95),
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    UrduAwareText(
                      Formatters.formatAmountWithCurrency(monthSales),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.lightColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        UrduAwareText(
                          isUrdu ? 'نقد سیل:' : 'Cash:',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontFamily: fontFamily,
                              color:
                                  AppTheme.lightColor.withValues(alpha: 0.95)),
                        ),
                        UrduAwareText(
                          Formatters.formatAmountWithCurrency(monthCashSales),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.lightColor),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        UrduAwareText(
                          isUrdu ? 'ادھار سیل:' : 'Credit:',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontFamily: fontFamily,
                              color:
                                  AppTheme.lightColor.withValues(alpha: 0.95)),
                        ),
                        UrduAwareText(
                          Formatters.formatAmountWithCurrency(monthCreditSales),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.lightColor),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        UrduAwareText(
                          isUrdu ? 'خالص نفع:' : 'Profit:',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontFamily: fontFamily,
                              color:
                                  AppTheme.lightColor.withValues(alpha: 0.95)),
                        ),
                        UrduAwareText(
                          Formatters.formatAmountWithCurrency(monthProfit),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.lightColor),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBillsList(
    BuildContext context,
    List<Transaction> bills,
    bool isUrdu,
    String? fontFamily,
    StockService stockService,
    DatabaseService databaseService, {
    Map<String, double> outstandingByBill = const {},
  }) {
    if (bills.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                PhosphorIcons.receipt(PhosphorIconsStyle.duotone),
                size: 64,
                color: Colors.grey.shade400,
              ),
              const SizedBox(height: 16),
              UrduAwareText(
                isUrdu
                    ? 'پچھلے 30 دنوں میں کوئی سیل ریکارڈ موجود نہیں'
                    : 'No sales records found in last 30 days',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textSecondary,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: bills.length,
      itemBuilder: (context, index) {
        final tx = bills[index];
        final billNo = tx.referenceNumber?.trim().isNotEmpty == true
            ? tx.referenceNumber!
            : tx.id.length <= 4
                ? tx.id
                : tx.id.substring(tx.id.length - 4);
        final isCashCustomer =
            tx.accountId == QuickBillConstants.cashCustomerAccountId;
        final partyAccount =
            isCashCustomer ? null : databaseService.getAccount(tx.accountId);
        final partyName = partyAccount?.name.trim();
        final partyPhone = tx.customerPhone?.trim().isNotEmpty == true
            ? tx.customerPhone!.trim()
            : partyAccount?.phone.trim();
        final partyLabel = partyName?.isNotEmpty == true ? partyName : null;
        final displayAmount = _getTxDisplayAmount(tx);
        final txProfit = _calculateTxProfit(tx, stockService);
        final outstanding = outstandingByBill[tx.id] ?? 0;
        final isUdhaar = outstanding > 0.01;

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
                color: AppTheme.themeColor.withValues(alpha: 0.15), width: 1.0),
          ),
          color: Colors.white,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              ReceiptDialogHelper.showReceiptDialog(
                context,
                transaction: tx,
                isLocalTransaction: true,
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: (isUdhaar
                              ? AppTheme.expenseColor
                              : AppTheme.verifiedGold)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isUdhaar
                          ? PhosphorIcons.creditCard(PhosphorIconsStyle.fill)
                          : PhosphorIcons.receipt(PhosphorIconsStyle.fill),
                      color: isUdhaar
                          ? AppTheme.expenseColor
                          : AppTheme.verifiedGold,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            UrduAwareText(
                              '${isUrdu ? "بل " : "Bill "}$billNo',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                                fontFamily: fontFamily,
                                color: AppTheme.darkColor,
                              ),
                            ),
                            if (partyLabel != null &&
                                partyLabel.isNotEmpty) ...[
                              const SizedBox(width: 4),
                              Flexible(
                                child: UrduAwareText(
                                  '- $partyLabel',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    fontFamily: fontFamily,
                                    color: AppTheme.textSecondary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            if (isUdhaar) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: AppTheme.expenseColor
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: UrduAwareText(
                                  isUrdu ? 'ادھار' : 'Credit',
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.expenseColor,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            UrduAwareText(
                              DateFormat('dd MMM yyyy • hh:mm a')
                                  .format(tx.date),
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            if (tx.items.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              const Text('•',
                                  style: TextStyle(
                                      color: Colors.grey, fontSize: 10)),
                              const SizedBox(width: 6),
                              UrduAwareText(
                                isUrdu
                                    ? '${tx.items.length} اشیاء'
                                    : '${tx.items.length} items',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (isCashCustomer &&
                            partyPhone?.isNotEmpty == true) ...[
                          const SizedBox(height: 3),
                          UrduAwareText(
                            Formatters.displayPhone(partyPhone!),
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      UrduAwareText(
                        Formatters.formatAmountWithCurrency(displayAmount),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14.5,
                          color: AppTheme.incomeColor,
                        ),
                      ),
                      if (isUdhaar) ...[
                        const SizedBox(height: 2),
                        UrduAwareText(
                          '${isUrdu ? 'بقایا:' : 'Due:'} ${Formatters.formatAmountWithCurrency(outstanding)}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.expenseColor,
                          ),
                        ),
                      ],
                      const SizedBox(height: 2),
                      UrduAwareText(
                        '${isUrdu ? 'نفع:' : 'Profit:'} ${Formatters.formatAmountWithCurrency(txProfit)}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.verifiedGold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final languageService = Provider.of<LanguageService>(context);
    final databaseService = Provider.of<DatabaseService>(context);
    final stockService = Provider.of<StockService>(context);
    final isUrdu = languageService.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;

    final allTransactions = databaseService.getAllTransactions();

    final quickBillTransactions = allTransactions
        .where((t) => t.isQuickBill && t.type == 'income')
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    final outstandingByBill = <String, double>{};
    final customerAccountIds = quickBillTransactions
        .map((transaction) => transaction.accountId)
        .toSet();
    final transactionsByAccount = <String, List<Transaction>>{};
    for (final transaction in allTransactions) {
      transactionsByAccount
          .putIfAbsent(transaction.accountId, () => [])
          .add(transaction);
    }
    for (final accountId in customerAccountIds) {
      final account = databaseService.getAccount(accountId);
      final ledger = PartyLedgerMetrics.calculate(
        transactions: transactionsByAccount[accountId] ?? const [],
        openingBalance: account?.initialBalance ?? 0,
        balanceType: account?.balanceType ?? 'receivable',
        partyCategory: 'customer',
      );
      outstandingByBill.addAll(ledger.outstandingQuickBills);
    }

    final now = DateTime.now();
    final todayKey = DateFormat('yyyy-MM-dd').format(now);
    final currentMonthKey = DateFormat('yyyy-MM').format(now);
    final thirtyDaysAgo = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: 30));

    // Daily Stats
    final todayBills = quickBillTransactions
        .where((t) => DateFormat('yyyy-MM-dd').format(t.date) == todayKey)
        .toList();
    final todaySales =
        todayBills.fold(0.0, (s, t) => s + _getTxDisplayAmount(t));
    final todayCashSales = todayBills
        .where((t) => (outstandingByBill[t.id] ?? 0) <= 0.01)
        .fold(0.0, (s, t) => s + _getTxDisplayAmount(t));
    final todayCreditSales = todayBills
        .where((t) => (outstandingByBill[t.id] ?? 0) > 0.01)
        .fold(0.0, (s, t) => s + _getTxDisplayAmount(t));
    final todayProfit =
        todayBills.fold(0.0, (s, t) => s + _calculateTxProfit(t, stockService));
    final todayCount = todayBills.length;

    // Monthly Stats
    final monthBills = quickBillTransactions
        .where((t) => DateFormat('yyyy-MM').format(t.date) == currentMonthKey)
        .toList();
    final monthSales =
        monthBills.fold(0.0, (s, t) => s + _getTxDisplayAmount(t));
    final monthCashSales = monthBills
        .where((t) => (outstandingByBill[t.id] ?? 0) <= 0.01)
        .fold(0.0, (s, t) => s + _getTxDisplayAmount(t));
    final monthCreditSales = monthBills
        .where((t) => (outstandingByBill[t.id] ?? 0) > 0.01)
        .fold(0.0, (s, t) => s + _getTxDisplayAmount(t));
    final monthProfit =
        monthBills.fold(0.0, (s, t) => s + _calculateTxProfit(t, stockService));
    final monthCount = monthBills.length;

    final recentBills = quickBillTransactions.where((t) {
      return t.date.isAfter(thirtyDaysAgo) ||
          DateFormat('yyyy-MM-dd').format(t.date) ==
              DateFormat('yyyy-MM-dd').format(thirtyDaysAgo);
    }).toList();

    final topPadding = MediaQuery.of(context).padding.top;

    return Directionality(
      textDirection: isUrdu ? ui.TextDirection.rtl : ui.TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppTheme.headerCardBg,
        body: Column(
          children: [
            Container(
              color: AppTheme.headerCardBg,
              padding: EdgeInsets.fromLTRB(12, topPadding + 4, 12, 10),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: IconButtonTheme(
                      data: AppBarIconButtonTheme.forHeader(onDark: true),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back_rounded),
                            onPressed: () => Navigator.pop(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: UrduAwareText(
                              isUrdu ? 'سیل ریکارڈ' : 'Sales Record',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                fontFamily: fontFamily,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _buildSummaryHeroContent(
                    isUrdu: isUrdu,
                    fontFamily: fontFamily,
                    todaySales: todaySales,
                    todayCashSales: todayCashSales,
                    todayCreditSales: todayCreditSales,
                    todayProfit: todayProfit,
                    todayCount: todayCount,
                    monthSales: monthSales,
                    monthCashSales: monthCashSales,
                    monthCreditSales: monthCreditSales,
                    monthProfit: monthProfit,
                    monthCount: monthCount,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  color: AppTheme.backgroundColor,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(PhosphorIcons.clockCounterClockwise(),
                                    size: 18, color: AppTheme.primaryColor),
                                const SizedBox(width: 6),
                                UrduAwareText(
                                  isUrdu
                                      ? 'گزشتہ 30 دن کی سیل ہسٹری'
                                      : 'Last 30 Days Sales History',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.darkColor,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor
                                    .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: UrduAwareText(
                                isUrdu
                                    ? 'کل ${recentBills.length} بل'
                                    : 'Total ${recentBills.length} bills',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildBillsList(
                        context,
                        recentBills,
                        isUrdu,
                        fontFamily,
                        stockService,
                        databaseService,
                        outstandingByBill: outstandingByBill,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
