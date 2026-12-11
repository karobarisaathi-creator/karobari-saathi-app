// lib/features/professions/profession_seasons_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'dart:ui' as ui;
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/models/transaction_model.dart'
    as transaction_model;
import 'package:account_app/core/config/professions_config.dart';
import 'categories_management_screen.dart';
import 'season_comparison_screen.dart';
import 'complete_season_screen.dart';
import 'completed_seasons_screen.dart';
import 'add_project_transaction_screen.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/features/shopkeeper/widgets/activity_receipt_dialog.dart';

class ProfessionSeasonsScreen extends StatefulWidget {
  final Profession masterProfession;

  const ProfessionSeasonsScreen({super.key, required this.masterProfession});

  @override
  State<ProfessionSeasonsScreen> createState() =>
      _ProfessionSeasonsScreenState();
}

class _ProfessionSeasonsScreenState extends State<ProfessionSeasonsScreen> {
  final Set<String> _expandedSeasonIds = {};
  final Set<String> _expandedCategoryKeys = {};
  String? _selectedSeasonId;

  bool get _isAgriculture =>
      ProfessionsConfig.categoryTypeFor(widget.masterProfession) ==
      ProfessionCategory.agriculture;

  String _workNoun(bool isUrdu, {bool plural = false}) {
    if (_isAgriculture) {
      return isUrdu
          ? (plural ? 'سیزنز' : 'سیزن')
          : (plural ? 'Seasons' : 'Season');
    }
    return isUrdu
        ? (plural ? 'پروجیکٹس' : 'پروجیکٹ')
        : (plural ? 'Projects' : 'Project');
  }

  // ═══════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';
    final topPadding = MediaQuery.of(context).padding.top;

    return Directionality(
      textDirection: isUrdu ? ui.TextDirection.rtl : ui.TextDirection.ltr,
      child: Consumer<DatabaseService>(
        builder: (context, dbService, _) {
          final allSeasons = dbService.getSeasons(widget.masterProfession.id);
          final activeSeasons = allSeasons
              .where((s) => s.isActive ?? true)
              .toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

          final completedSeasons = allSeasons
              .where((s) => !(s.isActive ?? true))
              .toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

          double totalIncome = 0;
          double totalExpense = 0;
          final includedProfessionIds = {
            widget.masterProfession.id,
            ...activeSeasons.map((season) => season.id),
          };
          for (final transaction in dbService.getAllTransactions()) {
            if (!includedProfessionIds.contains(transaction.professionId)) {
              continue;
            }
            if (transaction.professionSide == 'income') {
              totalIncome += transaction.amount;
            } else if (transaction.professionSide == 'expense') {
              totalExpense += transaction.amount;
            }
          }
          final netProfit = totalIncome - totalExpense;

          return Scaffold(
            backgroundColor: AppTheme.headerCardBg,
            body: Column(
              children: [
                // 1. Top Edge-to-Edge Header
                Container(
                  color: AppTheme.headerCardBg,
                  padding: EdgeInsets.fromLTRB(12, topPadding + 4, 12, 6),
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
                                  widget.masterProfession.name,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: fontFamily,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: Icon(
                                  PhosphorIcons.gear(PhosphorIconsStyle.bold),
                                ),
                                tooltip: isUrdu
                                    ? 'زمرے مینج کریں'
                                    : 'Manage Categories',
                                onPressed: () => _navigateToCategoriesScreen(
                                    context, isUrdu),
                              ),
                            ],
                          ),
                        ),
                      ),
                      _buildMasterDNAHeader(
                        activeSeasons: activeSeasons,
                        totalIncome: totalIncome,
                        totalExpense: totalExpense,
                        netProfit: netProfit,
                        isUrdu: isUrdu,
                        fontFamily: fontFamily,
                      ),
                    ],
                  ),
                ),

                // 2. Bottom Content Body with Rounded Top Corners overlapping header
                Expanded(
                  child: Container(
                    decoration: const BoxDecoration(
                      color: AppTheme.backgroundColor,
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                      child: SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        padding: const EdgeInsets.only(top: 12, bottom: 8),
                        child: Column(
                          children: [
                            _buildQuickActions(
                              activeSeasons: activeSeasons,
                              completedSeasons: completedSeasons,
                              isUrdu: isUrdu,
                              fontFamily: fontFamily,
                              dbService: dbService,
                            ),
                            _buildCategorySummaryCard(
                              activeSeasons: activeSeasons,
                              dbService: dbService,
                              isUrdu: isUrdu,
                              fontFamily: fontFamily,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // MASTER DNA HEADER — 3 rings + weather
  // ═══════════════════════════════════════════════════════════
  Widget _buildMasterDNAHeader({
    required List<Profession> activeSeasons,
    required double totalIncome,
    required double totalExpense,
    required double netProfit,
    required bool isUrdu,
    required String? fontFamily,
  }) {
    // نسبتاً پیمانے
    final incomeRatio = totalIncome > 0 ? 1.0 : 0.0;
    final expenseRatio = totalExpense <= 0
        ? 0.0
        : (totalIncome > 0
            ? (totalExpense / totalIncome).clamp(0.0, 1.0)
            : 1.0);
    final hasIncome = totalIncome > 0;
    final profitRatio = !hasIncome || netProfit == 0
        ? 0.0
        : (netProfit.abs() / totalIncome).clamp(0.0, 1.0);
    final profitColor = !hasIncome
        ? AppTheme.textSecondary
        : (netProfit >= 0 ? AppTheme.verifiedGold : AppTheme.expenseColor);
    final profitLabel = !hasIncome
        ? (isUrdu ? 'آمدنی درج نہیں' : 'No income yet')
        : (isUrdu
            ? (netProfit >= 0 ? 'خالص منافع' : 'خالص نقصان')
            : (netProfit >= 0 ? 'Net profit' : 'Net loss'));
    final profitValue =
        hasIncome ? Formatters.formatAmountWithCurrency(netProfit.abs()) : '—';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            height: 130,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // بیرونی: آمدنی
                _ringWidget(incomeRatio, AppTheme.incomeColor, 130, 8),
                // درمیانی: خرچ
                _ringWidget(expenseRatio, AppTheme.expenseColor, 96, 7),
                // اندرونی: منافع / نقصان
                _ringWidget(
                  profitRatio,
                  profitColor,
                  62,
                  6,
                ),
                // مرکز
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      !hasIncome
                          ? PhosphorIcons.minusCircle(PhosphorIconsStyle.bold)
                          : (netProfit >= 0
                              ? PhosphorIcons.trendUp(PhosphorIconsStyle.bold)
                              : PhosphorIcons.trendDown(
                                  PhosphorIconsStyle.bold)),
                      size: 18,
                      color: !hasIncome
                          ? AppTheme.textSecondary
                          : (netProfit >= 0
                              ? AppTheme.incomeColor
                              : AppTheme.expenseColor),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              children: [
                _legendItem(
                  AppTheme.incomeColor,
                  isUrdu ? 'کل آمدنی' : 'Income',
                  Formatters.formatAmountWithCurrency(totalIncome),
                ),
                const SizedBox(height: 6),
                _legendItem(
                  AppTheme.expenseColor,
                  isUrdu ? 'کل خرچ' : 'Expense',
                  Formatters.formatAmountWithCurrency(totalExpense),
                ),
                const SizedBox(height: 6),
                _legendItem(
                  profitColor,
                  profitLabel,
                  profitValue,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ringWidget(
      double progress, Color color, double size, double strokeWidth) {
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        value: progress.clamp(0.0, 1.0),
        strokeWidth: strokeWidth,
        backgroundColor: Colors.white.withValues(alpha: 0.1),
        valueColor: AlwaysStoppedAnimation<Color>(color),
        strokeCap: StrokeCap.round,
      ),
    );
  }

  Widget _legendItem(Color color, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6)
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: UrduAwareText(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                color: Colors.white70,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: UrduAwareText(
                  value,
                  textAlign: TextAlign.left,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    fontFamily: null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _weatherBadge(String weather, bool isUrdu) {
    final Map<String, List<String>> map = {
      'no_income': ['⏳', isUrdu ? 'آمدنی درج نہیں' : 'No income'],
      'sunny': ['☀️', isUrdu ? 'اچھا' : 'Good'],
      'cloudy': ['⛅', isUrdu ? 'سست' : 'Slow'],
      'rain': ['🌧️', isUrdu ? 'خطرہ' : 'Risk'],
      'storm': ['⛈️', isUrdu ? 'نقصان' : 'Loss'],
    };
    final entry = map[weather] ?? map['sunny']!;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(entry[0], style: const TextStyle(fontSize: 14)),
          UrduAwareText(
            entry[1],
            style: const TextStyle(
              fontSize: 8,
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  String _computeWeather(double income, double expense) {
    if (income <= 0) return 'no_income';
    final profit = income - expense;
    if (profit >= 0 && income > 0) {
      final margin = profit / income;
      if (margin >= 0.2) return 'sunny';
      if (margin >= 0.05) return 'cloudy';
      return 'rain';
    }
    return 'storm';
  }

  // ═══════════════════════════════════════════════════════════
  // WATERFALL CARD
  // ═══════════════════════════════════════════════════════════
  Widget _buildWaterfallCard({
    required double totalIncome,
    required double totalExpense,
    required double netProfit,
    required bool isUrdu,
    required String? fontFamily,
  }) {
    final maxVal = totalIncome > 0 ? totalIncome : 1.0;

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppTheme.themeColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(PhosphorIcons.wallet(),
                    size: 14, color: AppTheme.themeColor),
              ),
              const SizedBox(width: 8),
              UrduAwareText(
                isUrdu ? 'رقم کا بہاؤ' : 'Money Flow',
                style: TextStyle(
                  fontSize: 12.5,
                  fontFamily: fontFamily,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.darkColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _wfRow(
            label: isUrdu ? 'کل آمدنی' : 'Income',
            value: totalIncome,
            maxVal: maxVal,
            color: AppTheme.incomeColor,
            amountColor: AppTheme.incomeColor,
          ),
          const SizedBox(height: 8),
          _wfRow(
            label: isUrdu ? 'کل خرچ' : 'Expense',
            value: totalExpense,
            maxVal: maxVal,
            color: AppTheme.expenseColor,
            amountColor: AppTheme.expenseColor,
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: AppTheme.themeColor.withValues(alpha: 0.2)),
          const SizedBox(height: 8),
          _wfRow(
            label: isUrdu
                ? (netProfit >= 0 ? 'منافع' : 'نقصان')
                : (netProfit >= 0 ? 'Profit' : 'Loss'),
            value: netProfit.abs(),
            maxVal: maxVal,
            color:
                netProfit >= 0 ? AppTheme.incomeColor : AppTheme.expenseColor,
            amountColor:
                netProfit >= 0 ? AppTheme.incomeColor : AppTheme.expenseColor,
            isBold: true,
          ),
        ],
      ),
    );
  }

  Widget _wfRow({
    required String label,
    required double value,
    required double maxVal,
    required Color color,
    required Color amountColor,
    bool isBold = false,
  }) {
    final pct = maxVal > 0 ? (value.abs() / maxVal).clamp(0.0, 1.0) : 0.0;
    return Row(
      children: [
        SizedBox(
          width: 70,
          child: UrduAwareText(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 20,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 82,
          child: UrduAwareText(
            Formatters.formatCompact(value),
            textAlign: TextAlign.left,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: amountColor,
              fontFamily: null,
            ),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // CATEGORY SUMMARY CARD (SEASON VIEW WITH INCOME/EXPENSE SHADES & 3-DOT MENU)
  // ═══════════════════════════════════════════════════════════
  Color _getIncomeCategoryColor(int index) {
    final incomeShades = const [
      Color(0xFF059669), // Emerald 600
      Color(0xFF10B981), // Emerald 500
      Color(0xFF047857), // Emerald 700
      Color(0xFF16A34A), // Green 600
      Color(0xFF0D9488), // Teal 600
      Color(0xFF15803D), // Green 700
      Color(0xFF065F46), // Emerald 800
      Color(0xFF14B8A6), // Teal 500
    ];
    return incomeShades[index % incomeShades.length];
  }

  Color _getExpenseCategoryColor(int index) {
    final expenseShades = const [
      Color(0xFFDC2626), // Red 600
      Color(0xFFEF4444), // Red 500
      Color(0xFFB91C1C), // Red 700
      Color(0xFFE11D48), // Rose 600
      Color(0xFFEA580C), // Orange-Red 600
      Color(0xFFBE123C), // Rose 700
      Color(0xFF991B1B), // Red 800
      Color(0xFFF43F5E), // Rose 500
    ];
    return expenseShades[index % expenseShades.length];
  }

  Widget _buildCategorySummaryCard({
    required List<Profession> activeSeasons,
    required DatabaseService dbService,
    required bool isUrdu,
    required String fontFamily,
  }) {
    if (activeSeasons.isEmpty) return const SizedBox.shrink();

    Profession currentSeason;
    if (_selectedSeasonId != null) {
      currentSeason = activeSeasons.firstWhere(
        (s) => s.id == _selectedSeasonId,
        orElse: () => activeSeasons.isNotEmpty
            ? activeSeasons.first
            : widget.masterProfession,
      );
    } else {
      currentSeason = activeSeasons.isNotEmpty
          ? activeSeasons.first
          : widget.masterProfession;
    }

    final seasonTitle = currentSeason.season.isNotEmpty
        ? currentSeason.season
        : (currentSeason.cropType.isNotEmpty
            ? "${currentSeason.cropType} ${currentSeason.createdAt.year}"
            : currentSeason.name);

    final currentSeasonIds = {currentSeason.id, widget.masterProfession.id};

    final allTxs = dbService.getAllTransactions().where((t) {
      return currentSeasonIds.contains(t.professionId);
    }).toList();

    final incomeCategoryTxs = <String, List<transaction_model.Transaction>>{};
    final expenseCategoryTxs = <String, List<transaction_model.Transaction>>{};

    for (final t in allTxs) {
      var cat = t.category;
      if (cat.startsWith('INC:')) cat = cat.substring(4);
      if (cat.startsWith('EXP:')) cat = cat.substring(4);
      cat = cat.trim();
      if (cat == 'income' || cat == 'expense' || cat.isEmpty) {
        cat = isUrdu ? 'دیگر' : 'Other';
      }
      if (t.type == 'income' || t.professionSide == 'income') {
        incomeCategoryTxs.putIfAbsent(cat, () => []).add(t);
      } else {
        expenseCategoryTxs.putIfAbsent(cat, () => []).add(t);
      }
    }

    // Include ALL categories defined for the master profession or defaults
    List<String> masterCats = widget.masterProfession.categories;
    if (masterCats.isEmpty) {
      masterCats = ProfessionsConfig.defaultCategories(
        ProfessionsConfig.categoryTypeFor(widget.masterProfession),
        isUrdu: isUrdu,
      );
    }

    for (final rawCat in masterCats) {
      bool isInc = rawCat.startsWith('INC:');
      bool isExp = rawCat.startsWith('EXP:');
      var cleanCat = rawCat;
      if (isInc) cleanCat = cleanCat.substring(4);
      if (isExp) cleanCat = cleanCat.substring(4);
      cleanCat = cleanCat.trim();
      if (cleanCat.isEmpty) continue;

      if (isInc) {
        incomeCategoryTxs.putIfAbsent(cleanCat, () => []);
      } else if (isExp) {
        expenseCategoryTxs.putIfAbsent(cleanCat, () => []);
      } else {
        if (!incomeCategoryTxs.containsKey(cleanCat) &&
            !expenseCategoryTxs.containsKey(cleanCat)) {
          final lower = cleanCat.toLowerCase();
          if (lower.contains('آمدنی') ||
              lower.contains('فروخت') ||
              lower.contains('income') ||
              lower.contains('sales') ||
              lower.contains('revenue')) {
            incomeCategoryTxs[cleanCat] = [];
          } else {
            expenseCategoryTxs[cleanCat] = [];
          }
        }
      }
    }

    // Sort transactions by date descending
    for (final list in incomeCategoryTxs.values) {
      list.sort((a, b) => b.date.compareTo(a.date));
    }
    for (final list in expenseCategoryTxs.values) {
      list.sort((a, b) => b.date.compareTo(a.date));
    }

    double totalIncome = 0;
    incomeCategoryTxs.forEach((_, list) {
      for (final tx in list) {
        totalIncome += tx.amount;
      }
    });

    double totalExpense = 0;
    expenseCategoryTxs.forEach((_, list) {
      for (final tx in list) {
        totalExpense += tx.amount;
      }
    });

    final sortedIncomeCats = incomeCategoryTxs.entries.toList()
      ..sort((a, b) {
        final sumA = a.value.fold(0.0, (s, t) => s + t.amount);
        final sumB = b.value.fold(0.0, (s, t) => s + t.amount);
        if (sumA != sumB) return sumB.compareTo(sumA);
        return a.key.compareTo(b.key);
      });

    final sortedExpenseCats = expenseCategoryTxs.entries.toList()
      ..sort((a, b) {
        final sumA = a.value.fold(0.0, (s, t) => s + t.amount);
        final sumB = b.value.fold(0.0, (s, t) => s + t.amount);
        if (sumA != sumB) return sumB.compareTo(sumA);
        return a.key.compareTo(b.key);
      });

    final hasData = sortedIncomeCats.isNotEmpty || sortedExpenseCats.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E7EB)),
          boxShadow: [
            BoxShadow(
              color: AppTheme.darkColor.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with Season Name & 3-Dot Popup Menu
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppTheme.themeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _isAgriculture
                        ? PhosphorIcons.plant(PhosphorIconsStyle.bold)
                        : PhosphorIcons.briefcase(PhosphorIconsStyle.bold),
                    size: 18,
                    color: AppTheme.themeColor,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: UrduAwareText(
                              seasonTitle,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.darkColor,
                                fontFamily: fontFamily,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (activeSeasons.length > 1) ...[
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () async {
                                final selected = await _showSeasonPicker(
                                  context,
                                  activeSeasons,
                                  isUrdu,
                                  fontFamily,
                                );
                                if (selected != null && mounted) {
                                  setState(() {
                                    _selectedSeasonId = selected.id;
                                  });
                                }
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.themeColor
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      isUrdu ? 'سیزن تبدیل کریں' : 'Switch',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        color: AppTheme.themeColor,
                                        fontWeight: FontWeight.bold,
                                        fontFamily: fontFamily,
                                      ),
                                    ),
                                    const Icon(Icons.arrow_drop_down,
                                        size: 14, color: AppTheme.themeColor),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (currentSeason.areaAcres > 0) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(4),
                                border:
                                    Border.all(color: const Color(0xFFBFDBFE)),
                              ),
                              child: UrduAwareText(
                                '${currentSeason.areaAcres.toStringAsFixed(0)} ${isUrdu ? 'ایکڑ' : 'Ac'}',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF1D4ED8),
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          UrduAwareText(
                            isUrdu
                                ? 'زمرہ جات اور خلاصہ'
                                : 'Categories & Summary',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // 3-dot popup menu for current season
                if (currentSeason.id != widget.masterProfession.id)
                  _buildSeasonPopupMenu(
                    context,
                    currentSeason,
                    isUrdu,
                    fontFamily,
                    dbService,
                  ),
              ],
            ),
            const SizedBox(height: 12),

            if (!hasData)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: UrduAwareText(
                    isUrdu
                        ? 'ابھی تک کوئی زمرہ وار اندراج نہیں ہوا'
                        : 'No category entries recorded yet',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textSecondary,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              ),

            // آمدنی کے زمرے (انکم کلر کی شیڈز)
            if (sortedIncomeCats.isNotEmpty) ...[
              Row(
                children: [
                  Icon(PhosphorIcons.arrowDownLeft(),
                      size: 14, color: AppTheme.incomeColor),
                  const SizedBox(width: 4),
                  UrduAwareText(
                    isUrdu ? 'آمدنی کے زمرے' : 'Income Categories',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.incomeColor,
                      fontFamily: fontFamily,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...sortedIncomeCats.asMap().entries.map((mapEntry) {
                final idx = mapEntry.key;
                final entry = mapEntry.value;
                final catName = entry.key;
                final txList = entry.value;
                final catSum = txList.fold(0.0, (s, t) => s + t.amount);
                final pct = totalIncome > 0
                    ? (catSum / totalIncome).clamp(0.0, 1.0)
                    : 0.0;
                final color = _getIncomeCategoryColor(idx);
                final key = 'INC:$catName';

                return _buildCategoryListItem(
                  context: context,
                  categoryName: catName,
                  key: key,
                  totalAmount: catSum,
                  percentage: pct,
                  txList: txList,
                  categoryColor: color,
                  isIncome: true,
                  isUrdu: isUrdu,
                  fontFamily: fontFamily,
                  dbService: dbService,
                  transactionSeason: currentSeason,
                );
              }),
            ],

            if (sortedIncomeCats.isNotEmpty && sortedExpenseCats.isNotEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Divider(height: 1, color: Color(0xFFE2E8F0)),
              ),

            // اخراجات کے زمرے (ایکسپینس کلر کی شیڈز)
            if (sortedExpenseCats.isNotEmpty) ...[
              Row(
                children: [
                  Icon(PhosphorIcons.arrowUpRight(),
                      size: 14, color: AppTheme.expenseColor),
                  const SizedBox(width: 4),
                  UrduAwareText(
                    isUrdu ? 'اخراجات کے زمرے' : 'Expense Categories',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.expenseColor,
                      fontFamily: fontFamily,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...sortedExpenseCats.asMap().entries.map((mapEntry) {
                final idx = mapEntry.key;
                final entry = mapEntry.value;
                final catName = entry.key;
                final txList = entry.value;
                final catSum = txList.fold(0.0, (s, t) => s + t.amount);
                final pct = totalExpense > 0
                    ? (catSum / totalExpense).clamp(0.0, 1.0)
                    : 0.0;
                final color = _getExpenseCategoryColor(idx);
                final key = 'EXP:$catName';

                return _buildCategoryListItem(
                  context: context,
                  categoryName: catName,
                  key: key,
                  totalAmount: catSum,
                  percentage: pct,
                  txList: txList,
                  categoryColor: color,
                  isIncome: false,
                  isUrdu: isUrdu,
                  fontFamily: fontFamily,
                  dbService: dbService,
                  transactionSeason: currentSeason,
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryListItem({
    required BuildContext context,
    required String categoryName,
    required String key,
    required double totalAmount,
    required double percentage,
    required List<transaction_model.Transaction> txList,
    required Color categoryColor,
    required bool isIncome,
    required bool isUrdu,
    required String fontFamily,
    required DatabaseService dbService,
    required Profession transactionSeason,
  }) {
    final isExpanded = _expandedCategoryKeys.contains(key);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isExpanded ? categoryColor : const Color(0xFFE5E7EB),
          width: isExpanded ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.darkColor.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key: ValueKey('category_$key'),
              onTap: () {
                setState(() {
                  if (isExpanded) {
                    _expandedCategoryKeys.remove(key);
                  } else {
                    _expandedCategoryKeys.add(key);
                  }
                });
              },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              UrduAwareText(
                                categoryName,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.darkColor,
                                  fontFamily: fontFamily,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 1),
                              UrduAwareText(
                                isUrdu
                                    ? '${txList.length} ${txList.length == 1 ? "اندراج" : "اندراجات"}'
                                    : '${txList.length} ${txList.length == 1 ? "entry" : "entries"}',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: AppTheme.textSecondary,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        UrduAwareText(
                          Formatters.formatAmountWithCurrency(totalAmount),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: totalAmount > 0
                                ? (isIncome
                                    ? AppTheme.incomeColor
                                    : AppTheme.expenseColor)
                                : AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: percentage,
                              minHeight: 6,
                              backgroundColor:
                                  categoryColor.withValues(alpha: 0.12),
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(categoryColor),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        UrduAwareText(
                          '${(percentage * 100).toStringAsFixed(1)}%',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: categoryColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (isExpanded) ...[
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            _buildExpandedCategoryEntries(
              context: context,
              txList: txList,
              categoryName: categoryName,
              isUrdu: isUrdu,
              fontFamily: fontFamily,
              dbService: dbService,
              transactionSeason: transactionSeason,
              isIncome: isIncome,
              categoryColor: categoryColor,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExpandedCategoryEntries({
    required BuildContext context,
    required List<transaction_model.Transaction> txList,
    required String categoryName,
    required bool isUrdu,
    required String fontFamily,
    required DatabaseService dbService,
    required Profession transactionSeason,
    required bool isIncome,
    required Color categoryColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
      child: Column(
        children: [
          if (txList.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
              child: UrduAwareText(
                isUrdu
                    ? 'اس زمرے میں ابھی کوئی اندراج نہیں ہوا'
                    : 'No entries recorded in this category yet',
                style: TextStyle(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                  fontFamily: fontFamily,
                ),
              ),
            )
          else
            ...txList.map((tx) {
              final season = (tx.professionId != null
                      ? dbService.getProfession(tx.professionId!)
                      : null) ??
                  widget.masterProfession;
              final partyName = dbService.getAccount(tx.accountId)?.name;
              final description = tx.description.isNotEmpty &&
                      tx.description != 'دیگر'
                  ? tx.description
                  : (partyName?.isNotEmpty == true ? partyName! : categoryName);
              final isIncomeTx = tx.professionSide == 'income';
              final subtitle = DateFormat('dd/MM/yy').format(tx.date) +
                  (partyName?.isNotEmpty == true ? ' • $partyName' : '');

              return Container(
                margin: const EdgeInsets.symmetric(vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: InkWell(
                  key: ValueKey('category_entry_${tx.id}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _showProfessionTransactionReceipt(
                    context,
                    tx,
                    dbService,
                  ),
                  onLongPress: () => _showTransactionOptions(
                    context,
                    tx,
                    season,
                    isUrdu,
                    fontFamily,
                    dbService,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              UrduAwareText(
                                description,
                                style: TextStyle(
                                  fontFamily: fontFamily,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: AppTheme.darkColor,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              UrduAwareText(
                                subtitle,
                                style: TextStyle(
                                  fontFamily: fontFamily,
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        UrduAwareText(
                          Formatters.formatAmountWithCurrency(tx.amount),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: isIncomeTx
                                ? AppTheme.incomeColor
                                : AppTheme.expenseColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          const SizedBox(height: 6),
          // + Add Entry button at the bottom of expanded card
          InkWell(
            key: ValueKey('add_entry_$categoryName'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _showCategoryTransactionDialog(
              context,
              transactionSeason,
              categoryName,
              isIncome ? 'income' : 'expense',
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              decoration: BoxDecoration(
                color: categoryColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: categoryColor.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    PhosphorIcons.plusCircle(PhosphorIconsStyle.bold),
                    size: 17,
                    color: categoryColor,
                  ),
                  const SizedBox(width: 6),
                  UrduAwareText(
                    isUrdu ? 'نیا اندراج شامل کریں' : 'Add New Entry',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: categoryColor,
                      fontFamily: fontFamily,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showCategoryTransactionDialog(
    BuildContext context,
    Profession season,
    String category,
    String type,
  ) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.of(dialogContext).size.height * 0.82,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: AddProjectTransactionScreen(
              profession: season,
              initialCategory: category,
              initialType: type,
              itemsOnlyInline: true,
              onInlineSaved: () => Navigator.pop(dialogContext),
            ),
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // QUICK ACTIONS — 4 buttons
  // ═══════════════════════════════════════════════════════════
  Widget _buildQuickActions({
    required List<Profession> activeSeasons,
    required List<Profession> completedSeasons,
    required bool isUrdu,
    required String? fontFamily,
    required DatabaseService dbService,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: _quickActionBtn(
              icon: PhosphorIcons.plusCircle(),
              label: isUrdu ? 'نیا اندراج' : 'Entry',
              color: AppTheme.incomeColor,
              onTap: () async {
                if (activeSeasons.isEmpty) {
                  _showStartSeasonDialog(context, isUrdu, fontFamily ?? '');
                  return;
                }
                if (activeSeasons.length > 1) {
                  final selected = await _showSeasonPicker(
                      context, activeSeasons, isUrdu, fontFamily ?? '');
                  if (selected != null && mounted) {
                    _navigateToAddTransaction(context, selected);
                  }
                } else {
                  _navigateToAddTransaction(context, activeSeasons.first);
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _quickActionBtn(
              icon: PhosphorIcons.calendarPlus(),
              label: isUrdu ? 'نیا سیزن' : 'Season',
              color: AppTheme.themeColor,
              onTap: () =>
                  _showStartSeasonDialog(context, isUrdu, fontFamily ?? ''),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _quickActionBtn(
              icon: PhosphorIcons.chartLineUp(),
              label: isUrdu ? 'رپورٹ' : 'Report',
              color: AppTheme.purpleColor,
              onTap: () => _openComparison(context),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _quickActionBtn(
              icon: completedSeasons.isNotEmpty
                  ? PhosphorIcons.checkCircle()
                  : PhosphorIcons.gear(),
              label: completedSeasons.isNotEmpty
                  ? (isUrdu
                      ? 'مکمل (${completedSeasons.length})'
                      : 'Done (${completedSeasons.length})')
                  : (isUrdu ? 'زمرے' : 'Categories'),
              color: completedSeasons.isNotEmpty
                  ? AppTheme.incomeColor
                  : AppTheme.verifiedGold,
              onTap: () {
                if (completedSeasons.isNotEmpty) {
                  _openCompletedSeasonsScreen(
                      context, isUrdu, fontFamily ?? '');
                } else {
                  _navigateToCategoriesScreen(context, isUrdu);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickActionBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE5E7EB)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(height: 5),
              UrduAwareText(
                label,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.darkColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // MINI RING (for season cards)
  // ═══════════════════════════════════════════════════════════
  Widget _buildMiniRing(Profession season, {double size = 48}) {
    double progress = 0;
    Color color = Colors.grey;

    if (season.totalIncome > 0) {
      final profit = season.totalIncome - season.totalExpense;
      if (profit < 0) {
        progress = 1.0;
        color = AppTheme.expenseColor;
      } else {
        progress = (profit / season.totalIncome).clamp(0.0, 1.0);
        if (progress >= 0.3) {
          color = AppTheme.incomeColor;
        } else if (progress >= 0.15) {
          color = AppTheme.verifiedGold;
        } else {
          color = AppTheme.themeColor;
        }
      }
    } else if (season.totalExpense > 0) {
      progress = 0;
      color = AppTheme.expenseColor;
    }

    final strokeWidth = size * 0.085;
    final fontSize = size * 0.18;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: strokeWidth,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(color),
              strokeCap: StrokeCap.round,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: UrduAwareText(
              '${(progress * 100).toStringAsFixed(0)}%',
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w900,
                color: color,
                fontFamily: null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // ACTIVE SEASONS LIST
  // ═══════════════════════════════════════════════════════════
  Widget _buildActiveSeasonsList(
    BuildContext context,
    List<Profession> seasons,
    bool isUrdu,
    String fontFamily,
    DatabaseService db,
  ) {
    if (seasons.isEmpty) {
      return _buildEmptyActiveState(context, isUrdu, fontFamily);
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: seasons.length,
      itemBuilder: (context, index) => _buildActiveSeasonCard(
          context, seasons[index], isUrdu, fontFamily, db),
    );
  }

  Widget _buildEmptyActiveState(
      BuildContext context, bool isUrdu, String fontFamily) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppTheme.themeColor.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(16),
            border:
                Border.all(color: AppTheme.themeColor.withValues(alpha: 0.15)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(PhosphorIcons.calendarPlus(),
                  size: 48, color: AppTheme.themeColor),
              const SizedBox(height: 12),
              UrduAwareText(
                isUrdu
                    ? 'کوئی جاری ${_workNoun(isUrdu)} نہیں ہے'
                    : 'No active ${_workNoun(isUrdu).toLowerCase()} found',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                    fontFamily: fontFamily),
              ),
              const SizedBox(height: 8),
              UrduAwareText(
                isUrdu
                    ? 'نیا ${_workNoun(isUrdu)} شروع کریں تاکہ حساب الگ رکھ سکیں۔'
                    : 'Start a new ${_workNoun(isUrdu).toLowerCase()} to keep records separate.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.textSecondary,
                    fontFamily: fontFamily),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () =>
                    _showStartSeasonDialog(context, isUrdu, fontFamily ?? ''),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.themeColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                icon: Icon(PhosphorIcons.plus(), size: 16),
                label: UrduAwareText(
                  isUrdu
                      ? 'نیا ${_workNoun(isUrdu)} شروع کریں'
                      : 'Start New ${_workNoun(isUrdu)}',
                  style: TextStyle(
                      fontFamily: fontFamily, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveSeasonCard(
    BuildContext context,
    Profession season,
    bool isUrdu,
    String fontFamily,
    DatabaseService db,
  ) {
    final isExpanded = _expandedSeasonIds.contains(season.id);
    final profitLabel =
        _getProfitLabel(season.totalIncome, season.netProfit, isUrdu);
    final profitColor = _getProfitColor(season.totalIncome, season.netProfit);
    final df = DateFormat('dd/MM/yy');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD1D5DB), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppTheme.darkColor.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() {
              if (isExpanded) {
                _expandedSeasonIds.remove(season.id);
              } else {
                _expandedSeasonIds.add(season.id);
              }
            }),
            borderRadius: BorderRadius.circular(16),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
                  child: Row(
                    children: [
                      // ✨ Mini ring
                      _buildMiniRing(season),
                      const SizedBox(width: 10),
                      // سیزن کا نام + بیجز
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: UrduAwareText(
                                    season.season.isNotEmpty
                                        ? season.season
                                        : (season.cropType.isNotEmpty
                                            ? "${season.cropType} ${season.createdAt.year}"
                                            : season.name),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5,
                                      color: AppTheme.darkColor,
                                      fontFamily: fontFamily,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                _buildSeasonPopupMenu(
                                    context, season, isUrdu, fontFamily, db),
                              ],
                            ),
                            const SizedBox(height: 0),
                            Row(
                              children: [
                                if (season.areaAcres > 0) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 5, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEFF6FF),
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                          color: const Color(0xFFBFDBFE)),
                                    ),
                                    child: UrduAwareText(
                                      '${season.areaAcres.toStringAsFixed(0)} ${isUrdu ? 'ایکڑ' : 'Ac'}',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF1D4ED8),
                                        fontFamily: fontFamily,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Flexible(
                                  child: UrduAwareText(
                                    df.format(season.createdAt),
                                    style: const TextStyle(
                                        fontSize: 10, color: Colors.grey),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      // Expand icon
                      Icon(
                        isExpanded
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        size: 18,
                        color: Colors.grey,
                      ),
                    ],
                  ),
                ),
                if (season.notes.trim().isNotEmpty)
                  _buildSeasonNote(context, season, isUrdu, fontFamily),
                const Divider(height: 1, indent: 12, endIndent: 12),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildSmallStat(
                          isUrdu ? 'آمدنی' : 'In',
                          season.totalIncome,
                          AppTheme.incomeColor,
                          isUrdu,
                          fontFamily),
                      _buildSmallStat(
                          isUrdu ? 'خرچ' : 'Out',
                          season.totalExpense,
                          AppTheme.expenseColor,
                          isUrdu,
                          fontFamily),
                      _buildSmallStat(profitLabel, season.netProfit,
                          profitColor, isUrdu, fontFamily),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (isExpanded) ...[
            const Divider(height: 1),
            _buildTransactionsForSeason(
                context, db, season, isUrdu, fontFamily),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }

  void _openCompletedSeasonsScreen(
    BuildContext context,
    bool isUrdu,
    String fontFamily,
  ) {
    final db = Provider.of<DatabaseService>(context, listen: false);
    final completedSeasons = db
        .getSeasons(widget.masterProfession.id)
        .where((season) => !(season.isActive ?? true))
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CompletedSeasonsScreen(
          seasons: completedSeasons,
          isUrdu: isUrdu,
          fontFamily: fontFamily,
          title: isUrdu
              ? 'مکمل شدہ ${_workNoun(isUrdu, plural: true)}'
              : 'Completed ${_workNoun(isUrdu, plural: true)}',
          emptyMessage: isUrdu
              ? 'کوئی مکمل شدہ ${_workNoun(isUrdu)} نہیں ہے'
              : 'No completed ${_workNoun(isUrdu).toLowerCase()} found',
          databaseService: db,
          seasonMenuBuilder: (context, season) => _buildSeasonPopupMenu(
            context,
            season,
            isUrdu,
            fontFamily,
            db,
          ),
          expandedContentBuilder: (context, season) {
            final profitLabel = _getProfitLabel(
              season.totalIncome,
              season.netProfit,
              isUrdu,
            );
            final profitColor = _getProfitColor(
              season.totalIncome,
              season.netProfit,
            );

            return Column(
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildSmallStat(
                        isUrdu ? 'آمدنی' : 'In',
                        season.totalIncome,
                        AppTheme.incomeColor,
                        isUrdu,
                        fontFamily,
                      ),
                      _buildSmallStat(
                        isUrdu ? 'خرچ' : 'Out',
                        season.totalExpense,
                        AppTheme.expenseColor,
                        isUrdu,
                        fontFamily,
                      ),
                      _buildSmallStat(
                        profitLabel,
                        season.netProfit,
                        profitColor,
                        isUrdu,
                        fontFamily,
                      ),
                    ],
                  ),
                ),
                if (season.notes.trim().isNotEmpty)
                  _buildSeasonNote(context, season, isUrdu, fontFamily),
                _buildTransactionsForSeason(
                    context, db, season, isUrdu, fontFamily),
                const SizedBox(height: 8),
              ],
            );
          },
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // SEASON POPUP MENU
  // ═══════════════════════════════════════════════════════════
  Widget _buildSeasonPopupMenu(
    BuildContext context,
    Profession season,
    bool isUrdu,
    String fontFamily,
    DatabaseService db,
  ) {
    final isActive = season.isActive ?? true;

    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      icon: Icon(Icons.more_vert, size: 16, color: Colors.grey.shade600),
      onSelected: (value) async {
        switch (value) {
          case 'edit':
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CompleteSeasonScreen(
                  season: season,
                  isEditingDetails: true,
                ),
              ),
            );
            break;
          case 'complete':
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CompleteSeasonScreen(season: season),
              ),
            );
            break;
          case 'reactivate':
            try {
              await db.updateProfession(
                season.copyWith(
                  isActive: true,
                  updatedAt: DateTime.now(),
                ),
              );
              if (context.mounted) {
                AppToast.success(
                  context,
                  isUrdu
                      ? '${_workNoun(isUrdu)} دوبارہ جاری کر دیا'
                      : '${_workNoun(isUrdu)} reactivated',
                );
              }
            } catch (e) {
              if (context.mounted) {
                AppToast.error(
                  context,
                  isUrdu ? 'دوبارہ جاری نہیں ہو سکا' : 'Could not reactivate',
                );
              }
            }
            break;
          case 'duplicate':
            await _duplicateSeason(context, season, db, isUrdu, fontFamily);
            break;
          case 'delete':
            await _confirmDeleteSeason(context, season, db, isUrdu, fontFamily);
            break;
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'edit',
          child: Row(
            children: [
              Icon(PhosphorIcons.pencilSimple(),
                  size: 16, color: AppTheme.themeColor),
              const SizedBox(width: 8),
              UrduAwareText(
                isUrdu ? 'تفصیلات میں ترمیم' : 'Edit details',
                style: TextStyle(fontFamily: fontFamily, fontSize: 13),
              ),
            ],
          ),
        ),
        if (isActive)
          PopupMenuItem(
            value: 'complete',
            child: Row(
              children: [
                Icon(PhosphorIcons.checkCircle(),
                    size: 16, color: AppTheme.incomeColor),
                const SizedBox(width: 8),
                UrduAwareText(
                  isUrdu ? 'مکمل کریں' : 'Complete',
                  style: TextStyle(fontFamily: fontFamily, fontSize: 13),
                ),
              ],
            ),
          )
        else
          PopupMenuItem(
            value: 'reactivate',
            child: Row(
              children: [
                Icon(PhosphorIcons.arrowClockwise(),
                    size: 16, color: AppTheme.themeColor),
                const SizedBox(width: 8),
                UrduAwareText(
                  isUrdu ? 'دوبارہ جاری کریں' : 'Reactivate',
                  style: TextStyle(fontFamily: fontFamily, fontSize: 13),
                ),
              ],
            ),
          ),
        PopupMenuItem(
          value: 'duplicate',
          child: Row(
            children: [
              Icon(PhosphorIcons.copy(), size: 16, color: AppTheme.themeColor),
              const SizedBox(width: 8),
              UrduAwareText(
                isUrdu ? 'نقل بنائیں' : 'Duplicate',
                style: TextStyle(fontFamily: fontFamily, fontSize: 13),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(PhosphorIcons.trash(),
                  size: 16, color: AppTheme.expenseColor),
              const SizedBox(width: 8),
              UrduAwareText(
                isUrdu ? 'حذف کریں' : 'Delete',
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 13,
                  color: AppTheme.expenseColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _duplicateSeason(
    BuildContext context,
    Profession season,
    DatabaseService db,
    bool isUrdu,
    String fontFamily,
  ) async {
    final nameController = TextEditingController(
      text: '${season.season.isNotEmpty ? season.season : season.name} (Copy)',
    );

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: UrduAwareText(
          isUrdu
              ? '${_workNoun(isUrdu)} کی نقل'
              : 'Duplicate ${_workNoun(isUrdu)}',
          style: TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: nameController,
          autofocus: true,
          style: TextStyle(fontFamily: fontFamily),
          decoration: InputDecoration(
            labelText: isUrdu ? 'نیا نام' : 'New name',
            labelStyle: TextStyle(fontFamily: fontFamily),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel'),
          ),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: AppTheme.themeColor),
            onPressed: () =>
                Navigator.pop(dialogContext, nameController.text.trim()),
            child: UrduAwareText(
              isUrdu ? 'بنائیں' : 'Create',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    Future.delayed(const Duration(milliseconds: 500), () {
      nameController.dispose();
    });

    if (newName == null || newName.isEmpty || !context.mounted) return;

    try {
      final now = DateTime.now();
      final newSeason = season.copyWith(
        id: now.microsecondsSinceEpoch.toString(),
        name: newName,
        season: newName,
        isActive: true,
        createdAt: now,
        updatedAt: now,
        totalIncome: 0,
        totalExpense: 0,
        notes: '',
      );
      await db.addProfession(newSeason);
      if (context.mounted) {
        AppToast.success(
          context,
          isUrdu ? 'نقل بنا دی گئی' : 'Duplicated successfully',
        );
      }
    } catch (e) {
      if (context.mounted) {
        AppToast.error(
          context,
          isUrdu ? 'نقل نہیں بن سکی' : 'Could not duplicate',
          subtitle: e.toString(),
        );
      }
    }
  }

  Future<void> _confirmDeleteSeason(
    BuildContext context,
    Profession season,
    DatabaseService db,
    bool isUrdu,
    String fontFamily,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: UrduAwareText(
          isUrdu
              ? '${_workNoun(isUrdu)} حذف کریں؟'
              : 'Delete ${_workNoun(isUrdu)}?',
          style: TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold),
        ),
        content: UrduAwareText(
          isUrdu
              ? 'اس ${_workNoun(isUrdu)} سے منسلک تمام لین دین بھی حذف ہو جائیں گے۔ کیا آپ واقعی حذف کرنا چاہتے ہیں؟'
              : 'All transactions linked to this ${_workNoun(isUrdu).toLowerCase()} will also be removed. Are you sure?',
          style: TextStyle(fontFamily: fontFamily, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: UrduAwareText(
              isUrdu ? 'حذف کریں' : 'Delete',
              style: const TextStyle(
                  color: AppTheme.expenseColor, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await db.deleteProfession(season.id);
      if (context.mounted) {
        AppToast.success(context, isUrdu ? 'حذف کر دیا گیا' : 'Deleted');
      }
    } catch (e) {
      if (context.mounted) {
        AppToast.error(
          context,
          isUrdu ? 'حذف نہیں ہو سکا' : 'Could not delete',
          subtitle: e.toString(),
        );
      }
    }
  }

  // ═══════════════════════════════════════════════════════════
  // TRANSACTIONS
  // ═══════════════════════════════════════════════════════════
  Widget _buildTransactionsForSeason(
    BuildContext context,
    DatabaseService db,
    Profession season,
    bool isUrdu,
    String fontFamily,
  ) {
    final txs = db
        .getAllTransactions()
        .where((t) => t.professionId == season.id)
        .toList();
    txs.sort((a, b) => b.date.compareTo(a.date));

    if (txs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: UrduAwareText(
            isUrdu ? 'کوئی ٹرانزیکشن نہیں' : 'No transactions',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey,
              fontFamily: fontFamily,
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: txs.length,
      itemBuilder: (context, index) {
        return _buildTransactionItem(
          context,
          txs[index],
          season,
          isUrdu,
          fontFamily,
          isLast: index == txs.length - 1,
        );
      },
    );
  }

  Widget _buildTransactionItem(
    BuildContext context,
    transaction_model.Transaction t,
    Profession season,
    bool isUrdu,
    String fontFamily, {
    bool isLast = false,
  }) {
    final isIncome = t.professionSide == 'income';
    final db = Provider.of<DatabaseService>(context, listen: false);
    final account = db.getAccount(t.accountId);
    final partyName = account?.name;

    String cleanCategory = t.category;
    if (cleanCategory.startsWith('INC:'))
      cleanCategory = cleanCategory.substring(4);
    if (cleanCategory.startsWith('EXP:'))
      cleanCategory = cleanCategory.substring(4);
    if (cleanCategory == 'income' || cleanCategory == 'expense')
      cleanCategory = '';

    final String primaryTitle = (partyName != null && partyName.isNotEmpty)
        ? partyName
        : (cleanCategory.isNotEmpty ? cleanCategory : t.category);

    final bool hasCustomNote =
        t.voiceNote != null && t.voiceNote!.trim().isNotEmpty;
    final bool isPending = t.pendingAmount > 0.01;

    return Column(
      children: [
        Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: () => _showProfessionTransactionReceipt(
              context,
              t,
              db,
            ),
            onLongPress: () => _showTransactionOptions(
                context, t, season, isUrdu, fontFamily, db),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: UrduAwareText(
                                t.description.isNotEmpty
                                    ? t.description
                                    : primaryTitle,
                                style: TextStyle(
                                  fontFamily: fontFamily,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: AppTheme.darkColor,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isPending) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: AppTheme.expenseColor
                                      .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  isUrdu ? 'ادھار' : 'Credit',
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.expenseColor,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              UrduAwareText(
                                DateFormat('dd MMM').format(t.date),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              if (partyName != null &&
                                  partyName.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Container(
                                  width: 3,
                                  height: 3,
                                  decoration: const BoxDecoration(
                                    color: Colors.grey,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                UrduAwareText(
                                  partyName,
                                  style: TextStyle(
                                    color: AppTheme.themeColor,
                                    fontSize: 11,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ],
                              if (cleanCategory.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Container(
                                  width: 3,
                                  height: 3,
                                  decoration: const BoxDecoration(
                                    color: Colors.grey,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                UrduAwareText(
                                  cleanCategory,
                                  style: TextStyle(
                                    color: AppTheme.purpleColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ],
                              if (hasCustomNote) ...[
                                const SizedBox(width: 6),
                                const Icon(Icons.link_rounded,
                                    size: 11, color: AppTheme.themeColor),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isIncome
                            ? PhosphorIcons.arrowDownLeft()
                            : PhosphorIcons.arrowUpRight(),
                        color: isIncome
                            ? AppTheme.incomeColor
                            : AppTheme.expenseColor,
                        size: 12,
                      ),
                      const SizedBox(width: 3),
                      UrduAwareText(
                        Formatters.formatAmountWithCurrency(t.amount),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isIncome
                              ? AppTheme.incomeColor
                              : AppTheme.expenseColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!isLast)
          const Divider(height: 1, indent: 12, endIndent: 12, thickness: 0.5),
      ],
    );
  }

  void _showProfessionTransactionReceipt(
    BuildContext context,
    transaction_model.Transaction transaction,
    DatabaseService database,
  ) {
    final isUrdu = Provider.of<LanguageService>(context, listen: false).isUrdu;
    final season = transaction.professionId == null
        ? widget.masterProfession
        : database.getProfession(transaction.professionId!) ??
            widget.masterProfession;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ActivityReceiptDialog(
          transaction: transaction,
          account: database.getAccount(transaction.accountId),
          isUrdu: isUrdu,
          onEdit: () {
            Navigator.pop(dialogContext);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AddProjectTransactionScreen(
                  profession: season,
                  transactionToEdit: transaction,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _showTransactionOptions(
    BuildContext context,
    transaction_model.Transaction tx,
    Profession season,
    bool isUrdu,
    String fontFamily,
    DatabaseService db,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Icon(PhosphorIcons.pencilSimple(),
                    color: AppTheme.themeColor),
                title: UrduAwareText(
                  isUrdu ? 'ترمیم کریں' : 'Edit',
                  style: TextStyle(
                      fontFamily: fontFamily, fontWeight: FontWeight.bold),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AddProjectTransactionScreen(
                        profession: season,
                        transactionToEdit: tx,
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: Icon(PhosphorIcons.notePencil(),
                    color: AppTheme.themeColor),
                title: UrduAwareText(
                  isUrdu ? 'نوٹ شامل کریں' : 'Add note',
                  style: TextStyle(
                      fontFamily: fontFamily, fontWeight: FontWeight.bold),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showTransactionNoteInputDialog(
                      context, tx, season, isUrdu, fontFamily, db);
                },
              ),
              ListTile(
                leading:
                    Icon(PhosphorIcons.trash(), color: AppTheme.expenseColor),
                title: UrduAwareText(
                  isUrdu ? 'حذف کریں' : 'Delete',
                  style: TextStyle(
                    fontFamily: fontFamily,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.expenseColor,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showDeleteTransactionDialog(
                      context, tx, isUrdu, fontFamily, db);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTransactionNoteInputDialog(
    BuildContext context,
    transaction_model.Transaction tx,
    Profession season,
    bool isUrdu,
    String fontFamily,
    DatabaseService db,
  ) {
    final initialNote =
        (tx.voiceNote != null && tx.voiceNote != 'LINKED') ? tx.voiceNote! : '';
    final noteController = TextEditingController(text: initialNote);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.link_rounded,
                color: AppTheme.themeColor, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: UrduAwareText(
                isUrdu ? 'انٹری کا نوٹ' : 'Transaction note',
                style: TextStyle(
                    fontFamily: fontFamily,
                    fontWeight: FontWeight.bold,
                    fontSize: 15),
              ),
            ),
          ],
        ),
        content: TextField(
          controller: noteController,
          maxLines: 3,
          style: TextStyle(fontFamily: fontFamily),
          decoration: InputDecoration(
            hintText: isUrdu
                ? 'اس انٹری یا خرچ کے متعلق نوٹ لکھیں...'
                : 'Write a note for this transaction...',
            hintStyle: TextStyle(fontFamily: fontFamily, fontSize: 12),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel'),
          ),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: AppTheme.themeColor),
            onPressed: () async {
              final newNote = noteController.text.trim();
              Navigator.pop(dialogContext);
              try {
                final updatedTx = transaction_model.Transaction.fromMap({
                  ...tx.toMap(),
                  'voiceNote': newNote.isNotEmpty ? newNote : 'LINKED',
                  'updatedAt': DateTime.now().toIso8601String(),
                });
                await db.updateTransaction(updatedTx);
                if (context.mounted) {
                  AppToast.success(
                    context,
                    isUrdu ? 'نوٹ محفوظ ہو گیا' : 'Note saved',
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  AppToast.error(
                    context,
                    isUrdu ? 'نوٹ محفوظ نہیں ہو سکا' : 'Could not save note',
                    subtitle: e.toString(),
                  );
                }
              }
            },
            child: UrduAwareText(
              isUrdu ? 'محفوظ کریں' : 'Save',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    ).whenComplete(() {
      Future.delayed(const Duration(milliseconds: 500), () {
        noteController.dispose();
      });
    });
  }

  void _showDeleteTransactionDialog(
    BuildContext context,
    transaction_model.Transaction t,
    bool isUrdu,
    String fontFamily,
    DatabaseService db,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: UrduAwareText(
          isUrdu ? 'ٹرانزیکشن حذف کریں؟' : 'Delete Transaction?',
          style: TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold),
        ),
        content: UrduAwareText(
          isUrdu
              ? 'کیا آپ واقعی یہ ٹرانزیکشن حذف کرنا چاہتے ہیں؟'
              : 'Are you sure you want to delete this transaction?',
          style: TextStyle(fontFamily: fontFamily),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              try {
                await db.deleteTransaction(t.id);
                if (context.mounted) {
                  AppToast.success(context, isUrdu ? 'حذف ہو گیا' : 'Deleted');
                }
              } catch (e) {
                if (context.mounted) {
                  AppToast.error(
                    context,
                    isUrdu ? 'حذف نہیں ہو سکا' : 'Could not delete',
                    subtitle: e.toString(),
                  );
                }
              }
            },
            child: UrduAwareText(
              isUrdu ? 'حذف کریں' : 'Delete',
              style: const TextStyle(
                  color: AppTheme.expenseColor, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // SEASON NOTE
  // ═══════════════════════════════════════════════════════════
  Widget _buildSeasonNote(
    BuildContext context,
    Profession season,
    bool isUrdu,
    String fontFamily,
  ) {
    final note = season.notes.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _showSeasonNoteDialog(context, note, isUrdu, fontFamily),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: UrduAwareText(
                    note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[800],
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(PhosphorIcons.arrowSquareOut(),
                    size: 12, color: Colors.grey[600]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSeasonNoteDialog(
      BuildContext context, String note, bool isUrdu, String fontFamily) {
    final lines = note
        .split(RegExp(r'\n(---|──────────────────|\s*[-─]{3,}\s*)\n|\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: UrduAwareText(
          isUrdu ? '${_workNoun(isUrdu)} کا نوٹ' : '${_workNoun(isUrdu)} Note',
          style: TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold),
        ),
        content: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(dialogContext).size.height * 0.6),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List.generate(lines.length, (index) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (index > 0)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Divider(height: 1, color: Color(0xFFE2E8F0)),
                      ),
                    UrduAwareText(
                      lines[index],
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppTheme.darkColor,
                        fontFamily: fontFamily,
                        height: 1.4,
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: UrduAwareText(isUrdu ? 'بند کریں' : 'Close'),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // SEASON PICKER
  // ═══════════════════════════════════════════════════════════
  Future<Profession?> _showSeasonPicker(
    BuildContext context,
    List<Profession> seasons,
    bool isUrdu,
    String fontFamily,
  ) async {
    return showModalBottomSheet<Profession>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              UrduAwareText(
                isUrdu
                    ? 'کس ${_workNoun(isUrdu)} میں اندراج کرنا ہے؟'
                    : 'Which ${_workNoun(isUrdu).toLowerCase()}?',
                style: TextStyle(
                    fontFamily: fontFamily,
                    fontWeight: FontWeight.bold,
                    fontSize: 15),
              ),
              const SizedBox(height: 12),
              ...seasons.map((s) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading:
                        Icon(PhosphorIcons.plant(), color: AppTheme.themeColor),
                    title: UrduAwareText(
                      s.season.isNotEmpty
                          ? s.season
                          : (s.cropType.isNotEmpty ? s.cropType : s.name),
                      style: TextStyle(
                          fontFamily: fontFamily,
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5),
                    ),
                    subtitle: s.areaAcres > 0
                        ? UrduAwareText(
                            '${s.areaAcres.toStringAsFixed(0)} ${isUrdu ? 'ایکڑ' : 'acres'}',
                            style: TextStyle(
                                fontFamily: fontFamily,
                                fontSize: 11,
                                color: AppTheme.textSecondary),
                          )
                        : null,
                    trailing: Icon(Icons.arrow_forward_ios,
                        size: 12, color: AppTheme.textSecondary),
                    onTap: () => Navigator.pop(sheetContext, s),
                  )),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // START NEW SEASON
  // ═══════════════════════════════════════════════════════════
  Future<void> _showStartSeasonDialog(
    BuildContext context,
    bool isUrdu,
    String fontFamily,
  ) async {
    final nameController = TextEditingController(
      text: isUrdu ? 'نیا ${_workNoun(isUrdu)}' : 'New ${_workNoun(isUrdu)}',
    );

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: UrduAwareText(
          isUrdu
              ? 'نیا ${_workNoun(isUrdu)} شروع کریں'
              : 'Start New ${_workNoun(isUrdu)}',
          style: TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: nameController,
          autofocus: true,
          style: TextStyle(fontFamily: fontFamily),
          decoration: InputDecoration(
            labelText: isUrdu
                ? '${_workNoun(isUrdu)} کا نام'
                : '${_workNoun(isUrdu)} name',
            hintText: isUrdu
                ? 'مثلاً: گندم 2026، کپاس 2026'
                : 'e.g. Wheat 2026, Cotton 2026',
            labelStyle: TextStyle(fontFamily: fontFamily),
            hintStyle: TextStyle(fontFamily: fontFamily, fontSize: 12),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel'),
          ),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: AppTheme.themeColor),
            onPressed: () =>
                Navigator.pop(dialogContext, nameController.text.trim()),
            child: UrduAwareText(
              isUrdu ? 'شروع کریں' : 'Start',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    Future.delayed(const Duration(milliseconds: 500), () {
      nameController.dispose();
    });

    if (result == null || result.isEmpty || !mounted) return;

    try {
      final db = Provider.of<DatabaseService>(context, listen: false);
      final now = DateTime.now();
      final newSeason = Profession(
        id: now.microsecondsSinceEpoch.toString(),
        name: result,
        season: result,
        categories: widget.masterProfession.categories,
        parentId: widget.masterProfession.id,
        categoryType: widget.masterProfession.categoryType,
        isActive: true,
        isMaster: false,
        startDate: now,
        createdAt: now,
        updatedAt: now,
      );
      await db.addProfession(newSeason);
      if (context.mounted) {
        AppToast.success(
          context,
          isUrdu
              ? 'نیا ${_workNoun(isUrdu)} شروع ہو گیا'
              : 'New ${_workNoun(isUrdu).toLowerCase()} started',
        );
      }
    } catch (e) {
      if (context.mounted) {
        AppToast.error(
          context,
          isUrdu
              ? '${_workNoun(isUrdu)} شروع نہیں ہو سکا'
              : 'Could not start ${_workNoun(isUrdu).toLowerCase()}',
          subtitle: e.toString(),
        );
      }
    }
  }

  // ═══════════════════════════════════════════════════════════
  // NAVIGATION HELPERS
  // ═══════════════════════════════════════════════════════════
  void _navigateToAddTransaction(BuildContext context, Profession season) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddProjectTransactionScreen(
          profession: season,
        ),
      ),
    );
  }

  void _navigateToCategoriesScreen(BuildContext context, bool isUrdu) {
    final db = Provider.of<DatabaseService>(context, listen: false);
    final masterId =
        widget.masterProfession.parentId ?? widget.masterProfession.id;
    final masterProf = db.getProfession(masterId) ?? widget.masterProfession;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoriesManagementScreen(
          categories: masterProf.categories,
          isUrdu: isUrdu,
          categoryType: ProfessionsConfig.categoryTypeFor(masterProf),
          onCategoriesUpdated: (updated) async {
            await db.updateProfession(
              masterProf.copyWith(
                categories: updated,
                updatedAt: DateTime.now(),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openComparison(BuildContext context) {
    final db = Provider.of<DatabaseService>(context, listen: false);
    final seasons = db.getSeasons(widget.masterProfession.id);
    if (seasons.isEmpty) {
      AppToast.warning(
        context,
        Provider.of<LanguageService>(context, listen: false).isUrdu
            ? 'موازنے کے لیے کوئی سیزن نہیں'
            : 'No seasons to compare',
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SeasonComparisonScreen(seasonA: seasons.first),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // HELPERS
  // ═══════════════════════════════════════════════════════════
  String _getProfitLabel(double income, double netProfit, bool isUrdu) {
    if (income == 0 && netProfit <= 0) {
      return isUrdu ? 'آمدنی درج نہیں' : 'No Income';
    }
    if (netProfit > 0) return isUrdu ? 'بچت' : 'Savings';
    return isUrdu ? 'خسارہ' : 'Loss';
  }

  Color _getProfitColor(double income, double netProfit) {
    if (income == 0 && netProfit <= 0) return Colors.grey.shade700;
    if (netProfit > 0) return AppTheme.incomeColor;
    return AppTheme.expenseColor;
  }

  Widget _buildSmallStat(
    String label,
    double value,
    Color color,
    bool isUrdu,
    String fontFamily,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UrduAwareText(
          label,
          style: TextStyle(
            fontSize: 10,
            color: AppTheme.textSecondary,
            fontFamily: fontFamily,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 1),
        UrduAwareText(
          Formatters.formatAmountWithCurrency(value),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w900,
            color: color,
            fontFamily: null,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
