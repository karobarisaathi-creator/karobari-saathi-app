// lib/features/professions/season_comparison_screen.dart

import 'dart:io';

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
  double get net => income - expense;
}

class _SeasonComparisonScreenState extends State<SeasonComparisonScreen> {
  late Profession _seasonA;
  Profession? _seasonB;
  late SeasonReportData _reportA;
  SeasonReportData? _reportB;
  List<_MonthData> _monthsA = [];
  List<_MonthData> _monthsB = [];
  bool _hasTwo = false;

  // نئے / پرانے کا تعین (نئی پہلے)
  Profession get _newSeason => _hasTwo ? _seasonA : _seasonA;
  Profession? get _oldSeason => _hasTwo ? _seasonB : null;
  SeasonReportData get _newReport => _reportA;
  SeasonReportData? get _oldReport => _reportB;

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
    // DatabaseService میں تبدیلی پر ریفریش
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

  // ═══════════════════════════════════════════════════════════
  // REPORTS BUILD (cached)
  // ═══════════════════════════════════════════════════════════
  void _loadReports() {
    final db = Provider.of<DatabaseService>(context, listen: false);
    final allTx = db.getAllTransactions();

    // اگر دو سیزن ہیں تو نیا/پرانہ الگ کریں (تاریخ کے مطابق)
    if (_seasonB != null && _seasonB!.id != _seasonA.id) {
      _hasTwo = true;
      final startA =
          _seasonA.startDate ?? _seasonA.createdAt;
      final startB =
          _seasonB!.startDate ?? _seasonB!.createdAt;
      if (startA.isAfter(startB)) {
        // A نیا ہے
        _reportA = SeasonReportService.buildReport(
          profession: _seasonA,
          transactions: allTx,
        );
        _reportB = SeasonReportService.buildReport(
          profession: _seasonB!,
          transactions: allTx,
        );
      } else {
        // B نیا ہے → swap
        final temp = _seasonA;
        _seasonA = _seasonB!;
        _seasonB = temp;
        _reportA = SeasonReportService.buildReport(
          profession: _seasonA,
          transactions: allTx,
        );
        _reportB = SeasonReportService.buildReport(
          profession: _seasonB!,
          transactions: allTx,
        );
      }
      _monthsA = _buildMonthlyData(_seasonA.id, allTx);
      _monthsB = _buildMonthlyData(_seasonB!.id, allTx);
    } else {
      _hasTwo = false;
      _seasonB = null;
      _reportA = SeasonReportService.buildReport(
        profession: _seasonA,
        transactions: allTx,
      );
      _reportB = null;
      _monthsA = _buildMonthlyData(_seasonA.id, allTx);
      _monthsB = [];
    }

    if (mounted) setState(() {});
  }

  List<_MonthData> _buildMonthlyData(
      String seasonId, List<transaction_model.Transaction> allTx) {
    final Map<String, List<double>> monthly = {};
    for (final t in allTx) {
      if (t.professionId != seasonId) continue;
      final key =
          '${t.date.year}-${t.date.month.toString().padLeft(2, '0')}';
      monthly.putIfAbsent(key, () => [0, 0]);
      if (t.type == 'income') {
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

  // ═══════════════════════════════════════════════════════════
  // Helpers
  // ═══════════════════════════════════════════════════════════
  String _formatMoney(double amount) => Formatters.formatCompact(amount);
  String _formatFull(double amount) =>
      Formatters.formatAmountWithCurrency(amount);

  String _formatQty(double qty) {
    if (qty == qty.roundToDouble()) return qty.toStringAsFixed(0);
    return qty.toStringAsFixed(1);
  }

  String _formatDuration(Profession s) {
    final start = s.startDate ?? s.createdAt;
    final end = s.endDate ?? s.updatedAt;
    final days = end.difference(start).inDays;
    if (days <= 0) return '0';
    return '$days';
  }

  // ═══════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final isUrdu = Provider.of<LanguageService>(context).isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;

    final hasTwo = _hasTwo;
    final canComparePerAcre = hasTwo
        ? _reportA.areaAcres > 0 && _reportB!.areaAcres > 0
        : _reportA.areaAcres > 0;

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: ScreenAppBar(
        title: isUrdu ? 'سیزن رپورٹ اور موازنہ' : 'Season Report & Compare',
        isUrdu: isUrdu,
        actions: [
          IconButton(
            tooltip: isUrdu ? 'شیئر کریں' : 'Share',
            icon: Icon(PhosphorIcons.shareNetwork(),
                color: AppTheme.darkColor),
            onPressed: () => _shareReport(isUrdu),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Column(
          children: [
            // ═══ Compare Picker (new) ═══
            _buildComparePicker(isUrdu, fontFamily),
            const SizedBox(height: 8),

            // ═══ Header ═══
            if (!hasTwo)
              _buildSingleHeader(_seasonA, _reportA, isUrdu, fontFamily)
            else
              _buildCompareHeader(
                  _seasonA, _seasonB!, isUrdu, fontFamily),
            const SizedBox(height: 8),

            // ═══ Duration Card (new — start/end/days) ═══
            if (!hasTwo)
              _buildDurationCard(_seasonA, isUrdu, fontFamily)
            else
              _buildCompareDurationCard(
                  _seasonA, _seasonB!, isUrdu, fontFamily),
            const SizedBox(height: 8),

            // ═══ Hero Summary ═══
            if (!hasTwo)
              _buildHeroSummary(_reportA, isUrdu, fontFamily)
            else
              _buildCompareHeroSummary(
                  _reportA, _reportB!, isUrdu, fontFamily),
            const SizedBox(height: 8),

            // ═══ Images & Notes (new) ═══
            if (_seasonA.imagePaths.isNotEmpty ||
                _seasonA.notes.trim().isNotEmpty)
              _buildMediaAndNotesCard(
                  _seasonA, isUrdu, fontFamily),
            if (hasTwo &&
                (_seasonB!.imagePaths.isNotEmpty ||
                    _seasonB!.notes.trim().isNotEmpty))
              _buildMediaAndNotesCard(
                  _seasonB!, isUrdu, fontFamily),
            if (hasTwo &&
                (_seasonA.imagePaths.isNotEmpty ||
                    _seasonA.notes.trim().isNotEmpty ||
                    _seasonB!.imagePaths.isNotEmpty ||
                    _seasonB!.notes.trim().isNotEmpty))
              const SizedBox(height: 8),

            // ═══ Per Acre Metrics ═══
            if (canComparePerAcre) ...[
              if (!hasTwo)
                _buildPerAcreCard(_reportA, isUrdu, fontFamily)
              else
                _buildComparePerAcreCard(
                    _reportA, _reportB!, isUrdu, fontFamily),
              const SizedBox(height: 8),
            ],

            // ═══ Target Progress (single only) ═══
            if (!hasTwo &&
                (_reportA.targetProduction > 0 ||
                    _reportA.benchmarkCostPerUnit > 0)) ...[
              _buildTargetCard(_reportA, isUrdu, fontFamily),
              const SizedBox(height: 8),
            ],

            // ═══ Monthly Trend (new) ═══
            if (!hasTwo && _monthsA.isNotEmpty) ...[
              _buildMonthlyTrendCard(
                  _monthsA, null, false, isUrdu, fontFamily),
              const SizedBox(height: 8),
            ],
            if (hasTwo &&
                (_monthsA.isNotEmpty || _monthsB.isNotEmpty)) ...[
              _buildMonthlyTrendCard(
                  _monthsA, _monthsB, true, isUrdu, fontFamily),
              const SizedBox(height: 8),
            ],

            // ═══ Income Categories ═══
            if (!hasTwo)
              _buildCategoryCard(
                title: isUrdu ? 'آمدن کی تفصیل' : 'Income Breakdown',
                icon: PhosphorIcons.arrowDownLeft(PhosphorIconsStyle.bold),
                iconColor: AppTheme.incomeColor,
                iconBg: AppTheme.incomeColor.withValues(alpha: 0.10),
                badge: _formatMoney(_reportA.totalIncome),
                categories: _reportA.incomeCategories,
                total: _reportA.totalIncome,
                isIncome: true,
                isUrdu: isUrdu,
                fontFamily: fontFamily,
              )
            else
              _buildCompareCategoryCard(
                title: isUrdu ? 'آمدن کی زمرہ وار موازنہ' : 'Income Categories',
                icon: PhosphorIcons.arrowDownLeft(PhosphorIconsStyle.bold),
                iconColor: AppTheme.incomeColor,
                iconBg: AppTheme.incomeColor.withValues(alpha: 0.10),
                newCategories: _reportA.incomeCategories,
                oldCategories: _reportB!.incomeCategories,
                newTotal: _reportA.totalIncome,
                oldTotal: _reportB!.totalIncome,
                isIncome: true,
                isUrdu: isUrdu,
                fontFamily: fontFamily,
              ),
            const SizedBox(height: 8),

            // ═══ Expense Categories ═══
            if (!hasTwo)
              _buildCategoryCard(
                title: isUrdu ? 'اخراجات کی تفصیل' : 'Expense Breakdown',
                icon: PhosphorIcons.arrowUpRight(PhosphorIconsStyle.bold),
                iconColor: AppTheme.expenseColor,
                iconBg: AppTheme.expenseColor.withValues(alpha: 0.10),
                badge: _formatMoney(_reportA.totalExpense),
                categories: _reportA.expenseCategories,
                total: _reportA.totalExpense,
                isIncome: false,
                isUrdu: isUrdu,
                fontFamily: fontFamily,
              )
            else
              _buildCompareCategoryCard(
                title: isUrdu
                    ? 'اخراجات کی زمرہ وار موازنہ'
                    : 'Expense Categories',
                icon: PhosphorIcons.arrowUpRight(PhosphorIconsStyle.bold),
                iconColor: AppTheme.expenseColor,
                iconBg: AppTheme.expenseColor.withValues(alpha: 0.10),
                newCategories: _reportA.expenseCategories,
                oldCategories: _reportB!.expenseCategories,
                newTotal: _reportA.totalExpense,
                oldTotal: _reportB!.totalExpense,
                isIncome: false,
                isUrdu: isUrdu,
                fontFamily: fontFamily,
              ),
            const SizedBox(height: 8),

            // ═══ Budget Alerts (single only) ═══
            if (!hasTwo && _reportA.budgetOverruns.isNotEmpty) ...[
              _buildBudgetAlertCard(
                _reportA.budgetOverruns,
                isUrdu,
                fontFamily,
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // COMPARE PICKER (new)
  // ═══════════════════════════════════════════════════════════
  Widget _buildComparePicker(bool isUrdu, String? fontFamily) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.themeColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: AppTheme.themeColor.withValues(alpha: 0.2), width: 1),
      ),
      child: Row(
        children: [
          Icon(PhosphorIcons.swap(),
              size: 18, color: AppTheme.themeColor),
          const SizedBox(width: 8),
          Expanded(
            child: UrduAwareText(
              _hasTwo
                  ? (isUrdu ? 'دو سیزن موازنہ' : 'Comparing two seasons')
                  : (isUrdu ? 'موازنہ کے لیے دوسرا سیزن چنیں' : 'Pick a second season to compare'),
              style: TextStyle(
                fontFamily: fontFamily,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.darkColor,
              ),
            ),
          ),
          if (!_hasTwo)
            TextButton.icon(
              onPressed: () => _pickCompareSeason(isUrdu, fontFamily),
              icon: const Icon(Icons.add, size: 14),
              label: UrduAwareText(
                isUrdu ? 'موازنہ' : 'Compare',
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.themeColor,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            )
          else
            IconButton(
              onPressed: () {
                setState(() {
                  _seasonB = null;
                  _loadReports();
                });
              },
              icon: Icon(Icons.close,
                  size: 18, color: AppTheme.expenseColor),
              tooltip: isUrdu ? 'موازنہ ہٹائیں' : 'Remove comparison',
            ),
        ],
      ),
    );
  }

  Future<void> _pickCompareSeason(
      bool isUrdu, String? fontFamily) async {
    final db = Provider.of<DatabaseService>(context, listen: false);
    final allSeasons =
    db.getSeasons(_seasonA.parentId ?? _seasonA.id);
    final others =
    allSeasons.where((s) => s.id != _seasonA.id).toList();

    if (others.isEmpty) {
      AppToast.warning(
        context,
        isUrdu
            ? 'موازنے کے لیے کوئی دوسرا سیزن نہیں'
            : 'No other seasons to compare',
      );
      return;
    }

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
                isUrdu ? 'دوسرا سیزن منتخب کریں' : 'Pick a second season',
                style: TextStyle(
                    fontFamily: fontFamily,
                    fontWeight: FontWeight.bold,
                    fontSize: 15),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.5,
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: others.length,
                  itemBuilder: (context, index) {
                    final s = others[index];
                    final df = DateFormat('dd/MM/yy');
                    return ListTile(
                      leading: Icon(PhosphorIcons.plant(),
                          color: AppTheme.themeColor),
                      title: UrduAwareText(
                        s.season.isNotEmpty
                            ? s.season
                            : (s.cropType.isNotEmpty
                            ? s.cropType
                            : s.name),
                        style: TextStyle(
                            fontFamily: fontFamily,
                            fontWeight: FontWeight.bold,
                            fontSize: 13),
                      ),
                      subtitle: UrduAwareText(
                        '${df.format(s.startDate ?? s.createdAt)} - ${df.format(s.endDate ?? s.updatedAt)}',
                        style: TextStyle(
                            fontFamily: fontFamily,
                            fontSize: 11,
                            color: AppTheme.textSecondary),
                      ),
                      trailing: s.isActive == true
                          ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.themeColor
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: UrduAwareText(
                          isUrdu ? 'جاری' : 'Active',
                          style: TextStyle(
                              fontFamily: fontFamily,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.themeColor),
                        ),
                      )
                          : null,
                      onTap: () => Navigator.pop(sheetContext, s),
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
        _seasonB = picked;
        _loadReports();
      });
    }
  }

  // ═══════════════════════════════════════════════════════════
  // SECTION CARD (unchanged design)
  // ═══════════════════════════════════════════════════════════
  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    Widget? badge,
    required List<Widget> children,
    String? fontFamily,
  }) {
    return Container(
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.backgroundColor, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: const BoxDecoration(
              color: Color(0xFFF5F7FA),
              border: Border(bottom: BorderSide(color: Color(0xFFEEF1F5))),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 15, color: iconColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: UrduAwareText(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.darkColor,
                        fontFamily: fontFamily,
                        letterSpacing: -0.2,
                        height: 1.3,
                      ),
                    ),
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 6),
                  badge,
                ],
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: UrduAwareText(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // SINGLE HEADER (improved — includes images + duration)
  // ═══════════════════════════════════════════════════════════
  Widget _buildSingleHeader(
      Profession season,
      SeasonReportData report,
      bool isUrdu,
      String? fontFamily,
      ) {
    final crop = season.cropType.isNotEmpty
        ? '${isUrdu ? 'فصل' : 'Crop'}: ${season.cropType}'
        : '';
    final health = report.healthLabel;
    final df = DateFormat('dd/MM/yyyy');
    final start = season.startDate ?? season.createdAt;
    final end = season.endDate ?? season.updatedAt;

    return Container(
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.themeColor, AppTheme.incomeColor],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.themeColor.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: UrduAwareText(
                  season.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    fontFamily: fontFamily,
                    letterSpacing: -0.3,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      health == 'excellent' || health == 'good'
                          ? PhosphorIcons.checkCircle(PhosphorIconsStyle.fill)
                          : PhosphorIcons.warning(PhosphorIconsStyle.fill),
                      size: 11,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    UrduAwareText(
                      _healthLabel(health, isUrdu),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        fontFamily: fontFamily,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              if (crop.isNotEmpty)
                _headerChip(
                  icon: PhosphorIcons.plant(),
                  label: crop,
                  fontFamily: fontFamily,
                  light: true,
                ),
              if (report.areaAcres > 0)
                _headerChip(
                  icon: PhosphorIcons.ruler(),
                  label:
                  '${_formatQty(report.areaAcres)} ${isUrdu ? "ایکڑ" : "acres"}',
                  fontFamily: fontFamily,
                  light: true,
                ),
              if (report.productionMun > 0)
                _headerChip(
                  icon: PhosphorIcons.package(),
                  label:
                  '${_formatQty(report.productionMun)} ${isUrdu ? "من" : "mun"}',
                  fontFamily: fontFamily,
                  light: true,
                ),
              _headerChip(
                icon: PhosphorIcons.calendar(),
                label: '${df.format(start)} → ${df.format(end)}',
                fontFamily: null,
                light: true,
              ),
              if (season.imagePaths.isNotEmpty)
                _headerChip(
                  icon: PhosphorIcons.images(),
                  label: '${season.imagePaths.length} ${isUrdu ? "تصاویر" : "photos"}',
                  fontFamily: fontFamily,
                  light: true,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerChip({
    required IconData icon,
    required String label,
    String? fontFamily,
    bool light = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon,
            size: 12,
            color: light ? Colors.white70 : AppTheme.textSecondary),
        const SizedBox(width: 4),
        Flexible(
          child: UrduAwareText(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: light ? Colors.white : AppTheme.textSecondary,
              fontFamily: fontFamily,
            ),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // COMPARE HEADER (unchanged)
  // ═══════════════════════════════════════════════════════════
  Widget _buildCompareHeader(
      Profession newSeason,
      Profession oldSeason,
      bool isUrdu,
      String? fontFamily,
      ) {
    return Container(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.backgroundColor, width: 1.5),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: _seasonPill(
                  newSeason.season.isNotEmpty
                      ? newSeason.season
                      : newSeason.name,
                  AppTheme.themeColor,
                  fontFamily,
                  'A',
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: UrduAwareText(
                  isUrdu ? 'بمقابلہ' : 'VS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.textSecondary,
                    fontFamily: fontFamily,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Flexible(
                child: _seasonPill(
                  oldSeason.season.isNotEmpty
                      ? oldSeason.season
                      : oldSeason.name,
                  const Color(0xFFD97706),
                  fontFamily,
                  'B',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _seasonPill(
      String label,
      Color color,
      String? fontFamily,
      String tag,
      ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.30), width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Text(
              tag,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w900,
                fontFamily: null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: UrduAwareText(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: color,
                fontFamily: fontFamily,
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // DURATION CARD (new)
  // ═══════════════════════════════════════════════════════════
  Widget _buildDurationCard(
      Profession season,
      bool isUrdu,
      String? fontFamily,
      ) {
    final df = DateFormat('dd/MM/yyyy');
    final start = season.startDate ?? season.createdAt;
    final end = season.endDate ?? season.updatedAt;
    final days = end.difference(start).inDays;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.backgroundColor, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(PhosphorIcons.calendarBlank(),
                  size: 16, color: AppTheme.themeColor),
              const SizedBox(width: 6),
              UrduAwareText(
                isUrdu ? 'مدت' : 'Duration',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildDurationMetric(
                isUrdu ? 'شروع' : 'Start',
                df.format(start),
                fontFamily,
              ),
              _buildDurationMetric(
                isUrdu ? 'اختتام' : 'End',
                df.format(end),
                fontFamily,
              ),
              _buildDurationMetric(
                isUrdu ? 'کل دن' : 'Total days',
                '$days',
                fontFamily,
                highlight: true,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDurationMetric(
      String label,
      String value,
      String? fontFamily, {
        bool highlight = false,
      }) {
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
        ),
        const SizedBox(height: 2),
        UrduAwareText(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: highlight ? AppTheme.themeColor : AppTheme.darkColor,
            fontFamily: highlight ? fontFamily : null,
          ),
        ),
      ],
    );
  }

  Widget _buildCompareDurationCard(
      Profession seasonA,
      Profession seasonB,
      bool isUrdu,
      String? fontFamily,
      ) {
    final df = DateFormat('dd/MM/yyyy');
    final startA = seasonA.startDate ?? seasonA.createdAt;
    final endA = seasonA.endDate ?? seasonA.updatedAt;
    final daysA = endA.difference(startA).inDays;

    final startB = seasonB.startDate ?? seasonB.createdAt;
    final endB = seasonB.endDate ?? seasonB.updatedAt;
    final daysB = endB.difference(startB).inDays;

    return _sectionCard(
      title: isUrdu ? 'مدت کا موازنہ' : 'Duration Comparison',
      icon: PhosphorIcons.calendarBlank(),
      iconColor: AppTheme.themeColor,
      iconBg: AppTheme.themeColor.withValues(alpha: 0.10),
      fontFamily: fontFamily,
      children: [
        _compareHeaderRow(isUrdu),
        _compareRow(
          isUrdu ? 'کل دن' : 'Total days',
          daysA.toDouble(),
          daysB.toDouble(),
          fontFamily,
        ),
        _compareRow(
          isUrdu ? 'رقبہ (ایکڑ)' : 'Area (acres)',
          _reportA.areaAcres,
          _reportB!.areaAcres,
          fontFamily,
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // MEDIA & NOTES CARD (new)
  // ═══════════════════════════════════════════════════════════
  Widget _buildMediaAndNotesCard(
      Profession season,
      bool isUrdu,
      String? fontFamily,
      ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.backgroundColor, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(PhosphorIcons.image(),
                  size: 16, color: AppTheme.themeColor),
              const SizedBox(width: 6),
              Expanded(
                child: UrduAwareText(
                  season.season.isNotEmpty
                      ? season.season
                      : season.name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                    fontFamily: fontFamily,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (season.imagePaths.isNotEmpty)
                _badge(
                  '${season.imagePaths.length}',
                  AppTheme.themeColor,
                ),
            ],
          ),
          if (season.imagePaths.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 70,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: season.imagePaths.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(season.imagePaths[index]),
                      width: 70,
                      height: 70,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 70,
                        height: 70,
                        color: Colors.grey[200],
                        child: Icon(PhosphorIcons.imageBroken(),
                            size: 20, color: Colors.grey),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          if (season.notes.trim().isNotEmpty) ...[
            if (season.imagePaths.isNotEmpty) const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(PhosphorIcons.note(),
                      size: 14, color: AppTheme.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: UrduAwareText(
                      season.notes,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.darkColor,
                        fontFamily: fontFamily,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // HERO SUMMARY
  // ═══════════════════════════════════════════════════════════
  Widget _buildHeroSummary(
      SeasonReportData report,
      bool isUrdu,
      String? fontFamily,
      ) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _heroCard(
                label: isUrdu ? 'کل آمدن' : 'Total Income',
                value: _formatFull(report.totalIncome),
                icon: PhosphorIcons.arrowDownLeft(PhosphorIconsStyle.bold),
                iconColor: AppTheme.incomeColor,
                iconBg: AppTheme.incomeColor.withValues(alpha: 0.10),
                fontFamily: fontFamily,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _heroCard(
                label: isUrdu ? 'کل خرچ' : 'Total Expense',
                value: _formatFull(report.totalExpense),
                icon: PhosphorIcons.arrowUpRight(PhosphorIconsStyle.bold),
                iconColor: AppTheme.expenseColor,
                iconBg: AppTheme.expenseColor.withValues(alpha: 0.10),
                fontFamily: fontFamily,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _heroCard(
          label: isUrdu ? 'خالص منافع' : 'Net Profit',
          value: _formatFull(report.netProfit),
          icon: PhosphorIcons.money(),
          iconColor: AppTheme.incomeColor,
          iconBg: AppTheme.incomeColor.withValues(alpha: 0.10),
          fullWidth: true,
          fontFamily: fontFamily,
        ),
        const SizedBox(height: 8),
        _heroCard(
          label: isUrdu ? 'منافع کی شرح' : 'Profit Margin',
          value: '${report.profitMargin.toStringAsFixed(1)}%',
          icon: PhosphorIcons.chartLine(),
          iconColor: AppTheme.themeColor,
          iconBg: AppTheme.themeColor.withValues(alpha: 0.10),
          fullWidth: true,
          fontFamily: fontFamily,
        ),
      ],
    );
  }

  Widget _heroCard({
    required String label,
    required String value,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    bool fullWidth = false,
    String? fontFamily,
  }) {
    return Container(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.backgroundColor, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 15, color: iconColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: UrduAwareText(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textSecondary,
                      letterSpacing: 0.5,
                      fontFamily: fontFamily,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: UrduAwareText(
                value,
                style: TextStyle(
                  fontSize: fullWidth ? 22 : 18,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.darkColor,
                  letterSpacing: -0.6,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontFamily: null,
                ),
                maxLines: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompareHeroSummary(
      SeasonReportData newR,
      SeasonReportData oldR,
      bool isUrdu,
      String? fontFamily,
      ) {
    return _sectionCard(
      title: isUrdu ? 'مالیاتی موازنہ' : 'Financial Comparison',
      icon: PhosphorIcons.money(),
      iconColor: AppTheme.themeColor,
      iconBg: AppTheme.themeColor.withValues(alpha: 0.10),
      fontFamily: fontFamily,
      children: [
        _compareHeaderRow(isUrdu),
        _compareRow(
          isUrdu ? 'کل آمدن' : 'Total Income',
          newR.totalIncome,
          oldR.totalIncome,
          fontFamily,
        ),
        _compareRow(
          isUrdu ? 'کل خرچ' : 'Total Expense',
          newR.totalExpense,
          oldR.totalExpense,
          fontFamily,
          lowerIsBetter: true,
        ),
        _compareRow(
          isUrdu ? 'خالص منافع' : 'Net Profit',
          newR.netProfit,
          oldR.netProfit,
          fontFamily,
        ),
        _compareRow(
          isUrdu ? 'منافع کی شرح' : 'Profit Margin',
          newR.profitMargin,
          oldR.profitMargin,
          fontFamily,
          isPercent: true,
        ),
      ],
    );
  }

  Widget _compareHeaderRow(bool isUrdu) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFFF5F7FA),
        border: Border(bottom: BorderSide(color: Color(0xFFE1E5EC))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: UrduAwareText(
              isUrdu ? 'تفصیل' : 'Metric',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: AppTheme.textSecondary,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const Expanded(
            flex: 3,
            child: UrduAwareText(
              'A',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: AppTheme.themeColor,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const Expanded(
            flex: 3,
            child: UrduAwareText(
              'B',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: Color(0xFFD97706),
                letterSpacing: 0.4,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: UrduAwareText(
              isUrdu ? 'فرق' : 'Diff',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: AppTheme.textSecondary,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _compareRow(
      String label,
      double newVal,
      double oldVal,
      String? fontFamily, {
        bool lowerIsBetter = false,
        bool isPercent = false,
      }) {
    final diff = newVal - oldVal;
    final isNeutral = diff == 0;
    final isGood = lowerIsBetter ? diff < 0 : diff > 0;

    final newText =
    isPercent ? '${newVal.toStringAsFixed(1)}%' : _formatMoney(newVal);
    final oldText =
    isPercent ? '${oldVal.toStringAsFixed(1)}%' : _formatMoney(oldVal);
    final diffText = isPercent
        ? '${diff >= 0 ? "+" : ""}${diff.toStringAsFixed(1)}%'
        : '${diff >= 0 ? "+" : ""}${_formatMoney(diff)}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFEEF1F5))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 5,
            child: UrduAwareText(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.darkColor,
                fontFamily: fontFamily,
                height: 1.35,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: UrduAwareText(
                newText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.darkColor,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
                maxLines: 1,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: UrduAwareText(
                oldText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF8A9199),
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
                maxLines: 1,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
              decoration: BoxDecoration(
                color: (isNeutral
                    ? AppTheme.textSecondary
                    : (isGood
                    ? AppTheme.incomeColor
                    : AppTheme.expenseColor))
                    .withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(6),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: UrduAwareText(
                  diffText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: isNeutral
                        ? AppTheme.textSecondary
                        : (isGood
                        ? AppTheme.incomeColor
                        : AppTheme.expenseColor),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  maxLines: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // PER ACRE (single + compare) — unchanged
  // ═══════════════════════════════════════════════════════════
  Widget _buildPerAcreCard(
      SeasonReportData report,
      bool isUrdu,
      String? fontFamily,
      ) {
    return _sectionCard(
      title: isUrdu ? 'فی ایکڑ تفصیلات' : 'Per Acre Metrics',
      icon: PhosphorIcons.ruler(),
      iconColor: AppTheme.themeColor,
      iconBg: AppTheme.themeColor.withValues(alpha: 0.10),
      badge: report.areaAcres > 0
          ? _badge(
        '${_formatQty(report.areaAcres)} ${isUrdu ? "ایکڑ" : "acres"}',
        AppTheme.themeColor,
      )
          : null,
      fontFamily: fontFamily,
      children: [
        if (report.areaAcres > 0)
          _metricRow(
            isUrdu ? 'کل رقبہ' : 'Total Area',
            '${_formatQty(report.areaAcres)} ${isUrdu ? "ایکڑ" : "acres"}',
            fontFamily,
          ),
        if (report.rentPerAcre > 0) ...[
          _metricRow(
            isUrdu ? 'فی ایکڑ ٹھیکہ' : 'Rent / Acre',
            _formatFull(report.rentPerAcre),
            fontFamily,
          ),
          _metricRow(
            isUrdu ? 'کل ٹھیکہ' : 'Total Lease',
            _formatFull(report.totalLease),
            fontFamily,
            valueColor: AppTheme.expenseColor,
          ),
        ],
        if (report.productionMun > 0) ...[
          _metricRow(
            isUrdu ? 'کل پیداوار' : 'Total Production',
            '${_formatQty(report.productionMun)} ${isUrdu ? "من" : "mun"}',
            fontFamily,
          ),
          _metricRow(
            isUrdu ? 'فی ایکڑ پیداوار' : 'Yield / Acre',
            '${_formatQty(report.yieldPerAcre)} ${isUrdu ? "من" : "mun"}',
            fontFamily,
            valueColor: AppTheme.incomeColor,
          ),
        ],
        if (report.areaAcres > 0) ...[
          _metricRow(
            isUrdu ? 'فی ایکڑ خرچ' : 'Cost / Acre',
            _formatFull(report.costPerAcre),
            fontFamily,
            valueColor: AppTheme.expenseColor,
          ),
          _metricRow(
            isUrdu ? 'فی ایکڑ منافع' : 'Profit / Acre',
            _formatFull(report.profitPerAcre),
            fontFamily,
            valueColor: AppTheme.incomeColor,
          ),
        ],
        if (report.productionMun > 0) ...[
          _metricRow(
            isUrdu ? 'فی من اوسط ریٹ' : 'Avg Rate / Mun',
            _formatFull(report.avgRatePerMun),
            fontFamily,
          ),
          _metricRow(
            isUrdu ? 'فی من لاگت' : 'Cost / Mun',
            _formatFull(report.costPerMun),
            fontFamily,
            valueColor: AppTheme.expenseColor,
          ),
        ],
      ],
    );
  }

  Widget _metricRow(
      String label,
      String value,
      String? fontFamily, {
        Color? valueColor,
      }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFEEF1F5))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: UrduAwareText(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textSecondary,
                fontFamily: fontFamily,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: UrduAwareText(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: valueColor ?? AppTheme.darkColor,
                  letterSpacing: -0.3,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                maxLines: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComparePerAcreCard(
      SeasonReportData newR,
      SeasonReportData oldR,
      bool isUrdu,
      String? fontFamily,
      ) {
    return _sectionCard(
      title: isUrdu ? 'فی ایکڑ موازنہ' : 'Per Acre Comparison',
      icon: PhosphorIcons.ruler(),
      iconColor: AppTheme.themeColor,
      iconBg: AppTheme.themeColor.withValues(alpha: 0.10),
      fontFamily: fontFamily,
      children: [
        _compareHeaderRow(isUrdu),
        _compareRow(
          isUrdu ? 'رقبہ' : 'Area',
          newR.areaAcres,
          oldR.areaAcres,
          fontFamily,
        ),
        _compareRow(
          isUrdu ? 'فی ایکڑ ٹھیکہ' : 'Rent / Acre',
          newR.rentPerAcre,
          oldR.rentPerAcre,
          fontFamily,
          lowerIsBetter: true,
        ),
        _compareRow(
          isUrdu ? 'فی ایکڑ پیداوار' : 'Yield / Acre',
          newR.yieldPerAcre,
          oldR.yieldPerAcre,
          fontFamily,
        ),
        _compareRow(
          isUrdu ? 'فی ایکڑ خرچ' : 'Cost / Acre',
          newR.costPerAcre,
          oldR.costPerAcre,
          fontFamily,
          lowerIsBetter: true,
        ),
        _compareRow(
          isUrdu ? 'فی ایکڑ منافع' : 'Profit / Acre',
          newR.profitPerAcre,
          oldR.profitPerAcre,
          fontFamily,
        ),
        if (newR.productionMun > 0 && oldR.productionMun > 0) ...[
          _compareRow(
            isUrdu ? 'فی من اوسط ریٹ' : 'Avg Rate / Mun',
            newR.avgRatePerMun,
            oldR.avgRatePerMun,
            fontFamily,
          ),
          _compareRow(
            isUrdu ? 'فی من لاگت' : 'Cost / Mun',
            newR.costPerMun,
            oldR.costPerMun,
            fontFamily,
            lowerIsBetter: true,
          ),
        ],
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // TARGET CARD — unchanged
  // ═══════════════════════════════════════════════════════════
  Widget _buildTargetCard(
      SeasonReportData report,
      bool isUrdu,
      String? fontFamily,
      ) {
    if (report.targetProduction <= 0 && report.benchmarkCostPerUnit <= 0) {
      return const SizedBox.shrink();
    }

    return _sectionCard(
      title: isUrdu ? 'ہدف کی کارکردگی' : 'Target Progress',
      icon: PhosphorIcons.target(),
      iconColor: const Color(0xFFD97706),
      iconBg: const Color(0xFFD97706).withValues(alpha: 0.10),
      fontFamily: fontFamily,
      children: [
        if (report.targetProduction > 0)
          _targetBar(
            label: isUrdu ? 'پیداوار کا ہدف' : 'Production Target',
            value: report.productionMun,
            target: report.targetProduction,
            unit: isUrdu ? 'من' : 'mun',
            fontFamily: fontFamily,
          ),
        if (report.benchmarkCostPerUnit > 0)
          _targetBar(
            label: isUrdu ? 'لاگت کا معیار' : 'Cost Benchmark',
            value: report.costPerMun,
            target: report.benchmarkCostPerUnit,
            isInverse: true,
            unit: 'Rs',
            fontFamily: fontFamily,
            inverseLabel: isUrdu ? 'اصل' : 'Actual',
          ),
      ],
    );
  }

  Widget _targetBar({
    required String label,
    required double value,
    required double target,
    required String unit,
    String? fontFamily,
    bool isInverse = false,
    String? inverseLabel,
  }) {
    double percent;
    if (isInverse) {
      percent = value > 0 ? (target / value * 100).clamp(0, 100) : 0;
    } else {
      percent = target > 0 ? (value / target * 100).clamp(0, 100) : 0;
    }

    final health = percent >= 80
        ? 'excellent'
        : percent >= 60
        ? 'good'
        : percent >= 40
        ? 'fair'
        : 'poor';
    final color = _healthColor(health);

    final valueText =
    unit == 'Rs' ? _formatFull(value) : '${_formatQty(value)} $unit';
    final targetText =
    unit == 'Rs' ? _formatFull(target) : '${_formatQty(target)} $unit';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFEEF1F5))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: UrduAwareText(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.darkColor,
                    fontFamily: fontFamily,
                    letterSpacing: -0.2,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              UrduAwareText(
                '${percent.toStringAsFixed(0)}%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: color,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 8,
              color: const Color(0xFFEEF1F5),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: percent / 100,
                child: Container(color: color),
              ),
            ),
          ),
          const SizedBox(height: 8),
          UrduAwareText(
            isInverse
                ? '${inverseLabel ?? ""}: $targetText'
                : '$valueText / $targetText',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
              fontFamily: fontFamily,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // MONTHLY TREND (new)
  // ═══════════════════════════════════════════════════════════
  Widget _buildMonthlyTrendCard(
      List<_MonthData> monthsA,
      List<_MonthData>? monthsB,
      bool isCompare,
      bool isUrdu,
      String? fontFamily,
      ) {
    // دونوں کے مہینوں کا متحدہ سیٹ
    final allMonths = <String>{};
    for (final m in monthsA) {
      allMonths.add('${m.month.year}-${m.month.month}');
    }
    if (monthsB != null) {
      for (final m in monthsB) {
        allMonths.add('${m.month.year}-${m.month.month}');
      }
    }

    final sortedKeys = allMonths.toList()..sort();
    if (sortedKeys.isEmpty) return const SizedBox.shrink();

    final mapA = {
      for (final m in monthsA) '${m.month.year}-${m.month.month}': m,
    };
    final mapB = monthsB != null
        ? {
      for (final m in monthsB) '${m.month.year}-${m.month.month}': m,
    }
        : <String, _MonthData>{};

    double maxVal = 0;
    for (final key in sortedKeys) {
      final a = mapA[key];
      final b = mapB[key];
      maxVal = [maxVal, a?.income ?? 0, a?.expense ?? 0,
        b?.income ?? 0, b?.expense ?? 0]
          .reduce((x, y) => x > y ? x : y);
    }
    if (maxVal <= 0) return const SizedBox.shrink();

    return _sectionCard(
      title: isUrdu ? 'ماہ وار رجحان' : 'Monthly Trend',
      icon: PhosphorIcons.chartBar(),
      iconColor: AppTheme.themeColor,
      iconBg: AppTheme.themeColor.withValues(alpha: 0.10),
      fontFamily: fontFamily,
      children: [
        const SizedBox(height: 4),
        if (!isCompare) _buildLegend(isUrdu, fontFamily),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            height: 160,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: sortedKeys.map((key) {
                final a = mapA[key];
                final b = mapB[key];
                final month = DateTime(
                    int.parse(key.split('-')[0]),
                    int.parse(key.split('-')[1]));
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (a != null) ...[
                              _bar(
                                a.income,
                                maxVal,
                                AppTheme.incomeColor,
                                width: isCompare ? 5 : 7,
                              ),
                              const SizedBox(width: 1),
                              _bar(
                                a.expense,
                                maxVal,
                                AppTheme.expenseColor,
                                width: isCompare ? 5 : 7,
                              ),
                            ],
                            if (b != null) ...[
                              const SizedBox(width: 3),
                              _bar(
                                b.income,
                                maxVal,
                                AppTheme.incomeColor
                                    .withValues(alpha: 0.5),
                                width: 5,
                              ),
                              const SizedBox(width: 1),
                              _bar(
                                b.expense,
                                maxVal,
                                AppTheme.expenseColor
                                    .withValues(alpha: 0.5),
                                width: 5,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        UrduAwareText(
                          '${month.month}/${month.year.toString().substring(2)}',
                          style: TextStyle(
                            fontFamily: null,
                            fontSize: 8.5,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _buildLegend(isUrdu, fontFamily),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _bar(double value, double maxVal, Color color,
      {double width = 7}) {
    final height = maxVal > 0 ? (value / maxVal) * 100 : 0.0;
    return Container(
      width: width,
      height: height.clamp(1, 100),
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
      ),
    );
  }

  Widget _buildLegend(bool isUrdu, String? fontFamily) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _legendDot(AppTheme.incomeColor,
              isUrdu ? 'آمدنی' : 'Income', fontFamily),
          const SizedBox(width: 14),
          _legendDot(AppTheme.expenseColor,
              isUrdu ? 'خرچ' : 'Expense', fontFamily),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label, String? fontFamily) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        UrduAwareText(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: AppTheme.textSecondary,
            fontFamily: fontFamily,
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // CATEGORY CARDS — unchanged
  // ═══════════════════════════════════════════════════════════
  Widget _buildCategoryCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String badge,
    required List<CategoryBreakdown> categories,
    required double total,
    required bool isIncome,
    required bool isUrdu,
    String? fontFamily,
  }) {
    final colors =
    isIncome ? _incomeCategoryColors() : _expenseCategoryColors();

    return _sectionCard(
      title: title,
      icon: icon,
      iconColor: iconColor,
      iconBg: iconBg,
      badge: _badge(badge, iconColor),
      fontFamily: fontFamily,
      children: [
        if (categories.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: UrduAwareText(
              isUrdu ? 'کوئی زمرہ نہیں' : 'No categories',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12,
                fontFamily: fontFamily,
              ),
            ),
          )
        else
          ...categories.asMap().entries.map((entry) {
            final idx = entry.key;
            final cat = entry.value;
            final color = colors[idx % colors.length];
            return _catRow(cat, total, color, isUrdu, fontFamily);
          }),
      ],
    );
  }

  Widget _catRow(
      CategoryBreakdown cat,
      double total,
      Color color,
      bool isUrdu,
      String? fontFamily,
      ) {
    final percent = total > 0 ? cat.percentOf(total) : 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFEEF1F5))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 5),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: UrduAwareText(
                  cat.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.darkColor,
                    fontFamily: fontFamily,
                    letterSpacing: -0.1,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: UrduAwareText(
                    _formatFull(cat.amount),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.darkColor,
                      letterSpacing: -0.3,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 5,
              color: const Color(0xFFEEF1F5),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: (percent / 100).clamp(0, 1),
                child: Container(color: color),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              UrduAwareText(
                '${percent.toStringAsFixed(1)}%',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textSecondary,
                ),
              ),
              UrduAwareText(
                isUrdu
                    ? '${cat.entriesCount} اندراج'
                    : '${cat.entriesCount} entries',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textSecondary,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompareCategoryCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required List<CategoryBreakdown> newCategories,
    required List<CategoryBreakdown> oldCategories,
    required double newTotal,
    required double oldTotal,
    required bool isIncome,
    required bool isUrdu,
    String? fontFamily,
  }) {
    final allNames = <String>{};
    for (final c in newCategories) {
      allNames.add(c.name);
    }
    for (final c in oldCategories) {
      allNames.add(c.name);
    }

    final rows = allNames.map((name) {
      final newC = newCategories.firstWhere(
            (c) => c.name == name,
        orElse: () =>
            CategoryBreakdown(name: name, amount: 0, isIncome: isIncome),
      );
      final oldC = oldCategories.firstWhere(
            (c) => c.name == name,
        orElse: () =>
            CategoryBreakdown(name: name, amount: 0, isIncome: isIncome),
      );
      return MapEntry(newC, oldC);
    }).toList()
      ..sort((a, b) => b.key.amount.compareTo(a.key.amount));

    return _sectionCard(
      title: title,
      icon: icon,
      iconColor: iconColor,
      iconBg: iconBg,
      fontFamily: fontFamily,
      children: [
        _compareHeaderRow(isUrdu),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: UrduAwareText(
              isUrdu ? 'کوئی زمرہ نہیں' : 'No categories',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12,
                fontFamily: fontFamily,
              ),
            ),
          )
        else
          ...rows.map((entry) {
            return _compareRow(
              entry.key.name,
              entry.key.amount,
              entry.value.amount,
              fontFamily,
              lowerIsBetter: !isIncome,
            );
          }),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: const BoxDecoration(
            color: Color(0xFFF5F7FA),
            border: Border(top: BorderSide(color: Color(0xFFE1E5EC), width: 2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 5,
                child: UrduAwareText(
                  isUrdu ? 'کل' : 'TOTAL',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.textSecondary,
                    letterSpacing: 0.5,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: UrduAwareText(
                    _formatMoney(newTotal),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.darkColor,
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: UrduAwareText(
                    _formatMoney(oldTotal),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF8A9199),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: UrduAwareText(
                    '${newTotal - oldTotal >= 0 ? "+" : ""}${_formatMoney(newTotal - oldTotal)}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: (isIncome
                          ? newTotal - oldTotal >= 0
                          : newTotal - oldTotal <= 0)
                          ? AppTheme.incomeColor
                          : AppTheme.expenseColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // BUDGET ALERT CARD — unchanged
  // ═══════════════════════════════════════════════════════════
  Widget _buildBudgetAlertCard(
      List<MapEntry<String, MapEntry<double, double>>> overruns,
      bool isUrdu,
      String? fontFamily,
      ) {
    return _sectionCard(
      title: isUrdu ? 'بجٹ کی حد' : 'Budget Alerts',
      icon: PhosphorIcons.bellRinging(),
      iconColor: AppTheme.expenseColor,
      iconBg: AppTheme.expenseColor.withValues(alpha: 0.10),
      badge: _badge('${overruns.length}', AppTheme.expenseColor),
      fontFamily: fontFamily,
      children: overruns.map((entry) {
        final name = entry.key;
        final limit = entry.value.key;
        final actual = entry.value.value;
        final over = actual - limit;
        final percent = limit > 0 ? ((over / limit) * 100) : 0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _metricRow(
              '$name — ${isUrdu ? "بجٹ" : "Budget"}',
              _formatFull(limit),
              fontFamily,
            ),
            _metricRow(
              '$name — ${isUrdu ? "اصل" : "Actual"}',
              _formatFull(actual),
              fontFamily,
              valueColor: AppTheme.expenseColor,
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.expenseColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    PhosphorIcons.warning(PhosphorIconsStyle.fill),
                    size: 14,
                    color: AppTheme.expenseColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: UrduAwareText(
                      isUrdu
                          ? '$name کی حد سے ${percent.toStringAsFixed(1)}% زیادہ (${_formatFull(over)})'
                          : '$name exceeded by ${percent.toStringAsFixed(1)}% (${_formatFull(over)})',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.expenseColor,
                        fontFamily: fontFamily,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }).toList(),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // SHARE
  // ═══════════════════════════════════════════════════════════
  Future<void> _shareReport(bool isUrdu) async {
    final buffer = StringBuffer();
    buffer.writeln(isUrdu ? '📊 سیزن رپورٹ' : '📊 Season Report');
    buffer.writeln('━━━━━━━━━━━━━━━━━━━━');

    // A
    buffer.writeln(
        '${isUrdu ? "سیزن A" : "Season A"}: ${_seasonA.name}');
    buffer.writeln(
        '  ${isUrdu ? "آمدنی" : "Income"}: ${_formatFull(_reportA.totalIncome)}');
    buffer.writeln(
        '  ${isUrdu ? "خرچ" : "Expense"}: ${_formatFull(_reportA.totalExpense)}');
    buffer.writeln(
        '  ${isUrdu ? "منافع" : "Profit"}: ${_formatFull(_reportA.netProfit)}');
    buffer.writeln(
        '  ${isUrdu ? "منافع شرح" : "Margin"}: ${_reportA.profitMargin.toStringAsFixed(1)}%');

    if (_hasTwo && _seasonB != null && _reportB != null) {
      buffer.writeln('━━━━━━━━━━━━━━━━━━━━');
      buffer.writeln(
          '${isUrdu ? "سیزن B" : "Season B"}: ${_seasonB!.name}');
      buffer.writeln(
          '  ${isUrdu ? "آمدنی" : "Income"}: ${_formatFull(_reportB!.totalIncome)}');
      buffer.writeln(
          '  ${isUrdu ? "خرچ" : "Expense"}: ${_formatFull(_reportB!.totalExpense)}');
      buffer.writeln(
          '  ${isUrdu ? "منافع" : "Profit"}: ${_formatFull(_reportB!.netProfit)}');
      buffer.writeln(
          '  ${isUrdu ? "منافع شرح" : "Margin"}: ${_reportB!.profitMargin.toStringAsFixed(1)}%');
      buffer.writeln('━━━━━━━━━━━━━━━━━━━━');
      buffer.writeln(isUrdu ? '📈 فرق:' : '📈 Difference:');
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
              ? 'رپورٹ کاپی ہو گئی — کہیں پیسٹ کریں'
              : 'Report copied — paste anywhere',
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

  // ═══════════════════════════════════════════════════════════
  // HELPERS
  // ═══════════════════════════════════════════════════════════
  List<Color> _incomeCategoryColors() {
    return const [
      AppTheme.incomeColor,
      Color(0xFF10B981),
      Color(0xFF059669),
      Color(0xFF34D399),
      Color(0xFF047857),
      Color(0xFF6EE7B7),
    ];
  }

  List<Color> _expenseCategoryColors() {
    return const [
      AppTheme.expenseColor,
      Color(0xFFEF4444),
      Color(0xFFD97706),
      Color(0xFFDC2626),
      Color(0xFFF59E0B),
      Color(0xFFB91C1C),
    ];
  }

  Color _healthColor(String health) {
    switch (health) {
      case 'excellent':
        return AppTheme.incomeColor;
      case 'good':
        return AppTheme.themeColor;
      case 'fair':
        return const Color(0xFFD97706);
      default:
        return AppTheme.expenseColor;
    }
  }

  String _healthLabel(String health, bool isUrdu) {
    switch (health) {
      case 'excellent':
        return isUrdu ? 'بہترین' : 'Excellent';
      case 'good':
        return isUrdu ? 'اچھا' : 'Good';
      case 'fair':
        return isUrdu ? 'مناسب' : 'Fair';
      default:
        return isUrdu ? 'کمزور' : 'Poor';
    }
  }
}
