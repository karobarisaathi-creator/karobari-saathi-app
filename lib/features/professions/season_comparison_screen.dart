// lib/features/professions/season_comparison_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/models/season_report_model.dart';
import 'package:account_app/core/models/transaction_model.dart'
    as transaction_model;
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/season_report_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/utils/formatters.dart';

class SeasonComparisonScreen extends StatefulWidget {
  final Profession seasonA;
  final Profession? seasonB;

  const SeasonComparisonScreen({
    super.key,
    required this.seasonA,
    this.seasonB,
  });

  @override
  State<SeasonComparisonScreen> createState() => _SeasonComparisonScreenState();
}

class _MonthData {
  final DateTime month;
  final double income;
  final double expense;
  const _MonthData(this.month, this.income, this.expense);
}

class _SeasonComparisonScreenState extends State<SeasonComparisonScreen> {
  late Profession _seasonA;
  Profession? _seasonB;
  late SeasonReportData _reportA;
  SeasonReportData? _reportB;
  List<_MonthData> _monthsA = [];
  List<_MonthData> _monthsB = [];

  @override
  void initState() {
    super.initState();
    _seasonA = widget.seasonA;
    _seasonB = widget.seasonB;
    _loadReports();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final db = Provider.of<DatabaseService>(context, listen: false);
    db.addListener(_onDbChange);
  }

  @override
  void dispose() {
    try {
      Provider.of<DatabaseService>(context, listen: false)
          .removeListener(_onDbChange);
    } catch (_) {}
    super.dispose();
  }

  void _onDbChange() {
    if (mounted) _loadReports();
  }

  void _loadReports() {
    final db = Provider.of<DatabaseService>(context, listen: false);
    final masterId = _seasonA.parentId ?? _seasonA.id;
    final allSeasons = db.getSeasons(masterId);
    final allTx = db.getAllTransactions();

    if (_seasonB == null) {
      final others = allSeasons.where((s) => s.id != _seasonA.id).toList();
      if (others.isNotEmpty) {
        others.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _seasonB = others.first;
      }
    }

    _reportA = SeasonReportService.buildReport(
      profession: _seasonA,
      transactions: allTx,
    );
    _monthsA = _buildMonthlyData(_seasonA.id, allTx);

    if (_seasonB != null) {
      _reportB = SeasonReportService.buildReport(
        profession: _seasonB!,
        transactions: allTx,
      );
      _monthsB = _buildMonthlyData(_seasonB!.id, allTx);
    } else {
      _reportB = null;
      _monthsB = [];
    }

    if (mounted) setState(() {});
  }

  List<_MonthData> _buildMonthlyData(
      String seasonId, List<transaction_model.Transaction> allTx) {
    final Map<String, List<double>> monthly = {};
    for (final t in allTx) {
      if (t.professionId != seasonId) continue;
      final key = '${t.date.year}-${t.date.month.toString().padLeft(2, '0')}';
      monthly.putIfAbsent(key, () => [0, 0]);
      if (t.type == 'income' || t.professionSide == 'income') {
        monthly[key]![0] += t.amount;
      } else {
        monthly[key]![1] += t.amount;
      }
    }

    final entries = monthly.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return entries.map((e) {
      final parts = e.key.split('-');
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      return _MonthData(
        DateTime(year, month),
        e.value[0],
        e.value[1],
      );
    }).toList();
  }

  String _formatMoney(double amount) => Formatters.formatCompact(amount);
  String _formatFull(double amount) =>
      Formatters.formatAmountWithCurrency(amount);

  String _seasonTitle(Profession season) {
    if (season.season.isNotEmpty) return season.season;
    if (season.cropType.isNotEmpty) return season.cropType;
    return season.name;
  }

  int _seasonDays(Profession season) {
    final start = season.startDate ?? season.createdAt;
    final end = season.endDate ?? season.updatedAt;
    final days = end.difference(start).inDays;
    return days > 0 ? days : 1;
  }

  @override
  Widget build(BuildContext context) {
    final isUrdu = Provider.of<LanguageService>(context).isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;

    final hasSecondSeason = _seasonB != null && _reportB != null;

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: ScreenAppBar(
        title: isUrdu ? 'سیزن موازنہ' : 'Season Comparison',
        isUrdu: isUrdu,
        actions: [
          if (hasSecondSeason)
            IconButton(
              tooltip: isUrdu ? 'شیئر کریں' : 'Share',
              icon: Icon(PhosphorIcons.shareNetwork(), color: AppTheme.darkColor),
              onPressed: () => _shareReport(isUrdu),
            ),
        ],
      ),
      body: !hasSecondSeason
          ? _buildEmptyState(isUrdu, fontFamily)
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Column(
                children: [
                  // 1. Top Selector Bar
                  _buildSeasonSelectorBar(isUrdu, fontFamily),
                  const SizedBox(height: 10),

                  // 2. Comparison Header Card (A vs B)
                  _buildHeaderComparisonCard(isUrdu, fontFamily),
                  const SizedBox(height: 10),

                  // 3. Financial Performance Comparison Card
                  _buildFinancialComparisonCard(isUrdu, fontFamily),
                  const SizedBox(height: 10),

                  // 4. Per Acre Metrics Comparison (If area > 0)
                  if (_reportA.areaAcres > 0 || _reportB!.areaAcres > 0) ...[
                    _buildPerAcreComparisonCard(isUrdu, fontFamily),
                    const SizedBox(height: 10),
                  ],

                  // 5. Monthly Trend Comparison Card
                  if (_monthsA.isNotEmpty || _monthsB.isNotEmpty) ...[
                    _buildMonthlyTrendComparisonCard(isUrdu, fontFamily),
                    const SizedBox(height: 10),
                  ],

                  // 6. Income Categories Comparison
                  _buildCategoryComparisonCard(
                    title: isUrdu ? 'آمدنی کا زمرہ وار موازنہ' : 'Income Categories Comparison',
                    icon: PhosphorIcons.arrowDownLeft(PhosphorIconsStyle.bold),
                    iconColor: AppTheme.incomeColor,
                    catsA: _reportA.incomeCategories,
                    catsB: _reportB!.incomeCategories,
                    totalA: _reportA.totalIncome,
                    totalB: _reportB!.totalIncome,
                    isIncome: true,
                    isUrdu: isUrdu,
                    fontFamily: fontFamily,
                  ),
                  const SizedBox(height: 10),

                  // 7. Expense Categories Comparison
                  _buildCategoryComparisonCard(
                    title: isUrdu ? 'اخراجات کا زمرہ وار موازنہ' : 'Expense Categories Comparison',
                    icon: PhosphorIcons.arrowUpRight(PhosphorIconsStyle.bold),
                    iconColor: AppTheme.expenseColor,
                    catsA: _reportA.expenseCategories,
                    catsB: _reportB!.expenseCategories,
                    totalA: _reportA.totalExpense,
                    totalB: _reportB!.totalExpense,
                    isIncome: false,
                    isUrdu: isUrdu,
                    fontFamily: fontFamily,
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // EMPTY STATE (اگر صرف ایک ہی سیزن ہو)
  // ═══════════════════════════════════════════════════════════
  Widget _buildEmptyState(bool isUrdu, String? fontFamily) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.themeColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                PhosphorIcons.arrowsLeftRight(PhosphorIconsStyle.bold),
                size: 48,
                color: AppTheme.themeColor,
              ),
            ),
            const SizedBox(height: 16),
            UrduAwareText(
              isUrdu
                  ? 'موازنے کے لیے کم از کم دو سیزن ہونا ضروری ہیں'
                  : 'At least two seasons are required for comparison',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
                fontFamily: fontFamily,
              ),
            ),
            const SizedBox(height: 8),
            UrduAwareText(
              isUrdu
                  ? 'نیا سیزن شروع کریں تاکہ آپ دونوں سیزنز کی مالیاتی کارکردگی کا باہمی موازنہ کر سکیں'
                  : 'Start another season to compare financial performance side-by-side',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontFamily: fontFamily,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // TOP SEASON SELECTOR BAR
  // ═══════════════════════════════════════════════════════════
  Widget _buildSeasonSelectorBar(bool isUrdu, String? fontFamily) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _pickSeason('A', isUrdu, fontFamily),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.themeColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.themeColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: AppTheme.themeColor,
                        shape: BoxShape.circle,
                      ),
                      child: const Text('A',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: UrduAwareText(
                        _seasonTitle(_seasonA),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkColor,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, size: 18, color: AppTheme.themeColor),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(PhosphorIcons.arrowsLeftRight(), size: 18, color: AppTheme.themeColor),
          ),
          Expanded(
            child: InkWell(
              onTap: () => _pickSeason('B', isUrdu, fontFamily),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.purpleColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.purpleColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: AppTheme.purpleColor,
                        shape: BoxShape.circle,
                      ),
                      child: const Text('B',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: UrduAwareText(
                        _seasonB != null ? _seasonTitle(_seasonB!) : '—',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkColor,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, size: 18, color: AppTheme.purpleColor),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickSeason(String slot, bool isUrdu, String? fontFamily) async {
    final db = Provider.of<DatabaseService>(context, listen: false);
    final masterId = _seasonA.parentId ?? _seasonA.id;
    final allSeasons = db.getSeasons(masterId);

    final picked = await showModalBottomSheet<Profession>(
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
                    ? 'سیزن $slot کے لیے سیزن منتخب کریں'
                    : 'Select season for Slot $slot',
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.5,
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: allSeasons.length,
                  itemBuilder: (_, index) {
                    final season = allSeasons[index];
                    final isCurrent = slot == 'A'
                        ? season.id == _seasonA.id
                        : season.id == _seasonB?.id;

                    return ListTile(
                      dense: true,
                      title: UrduAwareText(
                        _seasonTitle(season),
                        style: TextStyle(
                          fontFamily: fontFamily,
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                          color: isCurrent ? AppTheme.themeColor : AppTheme.darkColor,
                        ),
                      ),
                      trailing: isCurrent
                          ? const Icon(Icons.check_circle, color: AppTheme.themeColor, size: 18)
                          : null,
                      onTap: () => Navigator.pop(sheetContext, season),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (picked != null && mounted) {
      setState(() {
        if (slot == 'A') {
          _seasonA = picked;
          if (_seasonB?.id == _seasonA.id) {
            final other = db
                .getSeasons(masterId)
                .firstWhere((s) => s.id != _seasonA.id, orElse: () => _seasonA);
            if (other.id != _seasonA.id) _seasonB = other;
          }
        } else {
          _seasonB = picked;
          if (_seasonA.id == _seasonB?.id) {
            final other = db
                .getSeasons(masterId)
                .firstWhere((s) => s.id != _seasonB!.id, orElse: () => _seasonB!);
            if (other.id != _seasonB!.id) _seasonA = other;
          }
        }
        _loadReports();
      });
    }
  }

  // ═══════════════════════════════════════════════════════════
  // HEADER COMPARISON CARD
  // ═══════════════════════════════════════════════════════════
  Widget _buildHeaderComparisonCard(bool isUrdu, String? fontFamily) {
    final df = DateFormat('dd/MM/yy');
    final startA = df.format(_seasonA.startDate ?? _seasonA.createdAt);
    final endA = df.format(_seasonA.endDate ?? _seasonA.updatedAt);

    final startB = df.format(_seasonB!.startDate ?? _seasonB!.createdAt);
    final endB = df.format(_seasonB!.endDate ?? _seasonB!.updatedAt);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppTheme.themeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('سیزن A',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.themeColor,
                              fontFamily: fontFamily)),
                    ),
                    const SizedBox(height: 6),
                    UrduAwareText(
                      _seasonTitle(_seasonA),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkColor,
                        fontFamily: fontFamily,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    UrduAwareText(
                      '$startA - $endA (${_seasonDays(_seasonA)} ${isUrdu ? "دن" : "days"})',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: AppTheme.textSecondary,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(
                  color: Color(0xFFF1F5F9),
                  shape: BoxShape.circle,
                ),
                child: Text('VS',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.textSecondary)),
              ),
              Expanded(
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppTheme.purpleColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('سیزن B',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.purpleColor,
                              fontFamily: fontFamily)),
                    ),
                    const SizedBox(height: 6),
                    UrduAwareText(
                      _seasonTitle(_seasonB!),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkColor,
                        fontFamily: fontFamily,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    UrduAwareText(
                      '$startB - $endB (${_seasonDays(_seasonB!)} ${isUrdu ? "دن" : "days"})',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: AppTheme.textSecondary,
                        fontFamily: fontFamily,
                      ),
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

  // ═══════════════════════════════════════════════════════════
  // FINANCIAL COMPARISON CARD (Income, Expense, Net Profit, Margin)
  // ═══════════════════════════════════════════════════════════
  Widget _buildFinancialComparisonCard(bool isUrdu, String? fontFamily) {
    final incDiff = _reportA.totalIncome - _reportB!.totalIncome;
    final expDiff = _reportA.totalExpense - _reportB!.totalExpense;
    final netDiff = _reportA.netProfit - _reportB!.netProfit;

    return Container(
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
              Icon(PhosphorIcons.chartLineUp(PhosphorIconsStyle.bold),
                  size: 16, color: AppTheme.themeColor),
              const SizedBox(width: 8),
              UrduAwareText(
                isUrdu ? 'مالیاتی موازنہ خلاصہ' : 'Financial Summary Comparison',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                flex: 4,
                child: UrduAwareText(
                  isUrdu ? 'تفصیل' : 'Metric',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textSecondary,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  'سیزن A',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.themeColor,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  'سیزن B',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.purpleColor,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  isUrdu ? 'فرق' : 'Diff',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textSecondary,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 16),

          _buildCompareMetricRow(
            isUrdu ? 'کل آمدنی' : 'Income',
            _reportA.totalIncome,
            _reportB!.totalIncome,
            incDiff,
            AppTheme.incomeColor,
            fontFamily,
            isIncome: true,
          ),
          const SizedBox(height: 8),

          _buildCompareMetricRow(
            isUrdu ? 'کل خرچ' : 'Expense',
            _reportA.totalExpense,
            _reportB!.totalExpense,
            expDiff,
            AppTheme.expenseColor,
            fontFamily,
            isIncome: false,
          ),
          const SizedBox(height: 8),

          _buildCompareMetricRow(
            isUrdu ? 'منافع / نقصان' : 'Net Profit',
            _reportA.netProfit,
            _reportB!.netProfit,
            netDiff,
            _reportA.netProfit >= 0 ? AppTheme.incomeColor : AppTheme.expenseColor,
            fontFamily,
            isIncome: true,
            isBold: true,
          ),
        ],
      ),
    );
  }

  Widget _buildCompareMetricRow(
    String label,
    double valA,
    double valB,
    double diff,
    Color color,
    String? fontFamily, {
    bool isIncome = true,
    bool isBold = false,
  }) {
    final isDiffPositive = isIncome ? diff >= 0 : diff <= 0;
    final diffColor = isDiffPositive ? AppTheme.incomeColor : AppTheme.expenseColor;
    final diffPrefix = diff >= 0 ? '+' : '';

    return Row(
      children: [
        Expanded(
          flex: 4,
          child: UrduAwareText(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: AppTheme.darkColor,
              fontFamily: fontFamily,
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: UrduAwareText(
            _formatMoney(valA),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: UrduAwareText(
            _formatMoney(valB),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: UrduAwareText(
            '$diffPrefix${_formatMoney(diff)}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: diffColor,
            ),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // PER ACRE METRICS COMPARISON
  // ═══════════════════════════════════════════════════════════
  Widget _buildPerAcreComparisonCard(bool isUrdu, String? fontFamily) {
    return Container(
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
              Icon(PhosphorIcons.plant(PhosphorIconsStyle.bold),
                  size: 16, color: const Color(0xFF1D4ED8)),
              const SizedBox(width: 8),
              UrduAwareText(
                isUrdu ? 'فی ایکڑ کارکردگی کا موازنہ' : 'Per Acre Metrics Comparison',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildCompareMetricRow(
            isUrdu ? 'رقبہ (ایکڑ)' : 'Area (Acres)',
            _reportA.areaAcres,
            _reportB!.areaAcres,
            _reportA.areaAcres - _reportB!.areaAcres,
            AppTheme.darkColor,
            fontFamily,
          ),
          const SizedBox(height: 6),
          _buildCompareMetricRow(
            isUrdu ? 'آمدنی فی ایکڑ' : 'Income / Acre',
            _reportA.areaAcres > 0 ? _reportA.totalIncome / _reportA.areaAcres : 0,
            _reportB!.areaAcres > 0 ? _reportB!.totalIncome / _reportB!.areaAcres : 0,
            (_reportA.areaAcres > 0 ? _reportA.totalIncome / _reportA.areaAcres : 0) -
                (_reportB!.areaAcres > 0 ? _reportB!.totalIncome / _reportB!.areaAcres : 0),
            AppTheme.incomeColor,
            fontFamily,
            isIncome: true,
          ),
          const SizedBox(height: 6),
          _buildCompareMetricRow(
            isUrdu ? 'خرچ فی ایکڑ' : 'Cost / Acre',
            _reportA.costPerAcre,
            _reportB!.costPerAcre,
            _reportA.costPerAcre - _reportB!.costPerAcre,
            AppTheme.expenseColor,
            fontFamily,
            isIncome: false,
          ),
          const SizedBox(height: 6),
          _buildCompareMetricRow(
            isUrdu ? 'بچت فی ایکڑ' : 'Profit / Acre',
            _reportA.profitPerAcre,
            _reportB!.profitPerAcre,
            _reportA.profitPerAcre - _reportB!.profitPerAcre,
            AppTheme.incomeColor,
            fontFamily,
            isIncome: true,
            isBold: true,
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // MONTHLY TREND COMPARISON CARD
  // ═══════════════════════════════════════════════════════════
  Widget _buildMonthlyTrendComparisonCard(bool isUrdu, String? fontFamily) {
    return Container(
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
              Icon(PhosphorIcons.calendar(PhosphorIconsStyle.bold),
                  size: 16, color: AppTheme.themeColor),
              const SizedBox(width: 8),
              UrduAwareText(
                isUrdu ? 'ماہانہ رجحان کا موازنہ' : 'Monthly Trend Comparison',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildMonthlyTrendContent(isUrdu, fontFamily),
        ],
      ),
    );
  }

  Widget _buildMonthlyTrendContent(bool isUrdu, String? fontFamily) {
    final Map<String, MapEntry<double, double>> monthMapA = {};
    for (final m in _monthsA) {
      final key = '${m.month.month}/${m.month.year.toString().substring(2)}';
      monthMapA[key] = MapEntry(m.income, m.expense);
    }

    final Map<String, MapEntry<double, double>> monthMapB = {};
    for (final m in _monthsB) {
      final key = '${m.month.month}/${m.month.year.toString().substring(2)}';
      monthMapB[key] = MapEntry(m.income, m.expense);
    }

    final allMonthKeys = {...monthMapA.keys, ...monthMapB.keys}.toList();

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              flex: 3,
              child: UrduAwareText(
                isUrdu ? 'مہینہ' : 'Month',
                style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textSecondary,
                    fontFamily: fontFamily),
              ),
            ),
            Expanded(
              flex: 4,
              child: Text('سیزن A (آمدنی/خرچ)',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.themeColor,
                      fontFamily: fontFamily)),
            ),
            Expanded(
              flex: 4,
              child: Text('سیزن B (آمدنی/خرچ)',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.purpleColor,
                      fontFamily: fontFamily)),
            ),
          ],
        ),
        const Divider(height: 12),
        ...allMonthKeys.map((mKey) {
          final dataA = monthMapA[mKey];
          final dataB = monthMapB[mKey];

          final incA = dataA?.key ?? 0;
          final expA = dataA?.value ?? 0;

          final incB = dataB?.key ?? 0;
          final expB = dataB?.value ?? 0;

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(mKey,
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor)),
                ),
                Expanded(
                  flex: 4,
                  child: Text(
                    '${_formatMoney(incA)} / ${_formatMoney(expA)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Text(
                    '${_formatMoney(incB)} / ${_formatMoney(expB)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // CATEGORY COMPARISON CARD
  // ═══════════════════════════════════════════════════════════
  Widget _buildCategoryComparisonCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required List<CategoryBreakdown> catsA,
    required List<CategoryBreakdown> catsB,
    required double totalA,
    required double totalB,
    required bool isIncome,
    required bool isUrdu,
    String? fontFamily,
  }) {
    final allNames = <String>{};
    for (final c in catsA) {
      allNames.add(c.name);
    }
    for (final c in catsB) {
      allNames.add(c.name);
    }

    final rows = allNames.map((name) {
      final itemA = catsA.firstWhere(
        (c) => c.name == name,
        orElse: () => CategoryBreakdown(name: name, amount: 0, isIncome: isIncome),
      );
      final itemB = catsB.firstWhere(
        (c) => c.name == name,
        orElse: () => CategoryBreakdown(name: name, amount: 0, isIncome: isIncome),
      );
      return MapEntry(itemA, itemB);
    }).toList()
      ..sort((a, b) => b.key.amount.compareTo(a.key.amount));

    return Container(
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
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 8),
              UrduAwareText(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 4,
                child: UrduAwareText(
                  isUrdu ? 'زمرہ' : 'Category',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textSecondary,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text('سیزن A',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.themeColor,
                        fontFamily: fontFamily)),
              ),
              Expanded(
                flex: 3,
                child: Text('سیزن B',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.purpleColor,
                        fontFamily: fontFamily)),
              ),
              Expanded(
                flex: 3,
                child: Text(isUrdu ? 'فرق' : 'Diff',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textSecondary,
                        fontFamily: fontFamily)),
              ),
            ],
          ),
          const Divider(height: 14),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: UrduAwareText(
                  isUrdu ? 'کوئی زمرہ موجود نہیں' : 'No categories found',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            )
          else
            ...rows.map((row) {
              final diff = row.key.amount - row.value.amount;
              final isPositive = isIncome ? diff >= 0 : diff <= 0;
              final diffColor = isPositive ? AppTheme.incomeColor : AppTheme.expenseColor;
              final diffPrefix = diff >= 0 ? '+' : '';

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: UrduAwareText(
                        row.key.name,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor,
                          fontFamily: fontFamily,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: UrduAwareText(
                        _formatMoney(row.key.amount),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: UrduAwareText(
                        _formatMoney(row.value.amount),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: UrduAwareText(
                        '$diffPrefix${_formatMoney(diff)}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: diffColor,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          const Divider(height: 16),
          Row(
            children: [
              Expanded(
                flex: 4,
                child: UrduAwareText(
                  isUrdu ? 'کل (Total)' : 'Total',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: UrduAwareText(
                  _formatMoney(totalA),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                ),
              ),
              Expanded(
                flex: 3,
                child: UrduAwareText(
                  _formatMoney(totalB),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                ),
              ),
              Expanded(
                flex: 3,
                child: UrduAwareText(
                  '${totalA - totalB >= 0 ? "+" : ""}${_formatMoney(totalA - totalB)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: (isIncome ? totalA - totalB >= 0 : totalA - totalB <= 0)
                        ? AppTheme.incomeColor
                        : AppTheme.expenseColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // SHARE REPORT
  // ═══════════════════════════════════════════════════════════
  Future<void> _shareReport(bool isUrdu) async {
    final buffer = StringBuffer();
    buffer.writeln(isUrdu ? '📊 سیزن موازنہ رپورٹ' : '📊 Season Comparison Report');
    buffer.writeln('━━━━━━━━━━━━━━━━━━━━');

    buffer.writeln('${isUrdu ? "سیزن A" : "Season A"}: ${_seasonTitle(_seasonA)}');
    buffer.writeln('  ${isUrdu ? "آمدنی" : "Income"}: ${_formatFull(_reportA.totalIncome)}');
    buffer.writeln('  ${isUrdu ? "خرچ" : "Expense"}: ${_formatFull(_reportA.totalExpense)}');
    buffer.writeln('  ${isUrdu ? "منافع" : "Profit"}: ${_formatFull(_reportA.netProfit)}');

    if (_seasonB != null && _reportB != null) {
      buffer.writeln('━━━━━━━━━━━━━━━━━━━━');
      buffer.writeln('${isUrdu ? "سیزن B" : "Season B"}: ${_seasonTitle(_seasonB!)}');
      buffer.writeln('  ${isUrdu ? "آمدنی" : "Income"}: ${_formatFull(_reportB!.totalIncome)}');
      buffer.writeln('  ${isUrdu ? "خرچ" : "Expense"}: ${_formatFull(_reportB!.totalExpense)}');
      buffer.writeln('  ${isUrdu ? "منافع" : "Profit"}: ${_formatFull(_reportB!.netProfit)}');
      buffer.writeln('━━━━━━━━━━━━━━━━━━━━');
      buffer.writeln(isUrdu ? '📈 باہمی فرق:' : '📈 Side-by-Side Difference:');
      buffer.writeln(
          '  ${isUrdu ? "آمدنی" : "Income"}: ${_formatFull(_reportA.totalIncome - _reportB!.totalIncome)}');
      buffer.writeln(
          '  ${isUrdu ? "خرچ" : "Expense"}: ${_formatFull(_reportA.totalExpense - _reportB!.totalExpense)}');
      buffer.writeln(
          '  ${isUrdu ? "منافع" : "Profit"}: ${_formatFull(_reportA.netProfit - _reportB!.netProfit)}');
    }

    try {
      await Clipboard.setData(ClipboardData(text: buffer.toString()));
      if (mounted) {
        AppToast.success(
          context,
          isUrdu
              ? 'موازنہ رپورٹ کاپی ہو گئی'
              : 'Comparison report copied to clipboard',
        );
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(
          context,
          isUrdu ? 'کاپی نہیں ہو سکی' : 'Could not copy',
        );
      }
    }
  }
}
