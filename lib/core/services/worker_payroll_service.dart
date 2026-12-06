import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/worker_payroll_model.dart';
import 'package:account_app/core/models/transaction_model.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/database_service.dart';

class WorkerPayrollService extends ChangeNotifier {
  static const String _boxName = 'worker_payroll_box_v1';
  static const Uuid _uuid = Uuid();

  Box? _box;
  bool _isLoading = true;
  Object? _initializationError;
  late final Future<void> _initialization;
  StreamSubscription<BoxEvent>? _boxSubscription;
  List<WorkerAttendanceRecord> _attendance = [];
  List<WorkerWageRate> _rates = [];
  List<WorkerWagePayment> _payments = [];
  List<WorkerPayrollAdjustment> _adjustments = [];

  bool get isLoading => _isLoading;
  List<WorkerAttendanceRecord> get attendance => List.unmodifiable(_attendance);
  List<WorkerWageRate> get rates => List.unmodifiable(_rates);
  List<WorkerWagePayment> get payments => List.unmodifiable(_payments);
  List<WorkerPayrollAdjustment> get adjustments =>
      List.unmodifiable(_adjustments);

  WorkerPayrollService() {
    _initialization = _init();
  }

  Future<void> _init() async {
    try {
      _box = Hive.isBoxOpen(_boxName)
          ? Hive.box(_boxName)
          : await Hive.openBox(_boxName);
      _loadFromBox();
      _boxSubscription = _box!.watch().listen(
        (_) => _loadFromBox(),
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('Worker payroll storage watch failed: $error');
        },
      );
    } catch (error) {
      _initializationError = error;
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _boxSubscription?.cancel();
    super.dispose();
  }

  Future<void> _ensureInitialized() async {
    await _initialization;
    if (_initializationError != null) {
      throw StateError(
          'Worker payroll storage could not be initialized: $_initializationError');
    }
    if (_box == null) {
      throw StateError('Worker payroll storage is not initialized.');
    }
  }

  void _loadFromBox() {
    final entries = _box!.values.whereType<Map>().toList();
    _attendance = entries
        .where((entry) => entry['kind'] == 'attendance')
        .map(WorkerAttendanceRecord.fromMap)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    _rates = entries
        .where((entry) => entry['kind'] == 'rate')
        .map(WorkerWageRate.fromMap)
        .toList()
      ..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
    _payments = entries
        .where((entry) => entry['kind'] == 'payment')
        .map(WorkerWagePayment.fromMap)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    _adjustments = entries
        .where((entry) => entry['kind'] == 'adjustment')
        .map(WorkerPayrollAdjustment.fromMap)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    _isLoading = false;
    notifyListeners();
  }

  static String _dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  Account _requireWorkerAccount(
    String workerId,
    DatabaseService databaseService,
  ) {
    final account = databaseService.getAccount(workerId);
    if (account == null) {
      throw StateError(
          'Create a worker account before recording attendance or wages.');
    }
    return account;
  }

  String _attendanceTransactionId(WorkerAttendanceRecord record) =>
      'worker_wage_earned_${record.id}';

  Transaction _wagePaymentTransaction(
    WorkerWagePayment payment,
    String accountId, {
    Transaction? existing,
    String paymentMethod = 'cash',
    String? contractId,
    String? contractName,
  }) {
    final title = switch (payment.type) {
      WorkerWagePaymentType.wage => 'اجرت کی ادائیگی',
      WorkerWagePaymentType.advance => 'اجرت کا ایڈوانس',
      WorkerWagePaymentType.bonus => 'اجرت کا بونس',
    };
    return Transaction(
      id: 'worker_wage_${payment.id}',
      accountId: accountId,
      amount: payment.amount,
      type: 'expense',
      category: title,
      description: payment.note.isEmpty ? title : '$title - ${payment.note}',
      date: payment.date,
      quantity: 1,
      rate: payment.amount,
      receivedAmount: 0,
      pendingAmount: 0,
      referenceNumber:
          '${Transaction.workerWagePaymentReference}:${payment.id}',
      paymentMethod: existing?.paymentMethod ?? paymentMethod,
      isPending: false,
      createdAt: existing?.createdAt ?? payment.date,
      updatedAt: DateTime.now(),
      contractId: contractId,
      contractName: contractName,
    );
  }

  Future<void> _syncAttendanceLedger(
    WorkerAttendanceRecord record,
    DatabaseService databaseService,
  ) async {
    final account = _requireWorkerAccount(record.workerId, databaseService);
    final transactionId = _attendanceTransactionId(record);
    final existing = databaseService.getTransaction(transactionId);
    final amount = WorkerPayrollCalculator.earningFor(
      record,
      getRatesForWorker(record.workerId),
    );

    if (amount <= 0) {
      if (existing != null) {
        await databaseService.deleteTransaction(transactionId);
      }
      return;
    }

    final transaction = Transaction(
      id: transactionId,
      accountId: account.id,
      amount: amount,
      type: 'income',
      category: 'حاضری کی واجب اجرت',
      description:
          'حاضری کی واجب اجرت${record.note.isEmpty ? '' : ' - ${record.note}'}',
      date: record.date,
      quantity: 1,
      rate: amount,
      receivedAmount: 0,
      pendingAmount: amount,
      referenceNumber: '${Transaction.workerWageAccrualReference}:${record.id}',
      paymentMethod: 'credit',
      isPending: true,
      createdAt: existing?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );
    if (existing == null) {
      await databaseService.addTransaction(transaction);
    } else {
      await databaseService.updateTransaction(transaction);
    }
  }

  Future<void> reconcileWorkerLedger({
    required String workerId,
    required DatabaseService databaseService,
    ContractService? contractService,
  }) async {
    await _ensureInitialized();
    _requireWorkerAccount(workerId, databaseService);
    await removeBonusEntriesFromLedger(
      workerId: workerId,
      databaseService: databaseService,
      contractService: contractService,
    );
    for (final record in getAttendanceForWorker(workerId)) {
      await _syncAttendanceLedger(record, databaseService);
    }
    for (final adjustment in getAdjustmentsForWorker(workerId)) {
      await _syncAdjustmentLedger(adjustment, databaseService);
    }
  }

  Future<void> removeBonusEntriesFromLedger({
    required String workerId,
    required DatabaseService databaseService,
    ContractService? contractService,
  }) async {
    await _ensureInitialized();
    final account = databaseService.getAccount(workerId);
    for (final payment in getPaymentsForWorker(workerId)
        .where((entry) => entry.type == WorkerWagePaymentType.bonus)) {
      if (contractService != null &&
          contractService.contractIdForPayrollPayment(payment.id) != null) {
        await contractService.syncPayrollLaborPayment(
          paymentId: payment.id,
          workerId: workerId,
          workerName: account?.name ?? workerId,
          amount: payment.amount,
          date: payment.date,
          note: payment.note,
          contractId: null,
        );
      }
      await databaseService.deleteTransaction('worker_wage_${payment.id}');
    }

    for (final adjustment in getAdjustmentsForWorker(workerId)
        .where((entry) => entry.type == WorkerPayrollAdjustmentType.bonus)) {
      await databaseService
          .deleteTransaction('worker_payroll_adjustment_${adjustment.id}');
    }

    final orphanedBonusTransactions = databaseService
        .getAllTransactions()
        .where(
          (transaction) =>
              transaction.accountId == workerId &&
              transaction.isWorkerPayrollTransaction &&
              transaction.category == 'اجرت کا بونس',
        )
        .toList();
    for (final transaction in orphanedBonusTransactions) {
      await databaseService.deleteTransaction(transaction.id);
    }
  }

  Future<void> reassignWorkerId({
    required String fromWorkerId,
    required String toWorkerId,
    required DatabaseService databaseService,
    ContractService? contractService,
  }) async {
    await _ensureInitialized();
    if (fromWorkerId == toWorkerId) return;
    if (databaseService.getAccount(toWorkerId) == null) {
      throw StateError('The destination worker account does not exist.');
    }

    for (final transaction in databaseService
        .getAllTransactions()
        .where((entry) => entry.accountId == fromWorkerId)
        .toList()) {
      await databaseService.updateTransaction(
        Transaction.fromMap({
          ...transaction.toMap(),
          'accountId': toWorkerId,
          'updatedAt': DateTime.now().toIso8601String(),
        }),
      );
    }

    if (contractService != null) {
      await contractService.reassignPayrollWorkerId(
        fromWorkerId: fromWorkerId,
        toWorkerId: toWorkerId,
      );
    }

    for (final entry in _box!.toMap().entries) {
      final value = entry.value;
      if (value is! Map || value['workerId'] != fromWorkerId) continue;
      final record = Map<String, dynamic>.from(value)
        ..['workerId'] = toWorkerId;
      await _box!.put(entry.key, record);
    }
    _loadFromBox();
    await reconcileWorkerLedger(
      workerId: toWorkerId,
      databaseService: databaseService,
      contractService: contractService,
    );
  }

  WorkerAttendanceRecord? getAttendance(String workerId, DateTime date) {
    final key = _dayKey(date);
    for (final record in _attendance) {
      if (record.workerId == workerId && _dayKey(record.date) == key) {
        return record;
      }
    }
    return null;
  }

  WorkerWageRate? getRateForDate(String workerId, DateTime date) {
    final workerRates =
        _rates.where((rate) => rate.workerId == workerId).toList();
    return WorkerPayrollCalculator.rateForDate(workerRates, date);
  }

  List<WorkerAttendanceRecord> getAttendanceForWorker(String workerId) =>
      _attendance.where((record) => record.workerId == workerId).toList();

  List<WorkerWageRate> getRatesForWorker(String workerId) =>
      _rates.where((rate) => rate.workerId == workerId).toList();

  List<WorkerWagePayment> getPaymentsForWorker(String workerId) =>
      _payments.where((payment) => payment.workerId == workerId).toList();

  List<WorkerPayrollAdjustment> getAdjustmentsForWorker(String workerId) =>
      _adjustments.where((entry) => entry.workerId == workerId).toList();

  Future<void> saveAttendance({
    required String workerId,
    required DateTime date,
    required WorkerAttendanceStatus status,
    double hoursWorked = 0,
    double overtimeHours = 0,
    double quantityProduced = 0,
    String note = '',
    required DatabaseService databaseService,
  }) async {
    await _ensureInitialized();
    if (workerId.trim().isEmpty) {
      throw ArgumentError.value(workerId, 'workerId', 'Worker ID is required.');
    }
    _requireWorkerAccount(workerId, databaseService);
    if (!hoursWorked.isFinite ||
        hoursWorked < 0 ||
        !overtimeHours.isFinite ||
        overtimeHours < 0 ||
        !quantityProduced.isFinite ||
        quantityProduced < 0) {
      throw ArgumentError('Work quantities and hours cannot be negative.');
    }
    final normalizedDate = _dateOnly(date);
    final previous = getAttendance(workerId, normalizedDate);
    final id =
        previous?.id ?? 'attendance_${workerId}_${_dayKey(normalizedDate)}';
    final record = WorkerAttendanceRecord(
      id: id,
      workerId: workerId,
      date: normalizedDate,
      status: status,
      hoursWorked: hoursWorked,
      overtimeHours: overtimeHours,
      quantityProduced: quantityProduced,
      note: note.trim(),
    );
    await _syncAttendanceLedger(record, databaseService);
    try {
      await _box!.put(id, record.toMap());
    } catch (error) {
      if (previous != null) {
        await _syncAttendanceLedger(previous, databaseService);
      } else {
        await databaseService
            .deleteTransaction(_attendanceTransactionId(record));
      }
      rethrow;
    }
    _loadFromBox();
  }

  Future<void> setWageRate({
    required String workerId,
    required WorkerWageType type,
    required double amount,
    required DateTime effectiveFrom,
    required DatabaseService databaseService,
    ContractService? contractService,
    double overtimeMultiplier = 1.5,
    String pieceUnit = 'piece',
  }) async {
    await _ensureInitialized();
    if (workerId.trim().isEmpty) {
      throw ArgumentError.value(workerId, 'workerId', 'Worker ID is required.');
    }
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Wage must be positive.');
    }
    if (!overtimeMultiplier.isFinite || overtimeMultiplier <= 0) {
      throw ArgumentError.value(
          overtimeMultiplier, 'overtimeMultiplier', 'Must be positive.');
    }
    _requireWorkerAccount(workerId, databaseService);
    final effectiveDate = _dateOnly(effectiveFrom);
    final existingRate = _rates.cast<WorkerWageRate?>().firstWhere(
          (rate) =>
              rate!.workerId == workerId &&
              _dateOnly(rate.effectiveFrom) == effectiveDate,
          orElse: () => null,
        );
    final id = existingRate?.id ?? 'rate_${workerId}_${_dayKey(effectiveDate)}';
    final previous = _box!.get(id);
    await _box!.put(
      id,
      WorkerWageRate(
        id: id,
        workerId: workerId,
        type: type,
        amount: amount,
        effectiveFrom: effectiveDate,
        overtimeMultiplier: overtimeMultiplier,
        pieceUnit: pieceUnit.trim().isEmpty ? 'piece' : pieceUnit.trim(),
      ).toMap(),
    );
    _loadFromBox();
    try {
      await reconcileWorkerLedger(
        workerId: workerId,
        databaseService: databaseService,
        contractService: contractService,
      );
    } catch (error) {
      if (previous == null) {
        await _box!.delete(id);
      } else {
        await _box!.put(id, previous);
      }
      _loadFromBox();
      await reconcileWorkerLedger(
        workerId: workerId,
        databaseService: databaseService,
        contractService: contractService,
      );
      rethrow;
    }
  }

  Future<Transaction?> addWagePayment({
    required String workerId,
    required double amount,
    required String note,
    required String? contractId,
    required ContractService contractService,
    required DatabaseService databaseService,
    DateTime? date,
    String paymentMethod = 'cash',
    WorkerWagePaymentType type = WorkerWagePaymentType.wage,
  }) async {
    await _ensureInitialized();
    if (type == WorkerWagePaymentType.bonus) {
      throw ArgumentError.value(
        type,
        'type',
        'Bonus entries are no longer supported.',
      );
    }
    if (workerId.trim().isEmpty) {
      throw ArgumentError.value(workerId, 'workerId', 'Worker ID is required.');
    }
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Payment must be positive.');
    }
    final account = _requireWorkerAccount(workerId, databaseService);
    final payment = WorkerWagePayment(
      id: _uuid.v4(),
      workerId: workerId,
      amount: amount,
      date: date ?? DateTime.now(),
      note: note.trim(),
      type: type,
    );

    final transaction = _wagePaymentTransaction(
      payment,
      account.id,
      paymentMethod: paymentMethod,
      contractId: contractId,
      contractName: contractService.contractNameForId(contractId),
    );
    await databaseService.addTransaction(transaction);
    try {
      await _box!.put('payment_${payment.id}', payment.toMap());
      await contractService.syncPayrollLaborPayment(
        paymentId: payment.id,
        workerId: payment.workerId,
        workerName: account.name,
        amount: payment.amount,
        date: payment.date,
        note: payment.note,
        contractId: contractId,
      );
    } catch (error) {
      await contractService.syncPayrollLaborPayment(
        paymentId: payment.id,
        workerId: payment.workerId,
        workerName: account.name,
        amount: payment.amount,
        date: payment.date,
        note: payment.note,
        contractId: null,
      );
      await _box!.delete('payment_${payment.id}');
      await databaseService.deleteTransaction('worker_wage_${payment.id}');
      rethrow;
    }
    _loadFromBox();
    return transaction;
  }

  Future<Transaction?> editWagePayment({
    required WorkerWagePayment payment,
    required double amount,
    required String note,
    required WorkerWagePaymentType type,
    required String? contractId,
    required ContractService contractService,
    required DatabaseService databaseService,
    DateTime? date,
  }) async {
    await _ensureInitialized();
    if (type == WorkerWagePaymentType.bonus) {
      throw ArgumentError.value(
        type,
        'type',
        'Bonus entries are no longer supported.',
      );
    }
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Payment must be positive.');
    }
    if (!_payments.any((entry) => entry.id == payment.id)) {
      throw StateError('Worker wage payment not found: ${payment.id}');
    }
    final updatedPayment = WorkerWagePayment(
      id: payment.id,
      workerId: payment.workerId,
      amount: amount,
      date: date ?? payment.date,
      note: note.trim(),
      type: type,
    );
    final previousContractId =
        contractService.contractIdForPayrollPayment(payment.id);
    final account = databaseService.getAccount(payment.workerId);
    final transactionId = 'worker_wage_${payment.id}';
    final existing = databaseService.getTransaction(transactionId);

    final accountId = account?.id ?? existing?.accountId;
    if (accountId == null) {
      throw StateError('Worker account is unavailable: ${payment.workerId}');
    }
    final transaction = _wagePaymentTransaction(
      updatedPayment,
      accountId,
      existing: existing,
      contractId: contractId,
      contractName: contractService.contractNameForId(contractId),
    );
    try {
      if (existing == null) {
        await databaseService.addTransaction(transaction);
      } else {
        await databaseService.updateTransaction(transaction);
      }
      await _box!.put('payment_${payment.id}', updatedPayment.toMap());
      await contractService.syncPayrollLaborPayment(
        paymentId: payment.id,
        workerId: payment.workerId,
        workerName: account?.name ?? payment.workerId,
        amount: amount,
        date: updatedPayment.date,
        note: note.trim(),
        contractId: contractId,
      );
    } catch (error) {
      await _box!.put('payment_${payment.id}', payment.toMap());
      if (existing != null) {
        await databaseService.updateTransaction(existing);
      } else {
        await databaseService.deleteTransaction(transactionId);
      }
      await contractService.syncPayrollLaborPayment(
        paymentId: payment.id,
        workerId: payment.workerId,
        workerName: account?.name ?? payment.workerId,
        amount: payment.amount,
        date: payment.date,
        note: payment.note,
        contractId: previousContractId,
      );
      rethrow;
    }
    _loadFromBox();
    return transaction;
  }

  Future<void> deleteWagePayment({
    required WorkerWagePayment payment,
    required ContractService contractService,
    required DatabaseService databaseService,
  }) async {
    await _ensureInitialized();
    final previousContractId =
        contractService.contractIdForPayrollPayment(payment.id);
    final account = databaseService.getAccount(payment.workerId);
    final existingTransaction =
        databaseService.getTransaction('worker_wage_${payment.id}');
    try {
      await contractService.syncPayrollLaborPayment(
        paymentId: payment.id,
        workerId: payment.workerId,
        workerName: account?.name ?? payment.workerId,
        amount: payment.amount,
        date: payment.date,
        note: payment.note,
        contractId: null,
      );
      await databaseService.deleteTransaction('worker_wage_${payment.id}');
      await _box!.delete('payment_${payment.id}');
    } catch (error) {
      await _box!.put('payment_${payment.id}', payment.toMap());
      if (existingTransaction != null) {
        await databaseService.updateTransaction(existingTransaction);
      }
      await contractService.syncPayrollLaborPayment(
        paymentId: payment.id,
        workerId: payment.workerId,
        workerName: account?.name ?? payment.workerId,
        amount: payment.amount,
        date: payment.date,
        note: payment.note,
        contractId: previousContractId,
      );
      rethrow;
    }
    _loadFromBox();
  }

  Future<bool> deletePayrollTransaction({
    required Transaction transaction,
    required ContractService contractService,
    required DatabaseService databaseService,
  }) async {
    await _ensureInitialized();
    final reference = transaction.referenceNumber;
    if (reference == null) return false;

    final paymentPrefix = '${Transaction.workerWagePaymentReference}:';
    if (reference.startsWith(paymentPrefix)) {
      final paymentId = reference.substring(paymentPrefix.length);
      for (final payment in _payments) {
        if (payment.id == paymentId &&
            transaction.id == 'worker_wage_$paymentId') {
          await deleteWagePayment(
            payment: payment,
            contractService: contractService,
            databaseService: databaseService,
          );
          return true;
        }
      }
      return false;
    }

    final accrualPrefix = '${Transaction.workerWageAccrualReference}:';
    if (reference.startsWith(accrualPrefix)) {
      final attendanceId = reference.substring(accrualPrefix.length);
      for (final record in _attendance) {
        if (record.id == attendanceId &&
            transaction.id == _attendanceTransactionId(record)) {
          await databaseService.deleteTransaction(transaction.id);
          try {
            await _box!.delete(record.id);
          } catch (error) {
            await _syncAttendanceLedger(record, databaseService);
            rethrow;
          }
          _loadFromBox();
          return true;
        }
      }
      return false;
    }

    const adjustmentPrefix =
        '${Transaction.workerPayrollReferencePrefix}ADJUSTMENT:';
    if (reference.startsWith(adjustmentPrefix)) {
      final adjustmentId = reference.substring(adjustmentPrefix.length);
      for (final adjustment in _adjustments) {
        if (adjustment.id == adjustmentId &&
            transaction.id == 'worker_payroll_adjustment_$adjustmentId') {
          await deletePayrollAdjustment(
            adjustment: adjustment,
            databaseService: databaseService,
          );
          return true;
        }
      }
    }
    return false;
  }

  Future<void> deleteWorkerRecords({
    required String workerId,
    required ContractService contractService,
    required DatabaseService databaseService,
  }) async {
    await _ensureInitialized();
    final workerPayments = getPaymentsForWorker(workerId);
    for (final payment in workerPayments) {
      final linkedContractId =
          contractService.contractIdForPayrollPayment(payment.id);
      if (linkedContractId != null) {
        final account = databaseService.getAccount(workerId);
        await contractService.syncPayrollLaborPayment(
          paymentId: payment.id,
          workerId: workerId,
          workerName: account?.name ?? workerId,
          amount: payment.amount,
          date: payment.date,
          note: payment.note,
          contractId: null,
        );
      }
      await _box!.delete('payment_${payment.id}');
      await databaseService.deleteTransaction('worker_wage_${payment.id}');
    }

    for (final adjustment in getAdjustmentsForWorker(workerId)) {
      await databaseService
          .deleteTransaction('worker_payroll_adjustment_${adjustment.id}');
    }

    for (final record in getAttendanceForWorker(workerId)) {
      await databaseService.deleteTransaction(_attendanceTransactionId(record));
    }
    final workerRecords = _box!
        .toMap()
        .entries
        .where((entry) =>
            entry.value is Map && entry.value['workerId'] == workerId)
        .map((entry) => entry.key)
        .toList();
    for (final key in workerRecords) {
      await _box!.delete(key);
    }
    _loadFromBox();
  }

  Future<void> addPayrollAdjustment({
    required String workerId,
    required WorkerPayrollAdjustmentType type,
    required double amount,
    required String note,
    required DatabaseService databaseService,
    DateTime? date,
  }) async {
    await _ensureInitialized();
    if (type == WorkerPayrollAdjustmentType.bonus) {
      throw ArgumentError.value(
        type,
        'type',
        'Bonus entries are no longer supported.',
      );
    }
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(
          amount, 'amount', 'Adjustment must be positive.');
    }
    final account = _requireWorkerAccount(workerId, databaseService);
    final adjustment = WorkerPayrollAdjustment(
      id: _uuid.v4(),
      workerId: workerId,
      type: type,
      amount: amount,
      date: date ?? DateTime.now(),
      note: note.trim(),
    );

    final transaction = _adjustmentTransaction(adjustment, account.id);
    await databaseService.addTransaction(transaction);
    try {
      await _box!.put('adjustment_${adjustment.id}', adjustment.toMap());
    } catch (error) {
      await databaseService.deleteTransaction(transaction.id);
      rethrow;
    }
    _loadFromBox();
  }

  Transaction _adjustmentTransaction(
    WorkerPayrollAdjustment adjustment,
    String accountId, {
    Transaction? existing,
  }) {
    final isDeduction =
        adjustment.type == WorkerPayrollAdjustmentType.deduction;
    final label = switch (adjustment.type) {
      WorkerPayrollAdjustmentType.bonus => 'اجرت کا بونس',
      WorkerPayrollAdjustmentType.deduction => 'اجرت کی کٹوتی',
      WorkerPayrollAdjustmentType.fixedWork => 'مکمل کام کی اجرت',
    };
    return Transaction(
      id: 'worker_payroll_adjustment_${adjustment.id}',
      accountId: accountId,
      amount: adjustment.amount,
      type: isDeduction ? 'expense' : 'income',
      category: label,
      description: adjustment.note.isEmpty ? label : adjustment.note,
      date: adjustment.date,
      quantity: 1,
      rate: adjustment.amount,
      receivedAmount: 0,
      pendingAmount: isDeduction ? 0 : adjustment.amount,
      referenceNumber: 'WORKER_PAYROLL:ADJUSTMENT:${adjustment.id}',
      paymentMethod: 'credit',
      isPending: !isDeduction,
      createdAt: existing?.createdAt ?? adjustment.date,
      updatedAt: DateTime.now(),
    );
  }

  Future<void> _syncAdjustmentLedger(
    WorkerPayrollAdjustment adjustment,
    DatabaseService databaseService,
  ) async {
    final transactionId = 'worker_payroll_adjustment_${adjustment.id}';
    final existing = databaseService.getTransaction(transactionId);
    if (adjustment.type == WorkerPayrollAdjustmentType.bonus) {
      if (existing != null) {
        await databaseService.deleteTransaction(transactionId);
      }
      return;
    }
    final account = _requireWorkerAccount(adjustment.workerId, databaseService);
    final transaction = _adjustmentTransaction(
      adjustment,
      account.id,
      existing: existing,
    );
    if (existing == null) {
      await databaseService.addTransaction(transaction);
    } else {
      await databaseService.updateTransaction(transaction);
    }
  }

  Future<void> editPayrollAdjustment({
    required WorkerPayrollAdjustment adjustment,
    required WorkerPayrollAdjustmentType type,
    required double amount,
    required String note,
    required DatabaseService databaseService,
  }) async {
    await _ensureInitialized();
    if (type == WorkerPayrollAdjustmentType.bonus) {
      throw ArgumentError.value(
        type,
        'type',
        'Bonus entries are no longer supported.',
      );
    }
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(
          amount, 'amount', 'Adjustment must be positive.');
    }
    if (!_adjustments.any((entry) => entry.id == adjustment.id)) {
      throw StateError('Payroll adjustment not found: ${adjustment.id}');
    }
    final updated = WorkerPayrollAdjustment(
      id: adjustment.id,
      workerId: adjustment.workerId,
      type: type,
      amount: amount,
      date: adjustment.date,
      note: note.trim(),
    );
    final transactionId = 'worker_payroll_adjustment_${adjustment.id}';
    final existing = databaseService.getTransaction(transactionId);
    try {
      final account =
          _requireWorkerAccount(adjustment.workerId, databaseService);
      final transaction = _adjustmentTransaction(
        updated,
        account.id,
        existing: existing,
      );
      if (existing == null) {
        await databaseService.addTransaction(transaction);
      } else {
        await databaseService.updateTransaction(transaction);
      }
      await _box!.put('adjustment_${adjustment.id}', updated.toMap());
    } catch (error) {
      if (existing != null) {
        await databaseService.updateTransaction(existing);
      } else {
        await databaseService.deleteTransaction(transactionId);
      }
      await _box!.put('adjustment_${adjustment.id}', adjustment.toMap());
      rethrow;
    }
    _loadFromBox();
  }

  Future<void> deletePayrollAdjustment({
    required WorkerPayrollAdjustment adjustment,
    required DatabaseService databaseService,
  }) async {
    await _ensureInitialized();
    if (!_adjustments.any((entry) => entry.id == adjustment.id)) {
      throw StateError('Payroll adjustment not found: ${adjustment.id}');
    }
    final transactionId = 'worker_payroll_adjustment_${adjustment.id}';
    final existing = databaseService.getTransaction(transactionId);
    await databaseService.deleteTransaction(transactionId);
    try {
      await _box!.delete('adjustment_${adjustment.id}');
    } catch (error) {
      if (existing != null) {
        await databaseService.addTransaction(existing);
      }
      rethrow;
    }
    _loadFromBox();
  }
}
