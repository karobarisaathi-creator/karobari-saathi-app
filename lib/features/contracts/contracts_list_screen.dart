// lib/features/contracts/contracts_list_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/core/models/contract_model.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/widgets/profile_info_widget.dart';
import 'add_edit_contract_screen.dart';
import 'contract_detail_screen.dart';

class ContractsListScreen extends StatefulWidget {
  const ContractsListScreen({super.key});

  @override
  State<ContractsListScreen> createState() => _ContractsListScreenState();
}

class _ContractsListScreenState extends State<ContractsListScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _directionFilter = 'all';
  bool _overdueOnly = false;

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

  bool _hasOverdueDeadline(ContractModel contract) =>
      contract.isOverdue ||
      contract.milestones.any((milestone) => milestone.isOverdue);

  @override
  Widget build(BuildContext context) {
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;
    final contractService = Provider.of<ContractService>(context);
    final contracts = contractService.contracts;
    final query = _searchController.text.trim().toLowerCase();
    final filteredContracts = contracts.where((contract) {
      if (_directionFilter == 'incoming' && !contract.isIncoming) return false;
      if (_directionFilter == 'outgoing' && contract.isIncoming) return false;
      if (_overdueOnly && !_hasOverdueDeadline(contract)) return false;
      if (query.isNotEmpty &&
          !contract.title.toLowerCase().contains(query) &&
          !contract.partyName.toLowerCase().contains(query) &&
          !contract.description.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();

    final ongoingContracts =
        filteredContracts.where((c) => c.status != 'completed').toList();
    final completedContracts =
        filteredContracts.where((c) => c.status == 'completed').toList();
    final receivable = contracts
        .where((contract) => contract.isIncoming)
        .fold<double>(
            0, (total, contract) => total + contract.remainingBalance);
    final payable = contracts
        .where((contract) => !contract.isIncoming)
        .fold<double>(
            0, (total, contract) => total + contract.remainingBalance);

    return Directionality(
      textDirection: languageService.textDirection,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: ScreenAppBar(
          title: isUrdu ? 'ٹھیکے' : 'Contracts',
          isUrdu: isUrdu,
          showBackButton: false,
        ),
        body: SafeArea(
          child: Column(
            children: [
              // Sliding Button Toggle Strip
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppTheme.slateColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      // Tab 0: Ongoing ("جاری ٹھیکہ")
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            _tabController.animateTo(0);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _tabController.index == 0
                                  ? Colors.white
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: _tabController.index == 0
                                  ? [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.12),
                                        blurRadius: 4,
                                        offset: const Offset(0, 2),
                                      )
                                    ]
                                  : [],
                            ),
                            child: Center(
                              child: UrduAwareText(
                                isUrdu ? 'جاری ٹھیکہ' : 'Ongoing',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: fontFamily,
                                  color: _tabController.index == 0
                                      ? AppTheme.themeColor
                                      : Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Tab 1: Completed ("مکمل ٹھیکہ")
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            _tabController.animateTo(1);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _tabController.index == 1
                                  ? Colors.white
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: _tabController.index == 1
                                  ? [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.12),
                                        blurRadius: 4,
                                        offset: const Offset(0, 2),
                                      )
                                    ]
                                  : [],
                            ),
                            child: Center(
                              child: UrduAwareText(
                                isUrdu ? 'مکمل ٹھیکہ' : 'Completed',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: fontFamily,
                                  color: _tabController.index == 1
                                      ? AppTheme.incomeColor
                                      : Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: isUrdu
                        ? 'ٹھیکہ یا پارٹی تلاش کریں'
                        : 'Search contracts or parties',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.clear),
                          ),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterChip(
                        label: isUrdu ? 'سب' : 'All',
                        selected: _directionFilter == 'all',
                        onSelected: () =>
                            setState(() => _directionFilter = 'all'),
                      ),
                      _filterChip(
                        label: isUrdu ? 'ٹھیکہ لیا' : 'Incoming',
                        selected: _directionFilter == 'incoming',
                        onSelected: () =>
                            setState(() => _directionFilter = 'incoming'),
                      ),
                      _filterChip(
                        label: isUrdu ? 'ٹھیکہ دیا' : 'Outgoing',
                        selected: _directionFilter == 'outgoing',
                        onSelected: () =>
                            setState(() => _directionFilter = 'outgoing'),
                      ),
                      FilterChip(
                        label: UrduAwareText(isUrdu ? 'تاخیر شدہ' : 'Overdue'),
                        selected: _overdueOnly,
                        onSelected: (selected) =>
                            setState(() => _overdueOnly = selected),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.slateColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _summaryAmount(
                          isUrdu ? 'وصول طلب' : 'Receivable',
                          receivable,
                          AppTheme.incomeColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _summaryAmount(
                          isUrdu ? 'واجب الادا' : 'Payable',
                          payable,
                          AppTheme.expenseColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: contractService.isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                            color: AppTheme.themeColor))
                    : TabBarView(
                        controller: _tabController,
                        children: [
                          _buildContractsList(
                              ongoingContracts, isUrdu, fontFamily),
                          _buildContractsList(
                              completedContracts, isUrdu, fontFamily),
                        ],
                      ),
              ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'contractsAdd',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const AddEditContractScreen(),
              ),
            );
          },
          backgroundColor: AppTheme.slateColor,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_rounded, color: Colors.white),
          label: UrduAwareText(
            isUrdu ? 'نیا ٹھیکہ' : 'New Contract',
            style: TextStyle(
              fontFamily: fontFamily,
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) =>
      Padding(
        padding: const EdgeInsets.only(right: 6),
        child: ChoiceChip(
          label: UrduAwareText(label),
          selected: selected,
          onSelected: (_) => onSelected(),
          selectedColor: AppTheme.themeColor.withValues(alpha: 0.18),
          labelStyle: TextStyle(
            color: selected ? AppTheme.themeColor : AppTheme.darkColor,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _summaryAmount(String label, double amount, Color color) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UrduAwareText(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          UrduAwareText(
            Formatters.formatAmountWithCurrency(amount),
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      );

  Widget _buildContractsList(
      List<ContractModel> list, bool isUrdu, String? fontFamily) {
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: AppTheme.themeColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(26),
              ),
              child: Icon(PhosphorIcons.fileText(),
                  size: 40, color: AppTheme.themeColor),
            ),
            const SizedBox(height: 16),
            UrduAwareText(
              isUrdu ? 'کوئی ٹھیکہ موجود نہیں' : 'No contracts found',
              style: TextStyle(
                fontFamily: fontFamily,
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    final dbService = Provider.of<DatabaseService>(context, listen: false);

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: list.length,
      itemBuilder: (context, i) {
        final contract = list[i];
        final pendingMilestones = contract.milestones
            .where((milestone) =>
                !milestone.isCompleted && milestone.dueDate != null)
            .toList()
          ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
        final nextMilestone =
            pendingMilestones.isEmpty ? null : pendingMilestones.first;
        final isDeadlineOverdue = _hasOverdueDeadline(contract);
        final partyAccount = dbService.getAccount(contract.partyId);
        final progress = contract.totalAmount > 0
            ? (contract.totalPaid / contract.totalAmount).clamp(0.0, 1.0)
            : 0.0;

        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ContractDetailScreen(contractId: contract.id),
              ),
            );
          },
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.slateColor,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.slateColor.withValues(alpha: 0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ProfileInfoWidget(
                  name: contract.partyName.isNotEmpty
                      ? contract.partyName
                      : (isUrdu ? 'کوئی پارٹی نہیں' : 'No party'),
                  phone: partyAccount?.phone ?? '',
                  profileImage: partyAccount?.profileImage,
                  category: (partyAccount?.profession?.trim().isNotEmpty == true
                          ? partyAccount!.profession!.trim()
                          : partyAccount?.category) ??
                      (contract.isIncoming
                          ? (isUrdu ? 'مالک / کلائنٹ' : 'Client')
                          : (isUrdu ? 'ٹھیکیدار' : 'Contractor')),
                  address: partyAccount?.address ?? '',
                  isCategoryInline: true,
                  textColor: Colors.white,
                  subtitleColor: Colors.white70,
                  categoryColor: Colors.white,
                  customSize: 40,
                  borderRadius: 8,
                  suffix: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.4),
                      ),
                    ),
                    child: UrduAwareText(
                      contract.isIncoming
                          ? (isUrdu ? 'ٹھیکہ لیا' : 'Incoming')
                          : (isUrdu ? 'ٹھیکہ دیا' : 'Outgoing'),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                UrduAwareText(
                  contract.title,
                  style: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                if (contract.dueDate != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        PhosphorIcons.clock(),
                        size: 13,
                        color: isDeadlineOverdue
                            ? const Color(0xFFFFB4AB)
                            : Colors.white70,
                      ),
                      const SizedBox(width: 4),
                      UrduAwareText(
                        contract.isOverdue
                            ? (isUrdu
                                ? 'تاخیر شدہ · ${Formatters.formatDate(contract.dueDate)}'
                                : 'Overdue · ${Formatters.formatDate(contract.dueDate)}')
                            : (isUrdu
                                ? 'آخری تاریخ · ${Formatters.formatDate(contract.dueDate)}'
                                : 'Due · ${Formatters.formatDate(contract.dueDate)}'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDeadlineOverdue
                              ? const Color(0xFFFFB4AB)
                              : Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ],
                if (nextMilestone != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        PhosphorIcons.flag(),
                        size: 13,
                        color: nextMilestone.isOverdue
                            ? const Color(0xFFFFB4AB)
                            : Colors.white70,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: UrduAwareText(
                          '${isUrdu ? 'اگلا مرحلہ' : 'Milestone'}: '
                          '${nextMilestone.title} · '
                          '${Formatters.formatDate(nextMilestone.dueDate)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: nextMilestone.isOverdue
                                ? const Color(0xFFFFB4AB)
                                : Colors.white70,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                if (contract.isOpenAmount && contract.totalAmount <= 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: UrduAwareText(
                      isUrdu ? 'بعد میں طے (کھلا کام)' : 'Open Amount',
                      style: TextStyle(
                        fontFamily: fontFamily,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  )
                else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        child: UrduAwareText(
                          Formatters.formatAmountWithCurrency(
                              contract.totalAmount),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                      if (contract.isOpenAmount) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: UrduAwareText(
                            isUrdu ? 'تخمینہ' : 'Estimate',
                            style: TextStyle(
                              fontFamily: fontFamily,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 7,
                      backgroundColor: Colors.white30,
                      valueColor: const AlwaysStoppedAnimation(Colors.white),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: UrduAwareText(
                        isUrdu
                            ? 'ادا شدہ: ${Formatters.formatAmountWithCurrency(contract.totalPaid)}'
                            : 'Paid: ${Formatters.formatAmountWithCurrency(contract.totalPaid)}',
                        style: TextStyle(
                          fontFamily: fontFamily,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white.withValues(alpha: 0.95),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    UrduAwareText(
                      contract.isOpenAmount && contract.totalAmount <= 0
                          ? (isUrdu ? 'رقم طے نہیں' : 'Open')
                          : (contract.isOpenAmount &&
                                  contract.totalPaid > contract.totalAmount)
                              ? (isUrdu
                                  ? 'اضافی: ${Formatters.formatAmountWithCurrency(contract.totalPaid - contract.totalAmount)}'
                                  : 'Extra: ${Formatters.formatAmountWithCurrency(contract.totalPaid - contract.totalAmount)}')
                              : (isUrdu
                                  ? 'بقیہ: ${Formatters.formatAmountWithCurrency(contract.remainingBalance)}'
                                  : 'Due: ${Formatters.formatAmountWithCurrency(contract.remainingBalance)}'),
                      style: TextStyle(
                        fontFamily: fontFamily,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white.withValues(alpha: 0.95),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
