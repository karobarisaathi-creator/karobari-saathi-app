// lib/features/professions/completed_seasons_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/models/transaction_model.dart'
    as transaction_model;
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/config/professions_config.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/features/shopkeeper/widgets/activity_receipt_dialog.dart';
import 'package:account_app/features/professions/add_project_transaction_screen.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';

typedef CompletedSeasonWidgetBuilder = Widget Function(
  BuildContext context,
  Profession season,
);

class CompletedSeasonsScreen extends StatefulWidget {
  final List<Profession> seasons;
  final bool isUrdu;
  final String fontFamily;
  final String title;
  final String emptyMessage;
  final DatabaseService databaseService;
  final CompletedSeasonWidgetBuilder seasonMenuBuilder;
  final CompletedSeasonWidgetBuilder expandedContentBuilder;

  const CompletedSeasonsScreen({
    super.key,
    required this.seasons,
    required this.isUrdu,
    required this.fontFamily,
    required this.title,
    required this.emptyMessage,
    required this.databaseService,
    required this.seasonMenuBuilder,
    required this.expandedContentBuilder,
  });

  @override
  State<CompletedSeasonsScreen> createState() =>
      _CompletedSeasonsScreenState();
}

class _CompletedSeasonsScreenState extends State<CompletedSeasonsScreen> {
  late final PageController _pageController;
  late final List<GlobalKey> _timelineKeys;
  final Set<String> _expandedCategoryKeys = {};
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _timelineKeys = List.generate(widget.seasons.length, (_) => GlobalKey());
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _selectPage(int index) {
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOut,
    );
  }

  void _onPageChanged(int index) {
    setState(() => _currentPage = index);
    final itemContext = _timelineKeys[index].currentContext;
    if (itemContext != null) {
      Scrollable.ensureVisible(
        itemContext,
        alignment: 0.5,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeInOut,
      );
    }
  }

  String _seasonName(Profession season) {
    if (season.season.isNotEmpty) return season.season;
    if (season.cropType.isNotEmpty) return season.cropType;
    return season.name;
  }

  String _seasonTitle(Profession season) {
    final name = _seasonName(season);
    final year = (season.startDate ?? season.createdAt).year.toString();
    return name.contains(year) ? name : '$name $year';
  }

  Color _getIncomeCategoryColor(int index) {
    final incomeShades = const [
      Color(0xFF059669),
      Color(0xFF10B981),
      Color(0xFF047857),
      Color(0xFF16A34A),
      Color(0xFF0D9488),
      Color(0xFF15803D),
      Color(0xFF065F46),
      Color(0xFF14B8A6),
    ];
    return incomeShades[index % incomeShades.length];
  }

  Color _getExpenseCategoryColor(int index) {
    final expenseShades = const [
      Color(0xFFDC2626),
      Color(0xFFEF4444),
      Color(0xFFB91C1C),
      Color(0xFFE11D48),
      Color(0xFFEA580C),
      Color(0xFFBE123C),
      Color(0xFF991B1B),
      Color(0xFFF43F5E),
    ];
    return expenseShades[index % expenseShades.length];
  }

  void _showProfessionTransactionReceipt(
    BuildContext context,
    transaction_model.Transaction transaction,
    Profession season,
  ) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ActivityReceiptDialog(
          transaction: transaction,
          account: widget.databaseService.getAccount(transaction.accountId),
          isUrdu: widget.isUrdu,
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

  Widget _buildSeasonOverviewCard(BuildContext context, Profession season) {
    final start =
        DateFormat('dd/MM/yy').format(season.startDate ?? season.createdAt);
    final end =
        DateFormat('dd/MM/yy').format(season.endDate ?? season.updatedAt);
    final netProfit = season.totalIncome - season.totalExpense;
    final hasIncome = season.totalIncome > 0;
    final profitColor = !hasIncome
        ? AppTheme.textSecondary
        : netProfit >= 0
            ? AppTheme.incomeColor
            : AppTheme.expenseColor;
    final profitLabel = !hasIncome
        ? (widget.isUrdu ? 'آمدنی درج نہیں' : 'No Income')
        : widget.isUrdu
            ? (netProfit >= 0 ? 'منافع' : 'نقصان')
            : (netProfit >= 0 ? 'Profit' : 'Loss');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppTheme.themeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  season.cropType.isNotEmpty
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
                    UrduAwareText(
                      _seasonTitle(season),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkColor,
                        fontFamily: widget.fontFamily,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (season.areaAcres > 0) ...[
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
                              '${season.areaAcres.toStringAsFixed(0)} ${widget.isUrdu ? 'ایکڑ' : 'Ac'}',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF1D4ED8),
                                fontFamily: widget.fontFamily,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        UrduAwareText(
                          '$start - $end',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppTheme.textSecondary,
                            fontFamily: widget.fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              widget.seasonMenuBuilder(context, season),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildSummaryStat(
                  widget.isUrdu ? 'آمدنی' : 'Income',
                  season.totalIncome,
                  AppTheme.incomeColor,
                ),
                Container(width: 1, height: 24, color: const Color(0xFFE2E8F0)),
                _buildSummaryStat(
                  widget.isUrdu ? 'خرچ' : 'Expense',
                  season.totalExpense,
                  AppTheme.expenseColor,
                ),
                Container(width: 1, height: 24, color: const Color(0xFFE2E8F0)),
                _buildSummaryStat(
                  profitLabel,
                  netProfit.abs(),
                  profitColor,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryStat(String label, double value, Color color) {
    return Column(
      children: [
        UrduAwareText(
          label,
          style: TextStyle(
            fontSize: 10,
            color: AppTheme.textSecondary,
            fontFamily: widget.fontFamily,
          ),
        ),
        const SizedBox(height: 2),
        UrduAwareText(
          Formatters.formatAmountWithCurrency(value),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildCategorySummaryCardForSeason(
      BuildContext context, Profession season) {
    final dbService = widget.databaseService;
    final masterId = season.parentId ?? season.id;
    final masterProf = dbService.getProfession(masterId) ?? season;

    final seasonIds = {season.id, masterId};
    final allTxs = dbService.getAllTransactions().where((t) {
      return seasonIds.contains(t.professionId);
    }).toList();

    final incomeCategoryTxs = <String, List<transaction_model.Transaction>>{};
    final expenseCategoryTxs = <String, List<transaction_model.Transaction>>{};

    for (final t in allTxs) {
      var cat = t.category;
      if (cat.startsWith('INC:')) cat = cat.substring(4);
      if (cat.startsWith('EXP:')) cat = cat.substring(4);
      cat = cat.trim();
      if (cat == 'income' || cat == 'expense' || cat.isEmpty) {
        cat = widget.isUrdu ? 'دیگر' : 'Other';
      }
      if (t.type == 'income' || t.professionSide == 'income') {
        incomeCategoryTxs.putIfAbsent(cat, () => []).add(t);
      } else {
        expenseCategoryTxs.putIfAbsent(cat, () => []).add(t);
      }
    }

    List<String> masterCats = masterProf.categories;
    if (masterCats.isEmpty) {
      masterCats = ProfessionsConfig.defaultCategories(
        ProfessionsConfig.categoryTypeFor(masterProf),
        isUrdu: widget.isUrdu,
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

    return Container(
      padding: const EdgeInsets.all(8),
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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppTheme.themeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  PhosphorIcons.chartPie(PhosphorIconsStyle.bold),
                  size: 16,
                  color: AppTheme.themeColor,
                ),
              ),
              const SizedBox(width: 8),
              UrduAwareText(
                widget.isUrdu
                    ? 'زمرہ وار تفصیل و خلاصہ'
                    : 'Category Wise Breakdown',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                  fontFamily: widget.fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!hasData)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: UrduAwareText(
                  widget.isUrdu
                      ? 'ابھی تک کوئی زمرہ وار اندراج نہیں ہوا'
                      : 'No category entries recorded yet',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.textSecondary,
                    fontFamily: widget.fontFamily,
                  ),
                ),
              ),
            ),
          if (sortedIncomeCats.isNotEmpty) ...[
            Row(
              children: [
                Icon(PhosphorIcons.arrowDownLeft(),
                    size: 14, color: AppTheme.incomeColor),
                const SizedBox(width: 4),
                UrduAwareText(
                  widget.isUrdu ? 'آمدنی کے زمرے' : 'Income Categories',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.incomeColor,
                    fontFamily: widget.fontFamily,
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
              final key = '${season.id}:INC:$catName';

              return _buildCategoryListItem(
                context: context,
                categoryName: catName,
                key: key,
                totalAmount: catSum,
                percentage: pct,
                txList: txList,
                categoryColor: color,
                isIncome: true,
                season: season,
              );
            }),
          ],
          if (sortedIncomeCats.isNotEmpty && sortedExpenseCats.isNotEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Divider(height: 1, color: Color(0xFFE2E8F0)),
            ),
          if (sortedExpenseCats.isNotEmpty) ...[
            Row(
              children: [
                Icon(PhosphorIcons.arrowUpRight(),
                    size: 14, color: AppTheme.expenseColor),
                const SizedBox(width: 4),
                UrduAwareText(
                  widget.isUrdu ? 'اخراجات کے زمرے' : 'Expense Categories',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.expenseColor,
                    fontFamily: widget.fontFamily,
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
              final key = '${season.id}:EXP:$catName';

              return _buildCategoryListItem(
                context: context,
                categoryName: catName,
                key: key,
                totalAmount: catSum,
                percentage: pct,
                txList: txList,
                categoryColor: color,
                isIncome: false,
                season: season,
              );
            }),
          ],
        ],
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
    required Profession season,
  }) {
    final isExpanded = _expandedCategoryKeys.contains(key);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isExpanded ? categoryColor : const Color(0xFFE5E7EB),
          width: isExpanded ? 1.5 : 1.0,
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
          InkWell(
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
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: categoryColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          isIncome
                              ? PhosphorIcons.arrowDownLeft()
                              : PhosphorIcons.arrowUpRight(),
                          size: 14,
                          color: categoryColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UrduAwareText(
                              categoryName,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.darkColor,
                                fontFamily: widget.fontFamily,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 1),
                            UrduAwareText(
                              widget.isUrdu
                                  ? '${txList.length} ${txList.length == 1 ? "اندراج" : "اندراجات"}'
                                  : '${txList.length} ${txList.length == 1 ? "entry" : "entries"}',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppTheme.textSecondary,
                                fontFamily: widget.fontFamily,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      UrduAwareText(
                        Formatters.formatAmountWithCurrency(totalAmount),
                        style: TextStyle(
                          fontSize: 12,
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
          if (isExpanded) ...[
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(12)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 4, vertical: 4),
                    child: Row(
                      children: [
                        Icon(PhosphorIcons.listBullets(),
                            size: 14, color: categoryColor),
                        const SizedBox(width: 4),
                        UrduAwareText(
                          widget.isUrdu ? 'تمام اندراجات:' : 'All Entries:',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: categoryColor,
                            fontFamily: widget.fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (txList.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 12, horizontal: 8),
                      child: Center(
                        child: UrduAwareText(
                          widget.isUrdu
                              ? 'اس زمرے میں ابھی کوئی اندراج نہیں ہوا'
                              : 'No entries recorded in this category yet',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary,
                            fontFamily: widget.fontFamily,
                          ),
                        ),
                      ),
                    )
                  else
                    ...txList.map((tx) {
                      final account =
                          widget.databaseService.getAccount(tx.accountId);
                      final partyName = account?.name;
                      final df = DateFormat('dd/MM/yy');
                      final isTxIncome = tx.professionSide == 'income';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          child: ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 2),
                            onTap: () => _showProfessionTransactionReceipt(
                              context,
                              tx,
                              season,
                            ),
                            title: UrduAwareText(
                              tx.description.isNotEmpty
                                  ? tx.description
                                  : (partyName != null && partyName.isNotEmpty
                                      ? partyName
                                      : categoryName),
                              style: TextStyle(
                                fontFamily: widget.fontFamily,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: AppTheme.darkColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: UrduAwareText(
                              '${df.format(tx.date)}${partyName != null && partyName.isNotEmpty ? ' • $partyName' : ''}',
                              style: TextStyle(
                                fontFamily: widget.fontFamily,
                                fontSize: 10,
                                color: AppTheme.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: UrduAwareText(
                              Formatters.formatAmountWithCurrency(tx.amount),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: isTxIncome
                                    ? AppTheme.incomeColor
                                    : AppTheme.expenseColor,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: ScreenAppBar(title: widget.title, isUrdu: widget.isUrdu),
      body: widget.seasons.isEmpty
          ? Center(
              child: UrduAwareText(
                widget.emptyMessage,
                style: TextStyle(
                  fontFamily: widget.fontFamily,
                  color: AppTheme.textSecondary,
                  fontSize: 13,
                ),
              ),
            )
          : Column(
              children: [
                // Top Horizontal Slider Tabs
                SizedBox(
                  height: 60,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: widget.seasons.length,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    itemBuilder: (context, index) {
                      final season = widget.seasons[index];
                      final isSelected = index == _currentPage;

                      return SizedBox(
                        key: _timelineKeys[index],
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            onTap: () => _selectPage(index),
                            borderRadius: BorderRadius.circular(20),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppTheme.themeColor
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? AppTheme.themeColor
                                      : const Color(0xFFE2E8F0),
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: AppTheme.themeColor
                                              .withValues(alpha: 0.3),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : [],
                              ),
                              child: Center(
                                child: UrduAwareText(
                                  _seasonTitle(season),
                                  style: TextStyle(
                                    fontFamily: widget.fontFamily,
                                    fontSize: 12,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                    color: isSelected
                                        ? Colors.white
                                        : AppTheme.darkColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Main Left-Right Swipeable PageView
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: widget.seasons.length,
                    onPageChanged: _onPageChanged,
                    itemBuilder: (context, index) {
                      final season = widget.seasons[index];
                      return SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 20),
                        child: Column(
                          children: [
                            _buildSeasonOverviewCard(context, season),
                            _buildCategorySummaryCardForSeason(context, season),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
