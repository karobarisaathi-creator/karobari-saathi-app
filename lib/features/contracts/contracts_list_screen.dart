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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;
    final contractService = Provider.of<ContractService>(context);
    final contracts = List<ContractModel>.from(contractService.contracts)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final ongoingContracts =
        contracts.where((c) => c.status != 'completed').toList();
    final completedContracts =
        contracts.where((c) => c.status == 'completed').toList();

    return Directionality(
      textDirection: languageService.textDirection,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: ScreenAppBar(
          title: isUrdu ? 'ٹھیکے' : 'Contracts',
          isUrdu: isUrdu,
          showBackButton: false,
          actions: [
            TextButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const AddEditContractScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.add_rounded,
                  size: 16, color: AppTheme.themeColor),
              label: UrduAwareText(
                isUrdu ? 'نیا ٹھیکہ' : 'New Contract',
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.themeColor,
                ),
              ),
              style: TextButton.styleFrom(
                backgroundColor:
                    Color.lerp(AppTheme.backgroundColor, Colors.white, 0.42),
                side: BorderSide(
                  color: AppTheme.inputBorder.withValues(alpha: 0.24),
                  width: 0.8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // 1. Sliding Button Toggle Strip (Ongoing / Completed)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _tabController.animateTo(0),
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
                                            .withValues(alpha: 0.08),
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
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: fontFamily,
                                  color: _tabController.index == 0
                                      ? AppTheme.themeColor
                                      : AppTheme.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _tabController.animateTo(1),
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
                                            .withValues(alpha: 0.08),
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
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: fontFamily,
                                  color: _tabController.index == 1
                                      ? AppTheme.incomeColor
                                      : AppTheme.textSecondary,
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

              // 2. Tab Bar View (Contracts List)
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
      ),
    );
  }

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
        final isDeadlineOverdue =
            contract.isOverdue || contract.milestones.any((m) => m.isOverdue);
        final partyAccount = dbService.getAccount(contract.partyId);
        final progress = contract.totalAmount > 0
            ? (contract.totalPaid / contract.totalAmount).clamp(0.0, 1.0)
            : 0.0;
        final progressPercent = (progress * 100).toInt();

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        ContractDetailScreen(contractId: contract.id),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Row: Party Info & Incoming/Outgoing Pill Badge
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ProfileInfoWidget(
                            name: contract.partyName.isNotEmpty
                                ? contract.partyName
                                : (isUrdu ? 'کوئی پارٹی نہیں' : 'No party'),
                            phone: partyAccount?.phone ?? '',
                            profileImage: partyAccount?.profileImage,
                            category:
                                (partyAccount?.profession?.trim().isNotEmpty ==
                                            true
                                        ? partyAccount!.profession!.trim()
                                        : partyAccount?.category) ??
                                    (contract.isIncoming
                                        ? (isUrdu ? 'مالک / کلائنٹ' : 'Client')
                                        : (isUrdu ? 'ٹھیکیدار' : 'Contractor')),
                            address: partyAccount?.address ?? '',
                            isCategoryInline: true,
                            textColor: AppTheme.darkColor,
                            subtitleColor: AppTheme.textSecondary,
                            categoryColor: AppTheme.themeColor,
                            customSize: 42,
                            borderRadius: 12,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: contract.isIncoming
                                ? const Color(0xFFECFDF5)
                                : const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: contract.isIncoming
                                  ? AppTheme.incomeColor.withValues(alpha: 0.25)
                                  : AppTheme.themeColor.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                contract.isIncoming
                                    ? PhosphorIcons.arrowDownLeft(
                                        PhosphorIconsStyle.bold)
                                    : PhosphorIcons.arrowUpRight(
                                        PhosphorIconsStyle.bold),
                                size: 13,
                                color: contract.isIncoming
                                    ? AppTheme.incomeColor
                                    : AppTheme.themeColor,
                              ),
                              const SizedBox(width: 4),
                              UrduAwareText(
                                contract.isIncoming
                                    ? (isUrdu ? 'ٹھیکہ لیا' : 'Incoming')
                                    : (isUrdu ? 'ٹھیکہ دیا' : 'Outgoing'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: fontFamily,
                                  color: contract.isIncoming
                                      ? AppTheme.incomeColor
                                      : AppTheme.themeColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Contract Title & Due Date Row
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: UrduAwareText(
                            contract.title,
                            style: TextStyle(
                              fontFamily: fontFamily,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.darkColor,
                              height: 1.25,
                            ),
                          ),
                        ),
                        if (contract.dueDate != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: isDeadlineOverdue
                                  ? const Color(0xFFFEF2F2)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  PhosphorIcons.clock(PhosphorIconsStyle.bold),
                                  size: 12,
                                  color: isDeadlineOverdue
                                      ? AppTheme.expenseColor
                                      : AppTheme.textSecondary,
                                ),
                                const SizedBox(width: 4),
                                UrduAwareText(
                                  contract.isOverdue
                                      ? (isUrdu
                                          ? 'تاخیر: ${Formatters.formatDate(contract.dueDate)}'
                                          : 'Overdue: ${Formatters.formatDate(contract.dueDate)}')
                                      : (isUrdu
                                          ? 'آخری تاریخ: ${Formatters.formatDate(contract.dueDate)}'
                                          : 'Due: ${Formatters.formatDate(contract.dueDate)}'),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDeadlineOverdue
                                        ? AppTheme.expenseColor
                                        : AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),

                    if (nextMilestone != null ||
                        contract.milestones.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      // Info Meta Badges (Next Milestone / Completed Tag)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (nextMilestone != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: nextMilestone.isOverdue
                                    ? const Color(0xFFFEF2F2)
                                    : const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    PhosphorIcons.flag(PhosphorIconsStyle.bold),
                                    size: 12,
                                    color: nextMilestone.isOverdue
                                        ? AppTheme.expenseColor
                                        : AppTheme.themeColor,
                                  ),
                                  const SizedBox(width: 4),
                                  UrduAwareText(
                                    '${isUrdu ? 'مرحلہ' : 'Milestone'}: ${nextMilestone.title}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: nextMilestone.isOverdue
                                          ? AppTheme.expenseColor
                                          : AppTheme.themeColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (contract.milestones.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(8),
                                border:
                                    Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    PhosphorIcons.checkCircle(
                                        PhosphorIconsStyle.bold),
                                    size: 12,
                                    color: AppTheme.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  UrduAwareText(
                                    '${contract.milestonesCompleted}/${contract.milestones.length} ${isUrdu ? 'مراحل' : 'Milestones'}',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 12),

                    // Financial Container Card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFEDF2F7)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (contract.isOpenAmount &&
                              contract.totalAmount <= 0)
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppTheme.themeColor
                                        .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: UrduAwareText(
                                    isUrdu
                                        ? 'بعد میں طے (کھلا کام)'
                                        : 'Open Amount',
                                    style: TextStyle(
                                      fontFamily: fontFamily,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.themeColor,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            // Amount Row
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Row(
                                  children: [
                                    UrduAwareText(
                                      Formatters.formatAmountWithCurrency(
                                          contract.totalAmount),
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        color: AppTheme.darkColor,
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                                    if (contract.isOpenAmount) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.themeColor
                                              .withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: UrduAwareText(
                                          isUrdu ? 'تخمینہ' : 'Estimate',
                                          style: TextStyle(
                                            fontFamily: fontFamily,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.themeColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),

                                // Progress Percentage Pill
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: (contract.isIncoming
                                            ? AppTheme.incomeColor
                                            : AppTheme.themeColor)
                                        .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '$progressPercent%',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      color: contract.isIncoming
                                          ? AppTheme.incomeColor
                                          : AppTheme.themeColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 8),

                            // Progress Bar
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 7,
                                backgroundColor: const Color(0xFFE2E8F0),
                                valueColor: AlwaysStoppedAnimation(
                                  contract.isIncoming
                                      ? AppTheme.incomeColor
                                      : AppTheme.themeColor,
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: 10),

                          // Paid & Due Row
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: AppTheme.incomeColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  UrduAwareText(
                                    isUrdu
                                        ? 'ادا شدہ: ${Formatters.formatAmountWithCurrency(contract.totalPaid)}'
                                        : 'Paid: ${Formatters.formatAmountWithCurrency(contract.totalPaid)}',
                                    style: TextStyle(
                                      fontFamily: fontFamily,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.incomeColor,
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: AppTheme.expenseColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  UrduAwareText(
                                    contract.isOpenAmount &&
                                            contract.totalAmount <= 0
                                        ? (isUrdu ? 'رقم طے نہیں' : 'Open')
                                        : (contract.isOpenAmount &&
                                                contract.totalPaid >
                                                    contract.totalAmount)
                                            ? (isUrdu
                                                ? 'اضافی: ${Formatters.formatAmountWithCurrency(contract.totalPaid - contract.totalAmount)}'
                                                : 'Extra: ${Formatters.formatAmountWithCurrency(contract.totalPaid - contract.totalAmount)}')
                                            : (isUrdu
                                                ? 'بقیہ: ${Formatters.formatAmountWithCurrency(contract.remainingBalance)}'
                                                : 'Due: ${Formatters.formatAmountWithCurrency(contract.remainingBalance)}'),
                                    style: TextStyle(
                                      fontFamily: fontFamily,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.expenseColor,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
