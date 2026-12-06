// lib/features/professions/profession_seasons_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/models/transaction_model.dart'
as transaction_model;
import 'package:account_app/core/models/contract_model.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/features/contracts/contract_detail_screen.dart';
import 'package:account_app/core/config/professions_config.dart';
import 'categories_management_screen.dart';
import 'season_comparison_screen.dart';
import 'complete_season_screen.dart';
import 'add_project_transaction_screen.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/widgets/search_sort_bar.dart';
import 'package:account_app/core/utils/receipt_dialog_helper.dart';
import 'package:account_app/core/utils/formatters.dart';

enum SeasonSortBy { date, name, profit }

class ProfessionSeasonsScreen extends StatefulWidget {
  final Profession masterProfession;

  const ProfessionSeasonsScreen({super.key, required this.masterProfession});

  @override
  State<ProfessionSeasonsScreen> createState() =>
      _ProfessionSeasonsScreenState();
}

class _ProfessionSeasonsScreenState extends State<ProfessionSeasonsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expandedSeasonIds = {};
  String _searchQuery = '';
  bool _showSearch = false;
  bool _sortAscending = false;
  SeasonSortBy _sortBy = SeasonSortBy.date;

  int _compareSeasons(Profession a, Profession b) {
    int cmp = 0;
    switch (_sortBy) {
      case SeasonSortBy.date:
        cmp = a.createdAt.compareTo(b.createdAt);
        break;
      case SeasonSortBy.name:
        final nameA = a.season.isNotEmpty ? a.season : a.name;
        final nameB = b.season.isNotEmpty ? b.season : b.name;
        cmp = nameA.toLowerCase().compareTo(nameB.toLowerCase());
        break;
      case SeasonSortBy.profit:
        final profitA = a.totalIncome - a.totalExpense;
        final profitB = b.totalIncome - b.totalExpense;
        cmp = profitA.compareTo(profitB);
        break;
    }
    return _sortAscending ? cmp : -cmp;
  }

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

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: ScreenAppBar(
        title: widget.masterProfession.name,
        isUrdu: isUrdu,
        actions: [
          IconButton(
            icon: Icon(_showSearch
                ? PhosphorIcons.x()
                : PhosphorIcons.magnifyingGlass()),
            tooltip: isUrdu ? 'تلاش' : 'Search',
            onPressed: () {
              setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) {
                  _searchController.clear();
                  _searchQuery = '';
                }
              });
            },
          ),
          IconButton(
            icon: Icon(PhosphorIcons.gear()),
            onPressed: () => _navigateToCategoriesScreen(context, isUrdu),
            tooltip: isUrdu ? 'زمرے مینج کریں' : 'Manage Categories',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Consumer<DatabaseService>(
        builder: (context, dbService, _) {
          final allSeasons =
          dbService.getSeasons(widget.masterProfession.id);
          final linkedContracts =
              Provider.of<ContractService>(context).contracts.where((contract) {
            final professionId = contract.professionId;
            if (professionId == null) return false;
            if (professionId == widget.masterProfession.id) return true;
            return dbService.getProfession(professionId)?.parentId ==
                widget.masterProfession.id;
          }).toList()
                ..sort((first, second) =>
                    second.createdAt.compareTo(first.createdAt));

          // فلٹر (سرچ)
          final filteredSeasons = _searchQuery.isEmpty
              ? allSeasons
              : allSeasons.where((s) {
            final displayName = s.season.isNotEmpty
                ? s.season
                : (s.cropType.isNotEmpty ? s.cropType : s.name);
            return displayName
                .toLowerCase()
                .contains(_searchQuery.toLowerCase());
          }).toList();

          // ایکٹو / مکمل الگ
          final activeSeasons = filteredSeasons
              .where((s) => s.isActive ?? true)
              .toList()
            ..sort(_compareSeasons);

          final completedSeasons = filteredSeasons
              .where((s) => !(s.isActive ?? true))
              .toList()
            ..sort(_compareSeasons);

          // مجموعی اعدادوشمار (ایکٹو سیزنز)
          double totalIncome = 0;
          double totalExpense = 0;
          for (final s in activeSeasons) {
            totalIncome += s.totalIncome;
            totalExpense += s.totalExpense;
          }
          final netProfit = totalIncome - totalExpense;

          return Column(
            children: [
              _buildSlateStatsCard(
                context,
                totalIncome,
                totalExpense,
                netProfit,
                activeSeasons.length,
                isUrdu,
                fontFamily,
              ),
              if (linkedContracts.isNotEmpty)
                _buildLinkedContracts(
                  linkedContracts,
                  isUrdu,
                  fontFamily,
                ),
              _buildTabToggle(
                isUrdu,
                fontFamily,
                activeSeasons.length,
                completedSeasons.length,
              ),
              if (_showSearch) _buildSearchBar(isUrdu, fontFamily),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildActiveSeasonsList(
                        context, activeSeasons, isUrdu, fontFamily, dbService),
                    _buildCompletedSeasonsList(context, completedSeasons,
                        isUrdu, fontFamily, dbService),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: Consumer<DatabaseService>(
        builder: (context, db, child) {
          final activeSeasons = db
              .getSeasons(widget.masterProfession.id)
              .where((s) => s.isActive ?? true)
              .toList();

          return FloatingActionButton(
            heroTag: 'professionSeasonTransaction',
            onPressed: () async {
              if (activeSeasons.isEmpty) {
                // کوئی ایکٹو نہیں → نیا سیزن شروع کرنے کا مشورہ
                _showStartSeasonDialog(context, isUrdu, fontFamily);
                return;
              }
              if (activeSeasons.length > 1) {
                final selected = await _showSeasonPicker(
                    context, activeSeasons, isUrdu, fontFamily);
                if (selected != null && context.mounted) {
                  _navigateToAddTransaction(context, selected);
                }
              } else {
                _navigateToAddTransaction(context, activeSeasons.first);
              }
            },
            backgroundColor: AppTheme.slateColor,
            shape: const CircleBorder(),
            tooltip: isUrdu ? 'نیا اندراج' : 'Add Transaction',
            child: Icon(PhosphorIcons.plus(), color: Colors.white, size: 28),
          );
        },
      ),
    );
  }

  Widget _buildLinkedContracts(
    List<ContractModel> contracts,
    bool isUrdu,
    String fontFamily,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD1D5DB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UrduAwareText(
            isUrdu
                ? 'منسلک ٹھیکے (${contracts.length})'
                : 'Linked contracts (${contracts.length})',
            style: TextStyle(
              fontFamily: fontFamily,
              fontWeight: FontWeight.w800,
              color: AppTheme.darkColor,
            ),
          ),
          ...contracts.take(2).map(
                (contract) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: UrduAwareText(
                    contract.title,
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: UrduAwareText(
                    '${contract.partyName} · ${contract.isIncoming ? (isUrdu ? 'ٹھیکہ لیا' : 'Incoming') : (isUrdu ? 'ٹھیکہ دیا' : 'Outgoing')}',
                    style: TextStyle(fontFamily: fontFamily, fontSize: 11),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ContractDetailScreen(contractId: contract.id),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // SEARCH BAR
  // ═══════════════════════════════════════════════════════════
  Widget _buildSearchBar(bool isUrdu, String fontFamily) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      child: SearchSortBar(
        controller: _searchController,
        onSearchChanged: (v) => setState(() => _searchQuery = v),
        hintText: isUrdu
            ? '${_workNoun(isUrdu)} تلاش کریں...'
            : 'Search ${_workNoun(isUrdu).toLowerCase()}s...',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PopupMenuButton<SeasonSortBy>(
              icon: Container(
                height: 40,
                width: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFD1D5DB)),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.darkColor.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Icon(
                  _sortBy == SeasonSortBy.date
                      ? PhosphorIcons.calendar()
                      : (_sortBy == SeasonSortBy.name
                          ? PhosphorIcons.textAa()
                          : PhosphorIcons.trendUp()),
                  color: AppTheme.themeColor,
                  size: 18,
                ),
              ),
              tooltip: isUrdu ? 'ترتیب کی بنیاد' : 'Sort By',
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              onSelected: (mode) => setState(() => _sortBy = mode),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: SeasonSortBy.date,
                  child: Row(
                    children: [
                      Icon(PhosphorIcons.calendar(),
                          size: 16, color: AppTheme.themeColor),
                      const SizedBox(width: 8),
                      UrduAwareText(
                        isUrdu ? 'تاریخ (تخلیق)' : 'Date Created',
                        style: TextStyle(fontFamily: fontFamily, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: SeasonSortBy.name,
                  child: Row(
                    children: [
                      Icon(PhosphorIcons.textAa(),
                          size: 16, color: AppTheme.themeColor),
                      const SizedBox(width: 8),
                      UrduAwareText(
                        isUrdu ? 'نام' : 'Name',
                        style: TextStyle(fontFamily: fontFamily, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: SeasonSortBy.profit,
                  child: Row(
                    children: [
                      Icon(PhosphorIcons.trendUp(),
                          size: 16, color: AppTheme.incomeColor),
                      const SizedBox(width: 8),
                      UrduAwareText(
                        isUrdu ? 'منافع' : 'Profit',
                        style: TextStyle(fontFamily: fontFamily, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => setState(() => _sortAscending = !_sortAscending),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 40,
                width: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFD1D5DB)),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.darkColor.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Icon(
                  _sortAscending
                      ? PhosphorIcons.sortAscending()
                      : PhosphorIcons.sortDescending(),
                  color: AppTheme.themeColor,
                  size: 18,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // TAB TOGGLE
  // ═══════════════════════════════════════════════════════════
  Widget _buildTabToggle(
      bool isUrdu, String fontFamily, int activeCount, int completedCount) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppTheme.slateColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            // Tab 0: جاری
            Expanded(
              child: GestureDetector(
                onTap: () => _tabController.animateTo(0),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: _tabController.index == 0
                        ? Colors.white
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: _tabController.index == 0
                        ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      )
                    ]
                        : [],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      UrduAwareText(
                        isUrdu ? 'جاری' : 'Active',
                        style: TextStyle(
                          fontFamily: fontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _tabController.index == 0
                              ? AppTheme.slateColor
                              : Colors.white,
                        ),
                      ),
                      if (activeCount > 0) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: _tabController.index == 0
                                ? AppTheme.slateColor.withValues(alpha: 0.15)
                                : Colors.white.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$activeCount',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              fontFamily: null,
                              color: _tabController.index == 0
                                  ? AppTheme.slateColor
                                  : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            // Tab 1: مکمل
            Expanded(
              child: GestureDetector(
                onTap: () => _tabController.animateTo(1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: _tabController.index == 1
                        ? Colors.white
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: _tabController.index == 1
                        ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      )
                    ]
                        : [],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      UrduAwareText(
                        isUrdu ? 'مکمل' : 'Completed',
                        style: TextStyle(
                          fontFamily: fontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _tabController.index == 1
                              ? AppTheme.incomeColor
                              : Colors.white,
                        ),
                      ),
                      if (completedCount > 0) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: _tabController.index == 1
                                ? AppTheme.incomeColor.withValues(alpha: 0.15)
                                : Colors.white.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$completedCount',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              fontFamily: null,
                              color: _tabController.index == 1
                                  ? AppTheme.incomeColor
                                  : Colors.white,
                            ),
                          ),
                        ),
                      ],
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

  // ═══════════════════════════════════════════════════════════
  // SLATE STATS CARD (aggregated)
  // ═══════════════════════════════════════════════════════════
  Widget _buildSlateStatsCard(
      BuildContext context,
      double income,
      double expense,
      double netProfit,
      int activeCount,
      bool isUrdu,
      String fontFamily,
      ) {
    final netLabel = _getProfitLabel(income, netProfit, isUrdu);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppTheme.slateColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppTheme.slateColor.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _buildHeaderStatItem(
                isUrdu ? "آمدنی" : "Income",
                income,
                Colors.white70,
                fontFamily,
                PhosphorIcons.arrowDownLeft(),
              ),
              const SizedBox(width: 8),
              _buildHeaderStatItem(
                isUrdu ? "خرچ" : "Expense",
                expense,
                Colors.white70,
                fontFamily,
                PhosphorIcons.arrowUpRight(),
              ),
              const SizedBox(width: 8),
              _buildHeaderStatItem(
                netLabel,
                netProfit.abs(),
                Colors.white70,
                fontFamily,
                PhosphorIcons.trendUp(),
                isBold: true,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(color: Colors.white.withValues(alpha: 0.2), height: 1),
          const SizedBox(height: 10),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _openComparison(context),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding:
                const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border:
                  Border.all(color: Colors.white.withValues(alpha: 0.2)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      PhosphorIcons.chartLineUp(PhosphorIconsStyle.bold),
                      size: 18,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 8),
                    UrduAwareText(
                      isUrdu
                          ? 'تفصیلی ${_workNoun(isUrdu)} رپورٹ / موازنہ'
                          : 'Detailed ${_workNoun(isUrdu)} Report / Comparison',
                      style: TextStyle(
                        fontFamily: fontFamily,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderStatItem(
      String label,
      double amount,
      Color iconColor,
      String fontFamily,
      IconData icon, {
        bool isBold = false,
      }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: UrduAwareText(
                Formatters.formatAmountWithCurrency(amount),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: isBold ? 15 : 14,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.4,
                  fontFamily: null,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 12, color: iconColor),
                const SizedBox(width: 4),
                Flexible(
                  child: UrduAwareText(
                    label,
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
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
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 100),
      itemCount: seasons.length,
      itemBuilder: (context, index) =>
          _buildActiveSeasonCard(context, seasons[index], isUrdu, fontFamily, db),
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
            border: Border.all(
                color: AppTheme.themeColor.withValues(alpha: 0.15)),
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
                    _showStartSeasonDialog(context, isUrdu, fontFamily),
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
    final profitColor =
    _getProfitColor(season.totalIncome, season.netProfit);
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
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      UrduAwareText(
                        season.season.isNotEmpty
                            ? season.season
                            : (season.cropType.isNotEmpty
                            ? "${season.cropType} ${season.createdAt.year}"
                            : season.name),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppTheme.darkColor,
                          fontFamily: fontFamily,
                        ),
                      ),
                      _buildSeasonPopupMenu(
                          context, season, isUrdu, fontFamily, db),
                      const SizedBox(width: 6),
                      if (season.areaAcres > 0) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(6),
                            border:
                            Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: UrduAwareText(
                            '${season.areaAcres.toStringAsFixed(0)} ${isUrdu ? 'ایکڑ' : 'Acres'}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF1D4ED8),
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      const Spacer(),
                      UrduAwareText(
                        df.format(season.createdAt),
                        style: const TextStyle(
                            fontSize: 11, color: Colors.grey),
                      ),
                      const SizedBox(width: 6),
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
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 12),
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

  // ═══════════════════════════════════════════════════════════
  // COMPLETED SEASONS LIST
  // ═══════════════════════════════════════════════════════════
  Widget _buildCompletedSeasonsList(
      BuildContext context,
      List<Profession> seasons,
      bool isUrdu,
      String fontFamily,
      DatabaseService db,
      ) {
    if (seasons.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(PhosphorIcons.archive(),
                size: 48, color: AppTheme.textSecondary),
            const SizedBox(height: 12),
            UrduAwareText(
              isUrdu
                  ? 'کوئی مکمل ${_workNoun(isUrdu)} نہیں ہے'
                  : 'No completed ${_workNoun(isUrdu).toLowerCase()} yet',
              style: TextStyle(
                fontFamily: fontFamily,
                fontSize: 14,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 100),
      itemCount: seasons.length,
      itemBuilder: (context, index) => _buildCompletedSeasonCard(
          context, seasons[index], isUrdu, fontFamily, db),
    );
  }

  Widget _buildCompletedSeasonCard(
      BuildContext context,
      Profession season,
      bool isUrdu,
      String fontFamily,
      DatabaseService db,
      ) {
    final isExpanded = _expandedSeasonIds.contains(season.id);
    final df = DateFormat('dd/MM/yy');
    final start = df.format(season.startDate ?? season.createdAt);
    final end = df.format(season.endDate ?? season.updatedAt);
    final profitLabel =
    _getProfitLabel(season.totalIncome, season.netProfit, isUrdu);
    final profitColor =
    _getProfitColor(season.totalIncome, season.netProfit);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: isExpanded
            ? AppTheme.darkColor.withValues(alpha: 0.08)
            : AppTheme.darkColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: isExpanded
                ? AppTheme.themeColor.withValues(alpha: 0.2)
                : AppTheme.darkColor.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() {
              if (isExpanded) {
                _expandedSeasonIds.remove(season.id);
              } else {
                _expandedSeasonIds.add(season.id);
              }
            }),
            borderRadius: BorderRadius.circular(12),
            child: Column(
              children: [
                Padding(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      UrduAwareText(
                        season.season.isNotEmpty
                            ? season.season
                            : (season.cropType.isNotEmpty
                            ? "${season.cropType} ${season.createdAt.year}"
                            : season.name),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppTheme.darkColor,
                          fontFamily: fontFamily,
                        ),
                      ),
                      _buildSeasonPopupMenu(
                          context, season, isUrdu, fontFamily, db),
                      const SizedBox(width: 6),
                      if (season.areaAcres > 0) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(6),
                            border:
                            Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: UrduAwareText(
                            '${season.areaAcres.toStringAsFixed(0)} ${isUrdu ? 'ایکڑ' : 'Acres'}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF1D4ED8),
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      const Spacer(),
                      UrduAwareText(
                        "$start - $end",
                        style: const TextStyle(
                            fontSize: 11, color: Colors.grey),
                      ),
                      const SizedBox(width: 6),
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
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 12),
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
            const SizedBox(height: 8),
          ],
        ],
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
                  isUrdu
                      ? 'دوبارہ جاری نہیں ہو سکا'
                      : 'Could not reactivate',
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
              Icon(PhosphorIcons.copy(),
                  size: 16, color: AppTheme.themeColor),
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
          isUrdu ? '${_workNoun(isUrdu)} کی نقل' : 'Duplicate ${_workNoun(isUrdu)}',
          style:
          TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold),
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
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.themeColor),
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
          style:
          TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold),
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
        AppToast.success(
          context,
          isUrdu ? 'حذف کر دیا گیا' : 'Deleted',
        );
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
  // TRANSACTIONS LIST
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
            onTap: () => ReceiptDialogHelper.showReceiptDialog(
              context,
              transaction: t,
              isLocalTransaction: true,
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

  // ═══════════════════════════════════════════════════════════
  // TRANSACTION OPTIONS (Edit / Note / Delete)
  // ═══════════════════════════════════════════════════════════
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
                leading: Icon(PhosphorIcons.trash(),
                    color: AppTheme.expenseColor),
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
    final initialNote = (tx.voiceNote != null && tx.voiceNote != 'LINKED')
        ? tx.voiceNote!
        : '';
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
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.themeColor),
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
          style:
          TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold),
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
                  AppToast.success(
                    context,
                    isUrdu ? 'حذف ہو گیا' : 'Deleted',
                  );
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
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _showSeasonNoteDialog(context, note, isUrdu, fontFamily),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: UrduAwareText(
                    note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey[800],
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(PhosphorIcons.arrowSquareOut(),
                    size: 14, color: Colors.grey[600]),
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
          style:
          TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold),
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
  // SEASON PICKER (multiple active)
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
                leading: Icon(PhosphorIcons.plant(),
                    color: AppTheme.themeColor),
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
  // START NEW SEASON DIALOG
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
          style:
          TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: nameController,
          autofocus: true,
          style: TextStyle(fontFamily: fontFamily),
          decoration: InputDecoration(
            labelText:
            isUrdu ? '${_workNoun(isUrdu)} کا نام' : '${_workNoun(isUrdu)} name',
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
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.themeColor),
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
        builder: (_) => AddProjectTransactionScreen(profession: season),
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
            fontSize: 10.5,
            color: AppTheme.textSecondary,
            fontFamily: fontFamily,
          ),
        ),
        const SizedBox(height: 2),
        UrduAwareText(
          Formatters.formatAmountWithCurrency(value),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            color: color,
            fontFamily: null,
          ),
        ),
      ],
    );
  }
}