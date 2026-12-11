import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/contract_model.dart';
import 'package:account_app/core/models/worker_payroll_model.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/worker_payroll_service.dart';
import 'package:account_app/core/services/notification_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/core/widgets/app_button.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/widgets/profile_info_widget.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/features/accounts/add_transaction_screen.dart';

class WorkerAttendanceScreen extends StatefulWidget {
  final Account worker;

  const WorkerAttendanceScreen({super.key, required this.worker});

  @override
  State<WorkerAttendanceScreen> createState() => _WorkerAttendanceScreenState();
}

class _WorkerAttendanceScreenState extends State<WorkerAttendanceScreen> {
  DateTime _selectedDate = DateTime.now();
  WorkerPayrollPeriod _period = WorkerPayrollPeriod.monthly;
  int _historyMonthsCount = 1;
  bool _isSaving = false;
  bool _ledgerReconcileStarted = false;
  bool _attendanceInputsInitialized = false;
  final TextEditingController _hoursWorkedController = TextEditingController();
  final TextEditingController _overtimeHoursController =
      TextEditingController();
  final TextEditingController _quantityProducedController =
      TextEditingController();
  final TextEditingController _attendanceNoteController =
      TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_attendanceInputsInitialized) {
      _attendanceInputsInitialized = true;
      _loadAttendanceInputs();
    }
    if (_ledgerReconcileStarted) return;
    _ledgerReconcileStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reconcileLedger();
    });
  }

  @override
  void dispose() {
    _hoursWorkedController.dispose();
    _overtimeHoursController.dispose();
    _quantityProducedController.dispose();
    _attendanceNoteController.dispose();
    super.dispose();
  }

  void _loadAttendanceInputs() {
    final record = Provider.of<WorkerPayrollService>(context, listen: false)
        .getAttendance(widget.worker.id, _selectedDate);
    _pendingStatus = record?.status;
    _hoursWorkedController.text = record?.hoursWorked.toString() ?? '';
    _overtimeHoursController.text = record?.overtimeHours.toString() ?? '';
    _quantityProducedController.text =
        record?.quantityProduced.toString() ?? '';
    _attendanceNoteController.text = record?.note ?? '';
  }

  Future<void> _reconcileLedger() async {
    try {
      await Provider.of<WorkerPayrollService>(context, listen: false)
          .reconcileWorkerLedger(
        workerId: widget.worker.id,
        databaseService: Provider.of<DatabaseService>(context, listen: false),
        contractService: Provider.of<ContractService>(context, listen: false),
      );
    } catch (error) {
      if (!mounted) return;
      AppToast.error(
        context,
        Provider.of<LanguageService>(context, listen: false).isUrdu
            ? 'اجرت کھاتے میں درج نہیں ہو سکی'
            : 'Could not sync earned wages to the worker ledger',
        subtitle: error.toString(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = Provider.of<LanguageService>(context);
    final isUrdu = language.isUrdu;
    final service = Provider.of<WorkerPayrollService>(context);
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;
    final topPadding = MediaQuery.of(context).padding.top;

    final workerAttendance = service.getAttendanceForWorker(widget.worker.id);
    final workerRates = service.getRatesForWorker(widget.worker.id);
    final workerPayments = service.getPaymentsForWorker(widget.worker.id);
    final presentDays = workerAttendance.fold<double>(
      0,
      (total, record) =>
          total +
          (record.status == WorkerAttendanceStatus.present
              ? 1
              : record.status == WorkerAttendanceStatus.halfDay
                  ? 0.5
                  : 0),
    );
    final allTimeAdjustments =
        service.getAdjustmentsForWorker(widget.worker.id);
    final allTimeEarned = WorkerPayrollCalculator.totalEarned(
          workerAttendance,
          workerRates,
        ) +
        _adjustmentTotal(
          allTimeAdjustments,
          WorkerPayrollAdjustmentType.fixedWork,
        ) -
        _adjustmentTotal(
          allTimeAdjustments,
          WorkerPayrollAdjustmentType.deduction,
        );
    final allTimePaid = workerPayments
        .where((payment) => payment.type != WorkerWagePaymentType.bonus)
        .fold(0.0, (total, payment) => total + payment.amount);
    final outstanding = allTimeEarned - allTimePaid;
    final rate = service.getRateForDate(widget.worker.id, _selectedDate);

    return Directionality(
      textDirection: language.textDirection,
      child: Scaffold(
        backgroundColor: AppTheme.headerCardBg,
        body: Column(
          children: [
            // 1. Top Edge-to-Edge Header
            Container(
              color: AppTheme.headerCardBg,
              padding: EdgeInsets.fromLTRB(8, topPadding + 4, 8, 6),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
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
                              isUrdu
                                  ? 'حاضری اور اجرت'
                                  : 'Attendance & Payroll',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                fontFamily: fontFamily,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: isUrdu
                                ? 'اجرت کی شرح مقرر کریں'
                                : 'Set wage rate',
                            icon: Icon(
                              PhosphorIcons.sliders(PhosphorIconsStyle.bold),
                              size: 20,
                            ),
                            onPressed: () =>
                                _showWageRateDialog(service, rate, isUrdu),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _workerHeader(
                    service: service,
                    rate: rate,
                    isUrdu: isUrdu,
                    periodEarned: allTimeEarned,
                    periodPaid: allTimePaid,
                    outstanding: outstanding,
                    presentDays: presentDays,
                  ),
                ],
              ),
            ),

            // 2. Bottom Content Body with Rounded Top Corners overlapping header
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.backgroundColor,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                  child: service.isLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                              color: AppTheme.headerCardBg))
                      : _buildContent(service, isUrdu),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _workInput({
    required TextEditingController controller,
    required String label,
    required ValueChanged<String> onChanged,
    bool isNumeric = true,
  }) =>
      SizedBox(
        height: 46,
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          keyboardType: isNumeric
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          decoration: InputDecoration(
            labelText: label,
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            fillColor: Colors.white,
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              borderSide: BorderSide(color: AppTheme.themeColor, width: 1.5),
            ),
          ),
        ),
      );

  double? _parseWorkAmount(String value) {
    if (value.trim().isEmpty) return 0;
    final amount = Formatters.tryParseAmount(value, allowDecimals: true) ??
        double.tryParse(value);
    if (amount == null || !amount.isFinite || amount < 0) return null;
    return amount;
  }

  Widget _buildContent(WorkerPayrollService service, bool isUrdu) {
    final dateRecord = service.getAttendance(widget.worker.id, _selectedDate);
    final rate = service.getRateForDate(widget.worker.id, _selectedDate);
    final workerAttendance = service.getAttendanceForWorker(widget.worker.id);
    final workerRates = service.getRatesForWorker(widget.worker.id);
    final workerPayments = service.getPaymentsForWorker(widget.worker.id);
    final historyEnd = DateTime(_selectedDate.year, _selectedDate.month + 1, 0);
    final historyStart = DateTime(
        _selectedDate.year, _selectedDate.month - (_historyMonthsCount - 1), 1);
    final historyAttendance = workerAttendance
        .where((record) => _withinRange(record.date, historyStart, historyEnd))
        .toList();
    final historyPayments = workerPayments
        .where(
            (payment) => _withinRange(payment.date, historyStart, historyEnd))
        .toList();
    final historyAdjustments = service
        .getAdjustmentsForWorker(widget.worker.id)
        .where((entry) => _withinRange(entry.date, historyStart, historyEnd))
        .toList();

    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        _sectionCard(
          title: isUrdu ? 'روزانہ حاضری' : 'Daily attendance',
          icon: PhosphorIcons.calendarCheck(),
          child: Column(
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _changeDate(-1),
                        icon: Icon(
                          PhosphorIcons.caretLeft(PhosphorIconsStyle.bold),
                          size: 16,
                          color: AppTheme.darkColor,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.all(6),
                          minimumSize: const Size(32, 32),
                        ),
                      ),
                      InkWell(
                        onTap: _pickDate,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                PhosphorIcons.calendarBlank(
                                    PhosphorIconsStyle.bold),
                                size: 18,
                                color: AppTheme.themeColor,
                              ),
                              const SizedBox(width: 8),
                              UrduAwareText(
                                Formatters.formatDate(_selectedDate),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  fontFamily: isUrdu ? 'NooriNastaleeq' : null,
                                  color: AppTheme.darkColor,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                PhosphorIcons.caretDown(
                                    PhosphorIconsStyle.bold),
                                size: 14,
                                color: Colors.grey.shade600,
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: _selectedDate.isBefore(DateTime.now()) &&
                                !_sameDay(_selectedDate, DateTime.now())
                            ? () => _changeDate(1)
                            : null,
                        icon: Icon(
                          PhosphorIcons.caretRight(PhosphorIconsStyle.bold),
                          size: 16,
                          color: _selectedDate.isBefore(DateTime.now()) &&
                                  !_sameDay(_selectedDate, DateTime.now())
                              ? AppTheme.darkColor
                              : Colors.grey.shade400,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor:
                              _selectedDate.isBefore(DateTime.now()) &&
                                      !_sameDay(_selectedDate, DateTime.now())
                                  ? Colors.white
                                  : Colors.grey.shade200,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.all(6),
                          minimumSize: const Size(32, 32),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: DropdownButtonFormField<WorkerAttendanceStatus>(
                        initialValue: _pendingStatus ??
                            dateRecord?.status ??
                            WorkerAttendanceStatus.present,
                        dropdownColor: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        elevation: 4,
                        icon: Icon(
                          PhosphorIcons.caretDown(),
                          color: AppTheme.themeColor,
                          size: 16,
                        ),
                        style: TextStyle(
                          color: AppTheme.darkColor,
                          fontFamily: isUrdu ? 'NooriNastaleeq' : '',
                          fontSize: 13.5,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 10),
                          fillColor: Colors.white,
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.0),
                            borderSide: BorderSide(color: Colors.grey[300]!),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.0),
                            borderSide: BorderSide(color: Colors.grey[300]!),
                          ),
                          focusedBorder: const OutlineInputBorder(
                            borderRadius:
                                BorderRadius.all(Radius.circular(12.0)),
                            borderSide: BorderSide(
                                color: AppTheme.themeColor, width: 1.5),
                          ),
                        ),
                        items: WorkerAttendanceStatus.values
                            .map(
                              (status) => DropdownMenuItem(
                                value: status,
                                child: Row(
                                  children: [
                                    Icon(
                                      _statusIcon(status),
                                      size: 16,
                                      color: _statusColor(status),
                                    ),
                                    const SizedBox(width: 6),
                                    UrduAwareText(
                                      _attendanceStatusLabel(status, isUrdu),
                                      style: TextStyle(
                                        fontFamily:
                                            isUrdu ? 'NooriNastaleeq' : '',
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.darkColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (status) {
                          if (status != null) {
                            setState(() => _pendingStatus = status);
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: AppButton(
                        text: isUrdu ? 'حاضری محفوظ کریں' : 'Save Attendance',
                        icon: PhosphorIcons.floppyDisk(),
                        size: AppButtonSize.large,
                        isFullWidth: true,
                        color: AppTheme.slateColor,
                        isLoading: _isSaving,
                        onPressed: !_hasAttendanceChanged(dateRecord)
                            ? null
                            : () => _saveAttendance(
                                  service,
                                  _pendingStatus ?? dateRecord!.status,
                                  isUrdu,
                                ),
                      ),
                    ),
                  ),
                ],
              ),
              if (rate?.type == WorkerWageType.hourly) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _workInput(
                        controller: _hoursWorkedController,
                        label: isUrdu ? 'کام کے گھنٹے' : 'Regular hours',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _workInput(
                        controller: _overtimeHoursController,
                        label: isUrdu ? 'اوورٹائم گھنٹے' : 'Overtime hours',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ],
              if (rate?.type == WorkerWageType.pieceRate ||
                  rate?.type == WorkerWageType.fixedWork) ...[
                const SizedBox(height: 8),
                _workInput(
                  controller: _quantityProducedController,
                  label:
                      '${isUrdu ? 'مکمل مقدار' : 'Completed quantity'} (${rate?.pieceUnit ?? 'piece'})',
                  onChanged: (_) => setState(() {}),
                ),
              ],
              if (rate == null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: UrduAwareText(
                    isUrdu
                        ? 'اجرت کا حساب شروع کرنے کے لیے پہلے شرح مقرر کریں'
                        : 'Set a wage rate to calculate earnings',
                    style: const TextStyle(
                        fontSize: 11, color: AppTheme.textSecondary),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _historySection(
          isUrdu: isUrdu,
          service: service,
          attendance: historyAttendance,
          payments: historyPayments,
          adjustments: historyAdjustments,
          rates: workerRates,
          rangeStart: historyStart,
          rangeEnd: historyEnd,
        ),
      ],
    );
  }

  Widget _workerHeader({
    required WorkerPayrollService service,
    required WorkerWageRate? rate,
    required bool isUrdu,
    required double periodEarned,
    required double periodPaid,
    required double outstanding,
    required double presentDays,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.headerCardBg,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileInfoWidget(
              name: widget.worker.name,
              phone: widget.worker.phone,
              profileImage: widget.worker.profileImage,
              category: widget.worker.profession?.trim().isNotEmpty == true
                  ? widget.worker.profession!.trim()
                  : widget.worker.category,
              address: widget.worker.address,
              isLarge: false,
              isCategoryInline: true,
              isVerticalCategory: false,
              verticalSpacing: 2.0,
              phoneVerticalSpacing: 2.0,
              textColor: Colors.white,
              subtitleColor: Colors.white70,
              addressColor: Colors.white70,
              categoryColor: Colors.white,
              customSize: 36,
              borderRadius: 8,
            ),
            const Divider(color: Colors.white24, height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      UrduAwareText(
                        isUrdu ? 'اجرت کی شرح' : 'Wage rate',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      UrduAwareText(
                        rate == null
                            ? (isUrdu ? 'اجرت مقرر نہیں' : 'No wage rate set')
                            : '${Formatters.formatAmountWithCurrency(rate.amount)} / ${_rateLabel(rate.type, isUrdu)}${rate.type == WorkerWageType.pieceRate || rate.type == WorkerWageType.fixedWork ? ' (${rate.pieceUnit})' : ''}${rate.type == WorkerWageType.hourly ? ' · ${rate.overtimeMultiplier}x OT' : ''} • ${isUrdu ? 'لاگو از' : 'From'} ${Formatters.formatDate(rate.effectiveFrom)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 38,
                  width: 1,
                  color: Colors.white24,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                ),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      UrduAwareText(
                        isUrdu ? 'کل حاضری' : 'Total attendance',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                      ),
                      const SizedBox(height: 2),
                      UrduAwareText(
                        presentDays == presentDays.roundToDouble()
                            ? presentDays.toStringAsFixed(0)
                            : presentDays.toStringAsFixed(1),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(color: Colors.white24, height: 20),
            Row(
              children: [
                Expanded(
                  child: _headerMetricItem(
                    title: isUrdu ? 'واجب اجرت' : 'Earned',
                    value: Formatters.formatAmountWithCurrency(periodEarned),
                  ),
                ),
                Container(
                  height: 30,
                  width: 1,
                  color: Colors.white24,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                ),
                Expanded(
                  child: _headerMetricItem(
                    title: isUrdu ? 'ادا شدہ' : 'Paid',
                    value: Formatters.formatAmountWithCurrency(periodPaid),
                  ),
                ),
                Container(
                  height: 30,
                  width: 1,
                  color: Colors.white24,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                ),
                Expanded(
                  child: _headerMetricItem(
                    title: outstanding < 0
                        ? (isUrdu ? 'کل ایڈوانس' : 'Total advance')
                        : (isUrdu ? 'کل بقایا' : 'Total due'),
                    value:
                        Formatters.formatAmountWithCurrency(outstanding.abs()),
                  ),
                ),
              ],
            ),
            const Divider(color: Colors.white24, height: 20),
            AppButton(
              text: isUrdu ? 'کٹوتی / اندراج' : 'Deduction / Entry',
              icon: PhosphorIcons.plusCircle(),
              size: AppButtonSize.small,
              variant: AppButtonVariant.outlined,
              borderColor: Colors.white,
              textColor: Colors.black,
              isFullWidth: true,
              onPressed: () => _openPayrollAdjustmentScreen(),
            ),
          ],
        ),
      );

  Widget _headerMetricItem({
    required String title,
    required String value,
  }) =>
      Column(
        children: [
          UrduAwareText(
            title,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          UrduAwareText(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      );

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Widget child,
    String? trailingText,
  }) =>
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppTheme.lightColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFD1D5DB)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 18, color: AppTheme.slateColor),
                    const SizedBox(width: 8),
                    UrduAwareText(
                      title,
                      style: const TextStyle(
                        color: AppTheme.darkColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                if (trailingText != null)
                  UrduAwareText(
                    trailingText,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );

  Widget _attendanceChoice(
    String title,
    WorkerAttendanceStatus choice,
    WorkerAttendanceStatus? selected,
  ) {
    final isSelected = choice == selected;
    final color = switch (choice) {
      WorkerAttendanceStatus.present => AppTheme.incomeColor,
      WorkerAttendanceStatus.halfDay => AppTheme.themeColor,
      WorkerAttendanceStatus.paidLeave => AppTheme.slateColor,
      WorkerAttendanceStatus.unpaidLeave => AppTheme.textSecondary,
      WorkerAttendanceStatus.absent => AppTheme.expenseColor,
    };
    return AppButton(
      text: title,
      icon: switch (choice) {
        WorkerAttendanceStatus.present => PhosphorIcons.checkCircle(),
        WorkerAttendanceStatus.halfDay => PhosphorIcons.clock(),
        WorkerAttendanceStatus.paidLeave => PhosphorIcons.calendarCheck(),
        WorkerAttendanceStatus.unpaidLeave => PhosphorIcons.calendarX(),
        WorkerAttendanceStatus.absent => PhosphorIcons.xCircle(),
      },
      variant:
          isSelected ? AppButtonVariant.primary : AppButtonVariant.outlined,
      size: AppButtonSize.small,
      isFullWidth: true,
      color: color,
      onPressed: () => setState(() {
        _pendingStatus = choice;
      }),
    );
  }

  String _attendanceStatusLabel(
    WorkerAttendanceStatus status,
    bool isUrdu,
  ) {
    switch (status) {
      case WorkerAttendanceStatus.present:
        return isUrdu ? 'حاضر' : 'Present';
      case WorkerAttendanceStatus.halfDay:
        return isUrdu ? 'آدھا دن' : 'Half day';
      case WorkerAttendanceStatus.paidLeave:
        return isUrdu ? 'تنخواہ والی چھٹی' : 'Paid leave';
      case WorkerAttendanceStatus.unpaidLeave:
        return isUrdu ? 'بغیر تنخواہ چھٹی' : 'Unpaid leave';
      case WorkerAttendanceStatus.absent:
        return isUrdu ? 'غیر حاضر' : 'Absent';
    }
  }

  IconData _statusIcon(WorkerAttendanceStatus status) {
    switch (status) {
      case WorkerAttendanceStatus.present:
        return PhosphorIcons.checkCircle(PhosphorIconsStyle.fill);
      case WorkerAttendanceStatus.halfDay:
        return PhosphorIcons.clock(PhosphorIconsStyle.fill);
      case WorkerAttendanceStatus.paidLeave:
        return PhosphorIcons.sun(PhosphorIconsStyle.fill);
      case WorkerAttendanceStatus.unpaidLeave:
        return PhosphorIcons.prohibit(PhosphorIconsStyle.fill);
      case WorkerAttendanceStatus.absent:
        return PhosphorIcons.xCircle(PhosphorIconsStyle.fill);
    }
  }

  Color _statusColor(WorkerAttendanceStatus status) {
    switch (status) {
      case WorkerAttendanceStatus.present:
        return AppTheme.incomeColor;
      case WorkerAttendanceStatus.halfDay:
        return AppTheme.verifiedGold;
      case WorkerAttendanceStatus.paidLeave:
        return Colors.blue;
      case WorkerAttendanceStatus.unpaidLeave:
        return Colors.orange;
      case WorkerAttendanceStatus.absent:
        return AppTheme.expenseColor;
    }
  }

  WorkerAttendanceStatus? _pendingStatus;

  bool _hasAttendanceChanged(WorkerAttendanceRecord? dateRecord) {
    if (dateRecord == null) return _pendingStatus != null;
    final hours = _parseWorkAmount(_hoursWorkedController.text);
    final overtime = _parseWorkAmount(_overtimeHoursController.text);
    final quantity = _parseWorkAmount(_quantityProducedController.text);
    return (_pendingStatus != null && _pendingStatus != dateRecord.status) ||
        hours == null ||
        overtime == null ||
        quantity == null ||
        hours != dateRecord.hoursWorked ||
        overtime != dateRecord.overtimeHours ||
        quantity != dateRecord.quantityProduced ||
        _attendanceNoteController.text.trim() != dateRecord.note;
  }

  Future<void> _saveAttendance(
    WorkerPayrollService service,
    WorkerAttendanceStatus initialStatus,
    bool isUrdu,
  ) async {
    final hours = _parseWorkAmount(_hoursWorkedController.text);
    final overtime = _parseWorkAmount(_overtimeHoursController.text);
    final quantity = _parseWorkAmount(_quantityProducedController.text);
    if (hours == null || overtime == null || quantity == null) {
      AppToast.warning(
        context,
        isUrdu
            ? 'گھنٹے اور مقدار صفر یا اس سے زیادہ درست عدد ہونے چاہئیں'
            : 'Hours and quantity must be valid non-negative numbers',
      );
      return;
    }
    setState(() => _isSaving = true);
    String? activityFeedError;
    try {
      final status = _pendingStatus ?? initialStatus;
      final isFirstPresentEntry = (status == WorkerAttendanceStatus.present ||
              status == WorkerAttendanceStatus.halfDay) &&
          !service.getAttendanceForWorker(widget.worker.id).any((record) =>
              record.status == WorkerAttendanceStatus.present ||
              record.status == WorkerAttendanceStatus.halfDay);
      final agreedRate =
          service.getRateForDate(widget.worker.id, _selectedDate);
      await service.saveAttendance(
        workerId: widget.worker.id,
        date: _selectedDate,
        status: status,
        hoursWorked: hours,
        overtimeHours: overtime,
        quantityProduced: quantity,
        note: _attendanceNoteController.text,
        databaseService: Provider.of<DatabaseService>(context, listen: false),
      );
      if (!mounted) return;
      setState(() => _pendingStatus = null);
      if (isFirstPresentEntry && widget.worker.phone.trim().isNotEmpty) {
        try {
          await Provider.of<NotificationService>(context, listen: false)
              .notifyWorkerAssignment(
            workerId: widget.worker.id,
            workerPhoneNumber: widget.worker.phone,
            wageAmount: agreedRate?.amount,
            wageBasis: agreedRate?.type.name,
          );
        } catch (error, stackTrace) {
          activityFeedError = error.toString();
          debugPrint('Worker assignment feed entry could not be saved: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      }
      if (!mounted) return;
      if (activityFeedError == null) {
        AppToast.success(
            context, isUrdu ? 'حاضری محفوظ ہو گئی' : 'Attendance saved');
      } else {
        AppToast.warning(
          context,
          isUrdu
              ? 'حاضری محفوظ؛ مزدور کی ہوم فیڈ اپڈیٹ نہیں ہو سکی'
              : 'Attendance saved; the worker home feed could not be updated',
          subtitle: activityFeedError,
        );
      }
    } catch (error) {
      if (!mounted) return;
      AppToast.error(
        context,
        isUrdu ? 'حاضری محفوظ نہیں ہو سکی' : 'Could not save attendance',
        subtitle: error.toString(),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _historySection({
    required bool isUrdu,
    required WorkerPayrollService service,
    required List<WorkerAttendanceRecord> attendance,
    required List<WorkerWagePayment> payments,
    required List<WorkerPayrollAdjustment> adjustments,
    required List<WorkerWageRate> rates,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    const historyFontSize = 13.5;

    final items = <(DateTime, int, Object)>[];
    for (final record in attendance) {
      items.add((record.date, 0, record));
    }
    for (final payment in payments) {
      items.add((payment.date, 1, payment));
    }
    for (final adjustment in adjustments) {
      items.add((adjustment.date, 2, adjustment));
    }

    items.sort((a, b) => b.$1.compareTo(a.$1));

    return _sectionCard(
      title: isUrdu ? 'ریکارڈ اور ادائیگیاں' : 'Records & payments',
      icon: PhosphorIcons.clockCounterClockwise(),
      trailingText:
          '${Formatters.formatDate(rangeStart)} – ${Formatters.formatDate(rangeEnd)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: UrduAwareText(
                  isUrdu
                      ? 'اس مدت کا کوئی ریکارڈ نہیں'
                      : 'No records for this period',
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            ),
          ...items.map((item) {
            final kind = item.$2;
            final entity = item.$3;

            if (kind == 0) {
              final record = entity as WorkerAttendanceRecord;
              final earned = WorkerPayrollCalculator.earningFor(record, rates);
              final absent = record.status == WorkerAttendanceStatus.absent ||
                  record.status == WorkerAttendanceStatus.unpaidLeave;
              final statusLabel = _attendanceStatusLabel(record.status, isUrdu);
              final dayName = Formatters.getDayName(
                record.date.weekday == 7 ? 1 : record.date.weekday + 1,
                isUrdu: isUrdu,
              );
              final workDetails = [
                if (record.hoursWorked > 0)
                  '${isUrdu ? 'گھنٹے' : 'Hours'}: ${record.hoursWorked}',
                if (record.overtimeHours > 0)
                  '${isUrdu ? 'اوورٹائم' : 'OT'}: ${record.overtimeHours}',
                if (record.quantityProduced > 0)
                  '${isUrdu ? 'مقدار' : 'Qty'}: ${record.quantityProduced}',
                if (record.note.isNotEmpty) record.note,
              ].join(' · ');

              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _statusIcon(record.status),
                  color: _statusColor(record.status),
                ),
                title: UrduAwareText.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$statusLabel  •  $dayName  •  ',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: historyFontSize,
                          color: AppTheme.darkColor,
                        ),
                      ),
                      TextSpan(
                        text: Formatters.formatDate(record.date),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                subtitle: workDetails.isNotEmpty
                    ? UrduAwareText(
                        workDetails,
                        style: const TextStyle(
                          fontSize: historyFontSize,
                          color: AppTheme.textSecondary,
                        ),
                      )
                    : null,
                trailing: UrduAwareText(
                  Formatters.formatAmountWithCurrency(earned),
                  style: TextStyle(
                    fontSize: historyFontSize,
                    color: absent ? AppTheme.textSecondary : AppTheme.darkColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                dense: true,
              );
            } else if (kind == 1) {
              final payment = entity as WorkerWagePayment;
              final paymentType = switch (payment.type) {
                WorkerWagePaymentType.wage => isUrdu ? 'اجرت' : 'Wage',
                WorkerWagePaymentType.advance => isUrdu ? 'ایڈوانس' : 'Advance',
                WorkerWagePaymentType.bonus => isUrdu ? 'بونس' : 'Bonus',
              };
              final hasPaymentNote = payment.note.isNotEmpty;
              final paymentTitleText = payment.note.isEmpty
                  ? (switch (payment.type) {
                      WorkerWagePaymentType.wage =>
                        isUrdu ? 'اجرت کی ادائیگی' : 'Wage payment',
                      WorkerWagePaymentType.advance =>
                        isUrdu ? 'ایڈوانس' : 'Advance',
                      WorkerWagePaymentType.bonus =>
                        isUrdu ? 'بونس کی ادائیگی' : 'Bonus payment',
                    })
                  : payment.note;
              return Material(
                color: Colors.transparent,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  onLongPress: () =>
                      _confirmDeletePayment(service, payment, isUrdu),
                  leading: Icon(
                    PhosphorIcons.handCoins(),
                    color: AppTheme.themeColor,
                  ),
                  title: UrduAwareText.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$paymentTitleText  •  ',
                          style: const TextStyle(
                            fontSize: historyFontSize,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkColor,
                          ),
                        ),
                        TextSpan(
                          text: Formatters.formatDate(payment.date),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  subtitle: hasPaymentNote
                      ? UrduAwareText(
                          paymentType,
                          style: const TextStyle(
                            fontSize: historyFontSize - 1,
                            color: AppTheme.textSecondary,
                          ),
                        )
                      : null,
                  trailing: UrduAwareText(
                    Formatters.formatAmountWithCurrency(payment.amount),
                    style: const TextStyle(
                      fontSize: historyFontSize,
                      color: AppTheme.incomeColor,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  dense: true,
                ),
              );
            } else {
              final adjustment = entity as WorkerPayrollAdjustment;
              final isDeduction =
                  adjustment.type == WorkerPayrollAdjustmentType.deduction;
              final hasAdjustmentNote = adjustment.note.isNotEmpty;
              final adjustmentTitleText = adjustment.note.isNotEmpty
                  ? adjustment.note
                  : _adjustmentTypeLabel(adjustment.type, isUrdu);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  isDeduction
                      ? PhosphorIcons.minusCircle()
                      : PhosphorIcons.plusCircle(),
                  color: isDeduction
                      ? AppTheme.expenseColor
                      : AppTheme.incomeColor,
                ),
                title: UrduAwareText.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$adjustmentTitleText  •  ',
                        style: const TextStyle(
                          fontSize: historyFontSize,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkColor,
                        ),
                      ),
                      TextSpan(
                        text: Formatters.formatDate(adjustment.date),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                subtitle: hasAdjustmentNote
                    ? UrduAwareText(
                        _adjustmentTypeLabel(adjustment.type, isUrdu),
                        style: const TextStyle(
                          fontSize: historyFontSize - 1,
                          color: AppTheme.textSecondary,
                        ),
                      )
                    : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    UrduAwareText(
                      '${isDeduction ? '−' : '+'}${Formatters.formatAmountWithCurrency(adjustment.amount)}',
                      style: TextStyle(
                        fontSize: historyFontSize,
                        color: isDeduction
                            ? AppTheme.expenseColor
                            : AppTheme.incomeColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (adjustment.type != WorkerPayrollAdjustmentType.bonus)
                      IconButton(
                        tooltip: isUrdu ? 'ترمیم کریں' : 'Edit',
                        onPressed: () => _showAdjustmentDialog(
                          isUrdu,
                          adjustmentToEdit: adjustment,
                        ),
                        icon: Icon(PhosphorIcons.pencilSimple(),
                            size: 17, color: AppTheme.themeColor),
                      ),
                    IconButton(
                      tooltip: isUrdu ? 'حذف کریں' : 'Delete',
                      onPressed: () =>
                          _confirmDeleteAdjustment(service, adjustment, isUrdu),
                      icon: Icon(PhosphorIcons.trash(),
                          size: 17, color: AppTheme.expenseColor),
                    ),
                  ],
                ),
                dense: true,
              );
            }
          }),
          const SizedBox(height: 12),
          Center(
            child: TextButton.icon(
              onPressed: () {
                setState(() {
                  _historyMonthsCount++;
                });
              },
              icon: Icon(PhosphorIcons.arrowDown(),
                  size: 16, color: AppTheme.themeColor),
              label: UrduAwareText(
                isUrdu ? 'مزید ریکارڈ دیکھیں' : 'Load more records',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.themeColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _adjustmentTypeLabel(
    WorkerPayrollAdjustmentType type,
    bool isUrdu,
  ) {
    switch (type) {
      case WorkerPayrollAdjustmentType.bonus:
        return isUrdu ? 'بونس' : 'Bonus';
      case WorkerPayrollAdjustmentType.deduction:
        return isUrdu ? 'کٹوتی' : 'Deduction';
      case WorkerPayrollAdjustmentType.fixedWork:
        return isUrdu ? 'مکمل کام کی اجرت' : 'Completed work';
    }
  }

  Future<void> _showAdjustmentDialog(
    bool isUrdu, {
    WorkerPayrollAdjustment? adjustmentToEdit,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => WorkerPayrollAdjustmentDialog(
        isUrdu: isUrdu,
        adjustment: adjustmentToEdit,
        onSave: (type, amount, note) async {
          final service =
              Provider.of<WorkerPayrollService>(context, listen: false);
          final databaseService =
              Provider.of<DatabaseService>(context, listen: false);
          if (adjustmentToEdit == null) {
            await service.addPayrollAdjustment(
              workerId: widget.worker.id,
              type: type,
              amount: amount,
              note: note,
              databaseService: databaseService,
              date: _selectedDate,
            );
          } else {
            await service.editPayrollAdjustment(
              adjustment: adjustmentToEdit,
              type: type,
              amount: amount,
              note: note,
              databaseService: databaseService,
            );
          }
        },
      ),
    );
    if (saved == true && mounted) {
      AppToast.success(
        context,
        adjustmentToEdit == null
            ? (isUrdu ? 'اجرت کا اندراج محفوظ ہو گیا' : 'Payroll entry saved')
            : (isUrdu ? 'اندراج اپڈیٹ ہو گیا' : 'Payroll entry updated'),
      );
    }
  }

  Future<void> _openPayrollAdjustmentScreen() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddTransactionScreen(
          account: widget.worker,
          mode: AddTransactionMode.workerPayrollAdjustment,
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAdjustment(
    WorkerPayrollService service,
    WorkerPayrollAdjustment adjustment,
    bool isUrdu,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: UrduAwareText(
          isUrdu ? 'اجرت کا اندراج حذف کریں؟' : 'Delete payroll entry?',
        ),
        actions: [
          AppButton(
            text: isUrdu ? 'منسوخ' : 'Cancel',
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.small,
            onPressed: () => Navigator.pop(dialogContext),
          ),
          AppButton(
            text: isUrdu ? 'حذف کریں' : 'Delete',
            variant: AppButtonVariant.primary,
            size: AppButtonSize.small,
            color: AppTheme.expenseColor,
            onPressed: () async {
              try {
                await service.deletePayrollAdjustment(
                  adjustment: adjustment,
                  databaseService:
                      Provider.of<DatabaseService>(context, listen: false),
                );
              } catch (error) {
                if (!mounted) return;
                AppToast.error(
                  context,
                  isUrdu
                      ? 'اندراج حذف نہیں ہو سکا'
                      : 'Could not delete payroll entry',
                  subtitle: error.toString(),
                );
                return;
              }
              if (!dialogContext.mounted || !mounted) return;
              Navigator.pop(dialogContext);
              AppToast.success(
                context,
                isUrdu ? 'اندراج حذف ہو گیا' : 'Payroll entry deleted',
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showWageRateDialog(
    WorkerPayrollService service,
    WorkerWageRate? currentRate,
    bool isUrdu,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _WorkerWageRateDialog(
        isUrdu: isUrdu,
        currentRate: currentRate,
        initialDate: _selectedDate,
        onSave: (
          type,
          amount,
          effectiveFrom,
          overtimeMultiplier,
          pieceUnit,
        ) =>
            service.setWageRate(
          workerId: widget.worker.id,
          type: type,
          amount: amount,
          effectiveFrom: effectiveFrom,
          overtimeMultiplier: overtimeMultiplier,
          pieceUnit: pieceUnit,
          databaseService: Provider.of<DatabaseService>(context, listen: false),
          contractService: Provider.of<ContractService>(context, listen: false),
        ),
      ),
    );
    if (saved == true && mounted) {
      AppToast.success(
          context, isUrdu ? 'اجرت کی شرح محفوظ ہو گئی' : 'Wage rate saved');
    }
  }

  Future<void> _confirmDeletePayment(
    WorkerPayrollService service,
    WorkerWagePayment payment,
    bool isUrdu,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: UrduAwareText(
          payment.type == WorkerWagePaymentType.bonus
              ? (isUrdu ? 'بونس کا اندراج حذف کریں؟' : 'Delete bonus entry?')
              : (isUrdu ? 'ڈیلیٹ کریں؟' : 'Delete?'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: UrduAwareText(
          payment.type == WorkerWagePaymentType.bonus
              ? (isUrdu
                  ? 'کیا آپ واقعی یہ بونس اندراج حذف کرنا چاہتے ہیں؟'
                  : 'Are you sure you want to delete this bonus entry?')
              : (isUrdu
                  ? 'کیا آپ واقعی یہ ٹرانزیکشن ڈیلیٹ کرنا چاہتے ہیں؟'
                  : 'Are you sure you want to delete this transaction?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: UrduAwareText(
              isUrdu ? 'منسوخ' : 'Cancel',
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await service.deleteWagePayment(
                  payment: payment,
                  contractService:
                      Provider.of<ContractService>(context, listen: false),
                  databaseService:
                      Provider.of<DatabaseService>(context, listen: false),
                );
              } catch (error) {
                if (!mounted) return;
                AppToast.error(
                  context,
                  isUrdu
                      ? 'ادائیگی حذف نہیں ہو سکی'
                      : 'Could not delete payment',
                  subtitle: error.toString(),
                );
                return;
              }
              if (!dialogContext.mounted || !mounted) return;
              Navigator.pop(dialogContext);
              AppToast.success(
                  context, isUrdu ? 'ادائیگی حذف ہو گئی' : 'Payment deleted');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.expenseColor,
            ),
            child: UrduAwareText(
              isUrdu ? 'ڈیلیٹ' : 'Delete',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (date != null) setState(() => _selectDate(date));
  }

  void _changeDate(int days) {
    setState(() => _selectDate(_selectedDate.add(Duration(days: days))));
  }

  void _selectDate(DateTime date) {
    _selectedDate = DateTime(date.year, date.month, date.day);
    _loadAttendanceInputs();
  }

  bool _sameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  bool _withinRange(DateTime date, DateTime start, DateTime end) {
    final normalizedDate = DateTime(date.year, date.month, date.day);
    return !normalizedDate.isBefore(start) && !normalizedDate.isAfter(end);
  }

  (DateTime, DateTime) _periodRange(DateTime date, WorkerPayrollPeriod period) {
    final day = DateTime(date.year, date.month, date.day);
    switch (period) {
      case WorkerPayrollPeriod.daily:
        return (day, day);
      case WorkerPayrollPeriod.weekly:
        final start = day.subtract(Duration(days: day.weekday - 1));
        return (start, start.add(const Duration(days: 6)));
      case WorkerPayrollPeriod.monthly:
        final start = DateTime(day.year, day.month);
        return (start, DateTime(day.year, day.month + 1, 0));
    }
  }

  String _rateLabel(WorkerWageType? type, bool isUrdu) {
    switch (type) {
      case WorkerWageType.daily:
        return isUrdu ? 'روزانہ' : 'day';
      case WorkerWageType.monthly:
        return isUrdu ? 'ماہانہ' : 'month';
      case WorkerWageType.hourly:
        return isUrdu ? 'گھنٹہ وار' : 'hour';
      case WorkerWageType.pieceRate:
        return isUrdu ? 'فی یونٹ' : 'unit';
      case WorkerWageType.fixedWork:
        return isUrdu ? 'فی کام' : 'job';
      case null:
        return isUrdu ? 'مقرر نہیں' : 'not set';
    }
  }

  double _adjustmentTotal(
    Iterable<WorkerPayrollAdjustment> adjustments,
    WorkerPayrollAdjustmentType type,
  ) =>
      adjustments
          .where((entry) => entry.type == type)
          .fold(0.0, (total, entry) => total + entry.amount);

  String _periodLabel(WorkerPayrollPeriod period, bool isUrdu) {
    switch (period) {
      case WorkerPayrollPeriod.daily:
        return isUrdu ? 'روزانہ' : 'Daily';
      case WorkerPayrollPeriod.weekly:
        return isUrdu ? 'ہفتہ وار' : 'Weekly';
      case WorkerPayrollPeriod.monthly:
        return isUrdu ? 'ماہانہ' : 'Monthly';
    }
  }
}

class WorkerWagePaymentDialog extends StatefulWidget {
  final bool isUrdu;
  final WorkerWagePayment? paymentToEdit;
  final List<ContractModel> contracts;
  final String? initialContractId;
  final Future<void> Function(
    double amount,
    String note,
    String? contractId,
    WorkerWagePaymentType type,
  ) onSave;

  const WorkerWagePaymentDialog({
    super.key,
    required this.isUrdu,
    required this.paymentToEdit,
    this.contracts = const [],
    this.initialContractId,
    required this.onSave,
  });

  @override
  State<WorkerWagePaymentDialog> createState() =>
      _WorkerWagePaymentDialogState();
}

class _WorkerWagePaymentDialogState extends State<WorkerWagePaymentDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late WorkerWagePaymentType _type;
  String? _contractId;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
        text: widget.paymentToEdit?.amount.toString() ?? '');
    _noteController =
        TextEditingController(text: widget.paymentToEdit?.note ?? '');
    _contractId = widget.initialContractId;
    _type = widget.paymentToEdit?.type ?? WorkerWagePaymentType.wage;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = Formatters.tryParseAmount(_amountController.text,
            allowDecimals: true) ??
        double.tryParse(_amountController.text) ??
        0;
    if (amount <= 0) {
      AppToast.warning(
        context,
        widget.isUrdu ? 'درست رقم درج کریں' : 'Enter a valid amount',
      );
      return;
    }
    if (widget.contracts.isNotEmpty && _contractId == null) {
      AppToast.warning(
        context,
        widget.isUrdu ? 'ٹھیکہ منتخب کریں' : 'Select a contract',
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.onSave(amount, _noteController.text, _contractId, _type);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      AppToast.error(
        context,
        widget.isUrdu ? 'ادائیگی محفوظ نہیں ہو سکی' : 'Could not save payment',
        subtitle: error.toString(),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isUrdu = widget.isUrdu;
    return AlertDialog(
      title: UrduAwareText(
        widget.paymentToEdit == null
            ? (isUrdu ? 'اجرت ادا کریں' : 'Record wage payment')
            : (isUrdu ? 'اجرت کی ادائیگی میں ترمیم' : 'Edit wage payment'),
      ),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _paymentTypeChoice(
                      isUrdu ? 'اجرت' : 'Wage',
                      WorkerWagePaymentType.wage,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _paymentTypeChoice(
                      isUrdu ? 'ایڈوانس' : 'Advance',
                      WorkerWagePaymentType.advance,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
              const SizedBox(height: 12),
              if (widget.contracts.isNotEmpty) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: UrduAwareText(
                    isUrdu ? 'متعلقہ ٹھیکہ' : 'Related contract',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.darkColor,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border:
                          Border.all(color: const Color(0xFFE2E8F0), width: 1),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: IntrinsicHeight(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (int i = 0;
                                i < widget.contracts.length;
                                i++) ...[
                              if (i > 0)
                                Container(
                                    width: 1, color: const Color(0xFFE2E8F0)),
                              Material(
                                color: widget.contracts[i].id == _contractId
                                    ? AppTheme.slateColor
                                    : Colors.transparent,
                                child: InkWell(
                                  onTap: _isSaving
                                      ? null
                                      : () => setState(
                                            () => _contractId =
                                                widget.contracts[i].id,
                                          ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 10),
                                    alignment: Alignment.center,
                                    child: UrduAwareText(
                                      widget.contracts[i].title,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: widget.contracts[i].id ==
                                                _contractId
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: widget.contracts[i].id ==
                                                _contractId
                                            ? Colors.white
                                            : AppTheme.darkColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 2),
                      child: TextField(
                        controller: _amountController,
                        enabled: !_isSaving,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: isUrdu ? 'ادا شدہ رقم' : 'Amount paid',
                          labelStyle: TextStyle(
                            fontFamily: isUrdu ? 'NooriNastaleeq' : '',
                            color: AppTheme.textSecondary,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 2),
                      child: TextField(
                        controller: _noteController,
                        enabled: !_isSaving,
                        decoration: InputDecoration(
                          labelText:
                              isUrdu ? 'نوٹ (اختیاری)' : 'Note (optional)',
                          labelStyle: TextStyle(
                            fontFamily: isUrdu ? 'NooriNastaleeq' : '',
                            color: AppTheme.textSecondary,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      text: isUrdu ? 'منسوخ' : 'Cancel',
                      variant: AppButtonVariant.outlined,
                      size: AppButtonSize.large,
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.pop(context, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppButton(
                      text: isUrdu ? 'محفوظ کریں' : 'Save payment',
                      variant: AppButtonVariant.primary,
                      size: AppButtonSize.large,
                      color: AppTheme.slateColor,
                      isLoading: _isSaving,
                      onPressed: _isSaving ? null : _submit,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: const [],
    );
  }

  Widget _paymentTypeChoice(String label, WorkerWagePaymentType type) {
    final selected = _type == type;
    return AppButton(
      text: label,
      size: AppButtonSize.small,
      variant: selected ? AppButtonVariant.primary : AppButtonVariant.outlined,
      color: selected ? AppTheme.slateColor : AppTheme.textSecondary,
      isFullWidth: true,
      onPressed: _isSaving ? null : () => setState(() => _type = type),
    );
  }
}

class WorkerPayrollAdjustmentDialog extends StatefulWidget {
  final bool isUrdu;
  final WorkerPayrollAdjustment? adjustment;
  final Future<void> Function(
    WorkerPayrollAdjustmentType type,
    double amount,
    String note,
  ) onSave;

  const WorkerPayrollAdjustmentDialog({
    super.key,
    required this.isUrdu,
    required this.adjustment,
    required this.onSave,
  });

  @override
  State<WorkerPayrollAdjustmentDialog> createState() =>
      _WorkerPayrollAdjustmentDialogState();
}

class _WorkerPayrollAdjustmentDialogState
    extends State<WorkerPayrollAdjustmentDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late WorkerPayrollAdjustmentType _type;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _amountController =
        TextEditingController(text: widget.adjustment?.amount.toString() ?? '');
    _noteController =
        TextEditingController(text: widget.adjustment?.note ?? '');
    _type = widget.adjustment?.type == WorkerPayrollAdjustmentType.bonus
        ? WorkerPayrollAdjustmentType.deduction
        : widget.adjustment?.type ?? WorkerPayrollAdjustmentType.deduction;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = Formatters.tryParseAmount(
          _amountController.text,
          allowDecimals: true,
        ) ??
        double.tryParse(_amountController.text) ??
        0;
    if (!amount.isFinite || amount <= 0) {
      AppToast.warning(
        context,
        widget.isUrdu ? 'درست رقم درج کریں' : 'Enter a valid amount',
      );
      return;
    }
    if (_noteController.text.trim().isEmpty) {
      AppToast.warning(
        context,
        widget.isUrdu ? 'وجہ یا تفصیل درج کریں' : 'Enter a reason or details',
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.onSave(
        _type,
        amount,
        _noteController.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      AppToast.error(
        context,
        widget.isUrdu
            ? 'اجرت کا اندراج محفوظ نہیں ہو سکا'
            : 'Could not save payroll entry',
        subtitle: error.toString(),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isUrdu = widget.isUrdu;
    return AlertDialog(
      title: UrduAwareText(
        widget.adjustment == null
            ? (isUrdu ? 'اجرت کا اندراج شامل کریں' : 'Add payroll entry')
            : (isUrdu ? 'اجرت کے اندراج میں ترمیم' : 'Edit payroll entry'),
      ),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<WorkerPayrollAdjustmentType>(
                initialValue: _type,
                decoration: InputDecoration(
                  labelText: isUrdu ? 'اندراج کی قسم' : 'Entry type',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                items: WorkerPayrollAdjustmentType.values
                    .where((type) => type != WorkerPayrollAdjustmentType.bonus)
                    .map(
                      (type) => DropdownMenuItem(
                        value: type,
                        child: UrduAwareText(
                          _adjustmentTypeLabel(type, isUrdu),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _isSaving
                    ? null
                    : (type) {
                        if (type != null) setState(() => _type = type);
                      },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountController,
                enabled: !_isSaving,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: isUrdu ? 'رقم' : 'Amount',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                enabled: !_isSaving,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: isUrdu ? 'وجہ / تفصیل' : 'Reason / details',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        AppButton(
          text: isUrdu ? 'منسوخ' : 'Cancel',
          variant: AppButtonVariant.outlined,
          size: AppButtonSize.small,
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
        ),
        AppButton(
          text: isUrdu ? 'محفوظ کریں' : 'Save entry',
          variant: AppButtonVariant.primary,
          size: AppButtonSize.small,
          color: AppTheme.slateColor,
          isLoading: _isSaving,
          onPressed: _isSaving ? null : _submit,
        ),
      ],
    );
  }

  String _adjustmentTypeLabel(
    WorkerPayrollAdjustmentType type,
    bool isUrdu,
  ) {
    switch (type) {
      case WorkerPayrollAdjustmentType.bonus:
        return isUrdu ? 'بونس' : 'Bonus';
      case WorkerPayrollAdjustmentType.deduction:
        return isUrdu ? 'کٹوتی' : 'Deduction';
      case WorkerPayrollAdjustmentType.fixedWork:
        return isUrdu ? 'مکمل کام کی اجرت' : 'Completed work';
    }
  }
}

class _WorkerWageRateDialog extends StatefulWidget {
  final bool isUrdu;
  final WorkerWageRate? currentRate;
  final DateTime initialDate;
  final Future<void> Function(
    WorkerWageType type,
    double amount,
    DateTime effectiveFrom,
    double overtimeMultiplier,
    String pieceUnit,
  ) onSave;

  const _WorkerWageRateDialog({
    required this.isUrdu,
    required this.currentRate,
    required this.initialDate,
    required this.onSave,
  });

  @override
  State<_WorkerWageRateDialog> createState() => _WorkerWageRateDialogState();
}

class _WorkerWageRateDialogState extends State<_WorkerWageRateDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _overtimeMultiplierController;
  late final TextEditingController _pieceUnitController;
  late WorkerWageType _type;
  late DateTime _effectiveDate;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
        text: widget.currentRate?.amount.toString() ?? '');
    _overtimeMultiplierController = TextEditingController(
        text: widget.currentRate?.overtimeMultiplier.toString() ?? '1.5');
    _pieceUnitController =
        TextEditingController(text: widget.currentRate?.pieceUnit ?? 'piece');
    _type = widget.currentRate?.type ?? WorkerWageType.daily;
    _effectiveDate = widget.initialDate;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _overtimeMultiplierController.dispose();
    _pieceUnitController.dispose();
    super.dispose();
  }

  Future<void> _selectEffectiveDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _effectiveDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) {
      setState(() => _effectiveDate = date);
    }
  }

  String _wageTypeLabel(WorkerWageType type, bool isUrdu) {
    switch (type) {
      case WorkerWageType.daily:
        return isUrdu ? 'روزانہ (حاضری)' : 'Daily attendance';
      case WorkerWageType.monthly:
        return isUrdu ? 'ماہانہ (حاضری)' : 'Monthly attendance';
      case WorkerWageType.hourly:
        return isUrdu ? 'گھنٹہ وار' : 'Hourly';
      case WorkerWageType.pieceRate:
        return isUrdu ? 'فی مقدار / یونٹ' : 'Per unit produced';
      case WorkerWageType.fixedWork:
        return isUrdu ? 'فی مکمل کام' : 'Per completed job';
    }
  }

  Future<void> _submit() async {
    final amount = Formatters.tryParseAmount(_amountController.text,
            allowDecimals: true) ??
        double.tryParse(_amountController.text) ??
        0;
    if (amount <= 0) {
      AppToast.warning(
        context,
        widget.isUrdu ? 'درست رقم درج کریں' : 'Enter a valid amount',
      );
      return;
    }
    final overtimeMultiplier = double.tryParse(
          _overtimeMultiplierController.text.trim(),
        ) ??
        0;
    if (_type == WorkerWageType.hourly &&
        (!overtimeMultiplier.isFinite || overtimeMultiplier <= 0)) {
      AppToast.warning(
        context,
        widget.isUrdu
            ? 'اوورٹائم کا ضرب صفر سے زیادہ رکھیں'
            : 'Overtime multiplier must be greater than zero',
      );
      return;
    }
    if ((_type == WorkerWageType.pieceRate ||
            _type == WorkerWageType.fixedWork) &&
        _pieceUnitController.text.trim().isEmpty) {
      AppToast.warning(
        context,
        widget.isUrdu ? 'کام کی اکائی لکھیں' : 'Enter a work unit',
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.onSave(
        _type,
        amount,
        _effectiveDate,
        _type == WorkerWageType.hourly ? overtimeMultiplier : 1.5,
        _pieceUnitController.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      AppToast.error(
        context,
        widget.isUrdu ? 'شرح محفوظ نہیں ہو سکی' : 'Could not save wage rate',
        subtitle: error.toString(),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  IconData _wageTypeIcon(WorkerWageType type) {
    switch (type) {
      case WorkerWageType.daily:
        return PhosphorIcons.calendarCheck();
      case WorkerWageType.monthly:
        return PhosphorIcons.calendar();
      case WorkerWageType.hourly:
        return PhosphorIcons.clock();
      case WorkerWageType.pieceRate:
        return PhosphorIcons.package();
      case WorkerWageType.fixedWork:
        return PhosphorIcons.checkSquareOffset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isUrdu = widget.isUrdu;
    return AlertDialog(
      title: UrduAwareText(isUrdu ? 'اجرت کی شرح مقرر کریں' : 'Set wage rate'),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: DropdownButtonFormField<WorkerWageType>(
                        initialValue: _type,
                        dropdownColor: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        elevation: 6,
                        icon: Icon(
                          PhosphorIcons.caretDown(),
                          color: AppTheme.themeColor,
                          size: 18,
                        ),
                        style: TextStyle(
                          color: AppTheme.darkColor,
                          fontFamily: isUrdu ? 'NooriNastaleeq' : '',
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          labelText: isUrdu ? 'اجرت کا طریقہ' : 'Wage basis',
                          labelStyle: TextStyle(
                            fontFamily: isUrdu ? 'NooriNastaleeq' : '',
                            color: Colors.grey.shade600,
                            fontSize: 13,
                            fontWeight:
                                isUrdu ? FontWeight.bold : FontWeight.normal,
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 12),
                          fillColor: Colors.white,
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.0),
                            borderSide: BorderSide(color: Colors.grey[300]!),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.0),
                            borderSide: BorderSide(color: Colors.grey[300]!),
                          ),
                          focusedBorder: const OutlineInputBorder(
                            borderRadius:
                                BorderRadius.all(Radius.circular(12.0)),
                            borderSide: BorderSide(
                                color: AppTheme.themeColor, width: 1.5),
                          ),
                        ),
                        items: WorkerWageType.values
                            .map(
                              (type) => DropdownMenuItem(
                                value: type,
                                child: Row(
                                  children: [
                                    Icon(
                                      _wageTypeIcon(type),
                                      size: 18,
                                      color: AppTheme.themeColor,
                                    ),
                                    const SizedBox(width: 8),
                                    UrduAwareText(
                                      _wageTypeLabel(type, isUrdu),
                                      style: TextStyle(
                                        fontFamily:
                                            isUrdu ? 'NooriNastaleeq' : '',
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.darkColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _isSaving
                            ? null
                            : (type) {
                                if (type != null) {
                                  setState(() {
                                    if (widget.currentRate == null) {
                                      if (type == WorkerWageType.fixedWork &&
                                          _pieceUnitController.text ==
                                              'piece') {
                                        _pieceUnitController.text = 'job';
                                      } else if (type ==
                                              WorkerWageType.pieceRate &&
                                          _pieceUnitController.text == 'job') {
                                        _pieceUnitController.text = 'piece';
                                      }
                                    }
                                    _type = type;
                                  });
                                }
                              },
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 2),
                      child: TextField(
                        controller: _amountController,
                        enabled: !_isSaving,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: isUrdu ? 'رقم' : 'Amount',
                          labelStyle: TextStyle(
                            fontFamily: isUrdu ? 'NooriNastaleeq' : '',
                            color: AppTheme.textSecondary,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                        ),
                      ),
                    ),
                    if (_type == WorkerWageType.hourly) ...[
                      const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 2),
                        child: TextField(
                          controller: _overtimeMultiplierController,
                          enabled: !_isSaving,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: isUrdu
                                ? 'اوورٹائم ضرب (مثلاً 1.5)'
                                : 'Overtime multiplier (e.g. 1.5)',
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ],
                    if (_type == WorkerWageType.pieceRate ||
                        _type == WorkerWageType.fixedWork) ...[
                      const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 2),
                        child: TextField(
                          controller: _pieceUnitController,
                          enabled: !_isSaving,
                          decoration: InputDecoration(
                            labelText: isUrdu
                                ? 'کام کی اکائی'
                                : 'Work unit (e.g. item, kg)',
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ],
                    const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: _isSaving ? null : _selectEffectiveDate,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              Icon(PhosphorIcons.calendarBlank(),
                                  size: 18, color: AppTheme.themeColor),
                              const SizedBox(width: 10),
                              Expanded(
                                child: UrduAwareText(
                                  '${isUrdu ? 'لاگو ہونے کی تاریخ' : 'Effective date'}: ${Formatters.formatDate(_effectiveDate)}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.darkColor,
                                    fontFamily: isUrdu ? 'NooriNastaleeq' : '',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      text: isUrdu ? 'منسوخ' : 'Cancel',
                      variant: AppButtonVariant.outlined,
                      size: AppButtonSize.large,
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.pop(context, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppButton(
                      text: isUrdu ? 'محفوظ کریں' : 'Save',
                      variant: AppButtonVariant.primary,
                      size: AppButtonSize.large,
                      color: AppTheme.slateColor,
                      isLoading: _isSaving,
                      onPressed: _isSaving ? null : _submit,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: const [],
    );
  }
}
