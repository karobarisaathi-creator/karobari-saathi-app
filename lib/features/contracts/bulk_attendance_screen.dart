// lib/features/contracts/bulk_attendance_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/worker_payroll_model.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/worker_payroll_service.dart';
import 'package:account_app/core/services/worker_service.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/core/widgets/app_button.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/widgets/profile_info_widget.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';

class BulkAttendanceScreen extends StatefulWidget {
  const BulkAttendanceScreen({super.key});

  @override
  State<BulkAttendanceScreen> createState() => _BulkAttendanceScreenState();
}

String _statusLabel(WorkerAttendanceStatus status, bool isUrdu) {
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

class _BulkAttendanceScreenState extends State<BulkAttendanceScreen> {
  DateTime _selectedDate = DateTime.now();
  List<Account> _workers = [];
  final Map<String, WorkerAttendanceStatus> _attendanceMap = {};
  final Map<String, WorkerAttendanceStatus?> _initialAttendanceMap = {};
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadWorkersAndAttendance();
    });
  }

  bool get _hasAttendanceChanges {
    if (_workers.isEmpty) return false;
    for (final worker in _workers) {
      if (_attendanceMap[worker.id] != _initialAttendanceMap[worker.id]) {
        return true;
      }
    }
    return false;
  }

  Future<void> _loadWorkersAndAttendance() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final dbService = Provider.of<DatabaseService>(context, listen: false);
      final workerService = Provider.of<WorkerService>(context, listen: false);
      final payrollService =
          Provider.of<WorkerPayrollService>(context, listen: false);
      final contractService =
          Provider.of<ContractService>(context, listen: false);

      final combined = await workerService.ensureWorkerAccounts(
        dbService,
        payrollService: payrollService,
        contractService: contractService,
      );
      _attendanceMap.clear();
      _initialAttendanceMap.clear();
      for (final worker in combined) {
        final record = payrollService.getAttendance(worker.id, _selectedDate);
        final status = record?.status ?? WorkerAttendanceStatus.present;
        _attendanceMap[worker.id] = status;
        _initialAttendanceMap[worker.id] = record?.status;
      }

      if (mounted) {
        setState(() {
          _workers = combined;
          _isLoading = false;
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.error(
        context,
        'Could not load workers',
        subtitle: error.toString(),
      );
    }
  }

  void _changeDate(int days) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: days));
    });
    _loadWorkersAndAttendance();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (date != null) {
      setState(() {
        _selectedDate = DateTime(date.year, date.month, date.day);
      });
      _loadWorkersAndAttendance();
    }
  }

  Future<void> _saveAll() async {
    setState(() => _isSaving = true);
    try {
      final dbService = Provider.of<DatabaseService>(context, listen: false);
      final payrollService =
          Provider.of<WorkerPayrollService>(context, listen: false);

      for (final worker in _workers) {
        final status =
            _attendanceMap[worker.id] ?? WorkerAttendanceStatus.present;
        final existing = payrollService.getAttendance(
          worker.id,
          _selectedDate,
        );
        await payrollService.saveAttendance(
          workerId: worker.id,
          date: _selectedDate,
          status: status,
          hoursWorked: existing?.hoursWorked ?? 0,
          overtimeHours: existing?.overtimeHours ?? 0,
          quantityProduced: existing?.quantityProduced ?? 0,
          note: existing?.note ?? '',
          databaseService: dbService,
        );
      }

      if (!mounted) return;
      AppToast.success(
        context,
        Provider.of<LanguageService>(context, listen: false).isUrdu
            ? 'تمام مزدوروں کی حاضری محفوظ ہو گئی'
            : 'All workers attendance saved',
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      AppToast.error(
        context,
        Provider.of<LanguageService>(context, listen: false).isUrdu
            ? 'حاضری محفوظ نہیں ہو سکی'
            : 'Could not save attendance',
        subtitle: error.toString(),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = Provider.of<LanguageService>(context);
    final isUrdu = language.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;

    return Directionality(
      textDirection: language.textDirection,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: ScreenAppBar(
          title: isUrdu ? 'متعدد مزدوروں کی حاضری' : 'Bulk Attendance',
          isUrdu: isUrdu,
        ),
        body: SafeArea(
          child: Column(
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Container(
                  margin: const EdgeInsets.all(8),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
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
                                  fontFamily: fontFamily,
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
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                            color: AppTheme.slateColor),
                      )
                    : _workers.isEmpty
                        ? Center(
                            child: UrduAwareText(
                              isUrdu
                                  ? 'کوئی مزدور موجود نہیں'
                                  : 'No workers found',
                              style: TextStyle(
                                fontFamily: fontFamily,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 80),
                            itemCount: _workers.length,
                            itemBuilder: (context, index) {
                              final worker = _workers[index];
                              final currentStatus = _attendanceMap[worker.id] ??
                                  WorkerAttendanceStatus.present;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppTheme.lightColor,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color: const Color(0xFFD1D5DB),
                                      width: 1.1),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: ProfileInfoWidget(
                                        name: worker.name,
                                        phone: worker.phone,
                                        profileImage: worker.profileImage,
                                        category: worker.profession
                                                    ?.trim()
                                                    .isNotEmpty ==
                                                true
                                            ? worker.profession!.trim()
                                            : worker.category,
                                        isCategoryInline: true,
                                        categoryColor: AppTheme.themeColor,
                                        isLarge: false,
                                        customSize: 36,
                                        borderRadius: 8,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    SizedBox(
                                      width: 140,
                                      child: DropdownButtonFormField<
                                          WorkerAttendanceStatus>(
                                        initialValue: currentStatus,
                                        dropdownColor: Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        elevation: 6,
                                        isExpanded: true,
                                        icon: Icon(
                                          PhosphorIcons.caretDown(),
                                          color: AppTheme.themeColor,
                                          size: 18,
                                        ),
                                        style: TextStyle(
                                          color: AppTheme.darkColor,
                                          fontFamily: isUrdu ? 'NooriNastaleeq' : '',
                                          fontSize: 13,
                                        ),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 10,
                                          ),
                                          fillColor: Colors.white,
                                          filled: true,
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: BorderSide(color: Colors.grey[300]!),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: BorderSide(color: Colors.grey[300]!),
                                          ),
                                          focusedBorder: const OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.all(Radius.circular(12)),
                                            borderSide:
                                                BorderSide(color: AppTheme.themeColor, width: 1.5),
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
                                                    Expanded(
                                                      child: UrduAwareText(
                                                        _statusLabel(status, isUrdu),
                                                        style: TextStyle(
                                                          fontFamily: isUrdu ? 'NooriNastaleeq' : '',
                                                          fontSize: 12.5,
                                                          fontWeight: FontWeight.bold,
                                                          color: AppTheme.darkColor,
                                                        ),
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (status) {
                                          if (status != null) {
                                            setState(() {
                                              _attendanceMap[worker.id] =
                                                  status;
                                            });
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _workers.isEmpty
            ? null
            : Container(
                padding: const EdgeInsets.all(12),
                color: Colors.white,
                child: SafeArea(
                  child: AppButton(
                    text: isUrdu
                        ? 'تمام مزدوروں کی حاضری محفوظ کریں'
                        : 'Save All Attendance',
                    icon: PhosphorIcons.floppyDisk(),
                    size: AppButtonSize.large,
                    isFullWidth: true,
                    color: AppTheme.slateColor,
                    isLoading: _isSaving,
                    onPressed: !_hasAttendanceChanges ? null : _saveAll,
                  ),
                ),
              ),
      ),
    );
  }

  bool _sameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}
