import 'dart:io';

import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/transaction_model.dart';
import 'package:account_app/core/models/worker_payroll_model.dart';
import 'package:account_app/core/models/worker_model.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/worker_payroll_service.dart';
import 'package:account_app/core/services/worker_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory hiveDirectory;
  late WorkerPayrollService service;

  setUpAll(() async {
    hiveDirectory =
        await Directory.systemTemp.createTemp('worker-payroll-service-test-');
    Hive.init(hiveDirectory.path);
    service = WorkerPayrollService();
    for (var attempt = 0; service.isLoading && attempt < 100; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });

  tearDownAll(() async {
    service.dispose();
    await Hive.close();
    await hiveDirectory.delete(recursive: true);
  });

  test('reloads payroll records written by backup restore', () async {
    final box = await Hive.openBox('worker_payroll_box_v1');
    await box.put(
      'attendance-1',
      WorkerAttendanceRecord(
        id: 'attendance-1',
        workerId: 'worker-1',
        date: DateTime(2026, 11, 23),
        status: WorkerAttendanceStatus.present,
      ).toMap(),
    );

    for (var attempt = 0;
        service.attendance.isEmpty && attempt < 100;
        attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    expect(service.attendance, hasLength(1));
    expect(service.attendance.single.id, 'attendance-1');
  });

  test('reassigns payroll history and its ledger transactions to one account',
      () async {
    final box = await Hive.openBox('worker_payroll_box_v1');
    await box.clear();
    final date = DateTime(2026, 11, 23);
    final attendance = WorkerAttendanceRecord(
      id: 'attendance_old-worker_2026-11-23',
      workerId: 'old-worker',
      date: date,
      status: WorkerAttendanceStatus.present,
    );
    final rate = WorkerWageRate(
      id: 'rate_old-worker_2026-11-23',
      workerId: 'old-worker',
      type: WorkerWageType.daily,
      amount: 1500,
      effectiveFrom: date,
    );
    await box.put(attendance.id, attendance.toMap());
    await box.put(rate.id, rate.toMap());

    final transaction = Transaction(
      id: 'worker_wage_earned_${attendance.id}',
      accountId: 'old-worker',
      amount: 1500,
      type: 'income',
      category: 'حاضری کی واجب اجرت',
      description: 'حاضری کی واجب اجرت',
      date: date,
      referenceNumber:
          '${Transaction.workerWageAccrualReference}:${attendance.id}',
      createdAt: date,
      updatedAt: date,
    );
    final databaseService = _MemoryDatabaseService(
      accounts: {
        'worker-account': Account(
          id: 'worker-account',
          name: 'Ali',
          phone: '03001234567',
          category: 'worker',
          initialBalance: 0,
          balanceType: 'Receivable',
          balance: 0,
          createdAt: date,
          updatedAt: date,
        ),
      },
      transactions: [transaction],
    );

    await service.reassignWorkerId(
      fromWorkerId: 'old-worker',
      toWorkerId: 'worker-account',
      databaseService: databaseService,
    );

    expect(service.attendance.single.workerId, 'worker-account');
    expect(service.rates.single.workerId, 'worker-account');
    expect(databaseService.transactions.single.accountId, 'worker-account');
  });

  test('accrues hourly work with overtime and reconciles payroll ledger',
      () async {
    final box = await Hive.openBox('worker_payroll_box_v1');
    await box.clear();
    final date = DateTime(2026, 11, 24);
    final worker = Account(
      id: 'worker-hourly',
      name: 'Hourly Worker',
      phone: '',
      category: 'worker',
      initialBalance: 0,
      balanceType: 'Receivable',
      balance: 0,
      createdAt: date,
      updatedAt: date,
    );
    final databaseService = _MemoryDatabaseService(
      accounts: {worker.id: worker},
      transactions: [],
    );
    await service.setWageRate(
      workerId: worker.id,
      type: WorkerWageType.hourly,
      amount: 200,
      effectiveFrom: date,
      overtimeMultiplier: 1.5,
      databaseService: databaseService,
    );
    await service.saveAttendance(
      workerId: worker.id,
      date: date,
      status: WorkerAttendanceStatus.present,
      hoursWorked: 8,
      overtimeHours: 2,
      databaseService: databaseService,
    );

    final accrual = databaseService.getTransaction(
      'worker_wage_earned_attendance_worker-hourly_2026-11-24',
    );
    expect(accrual?.amount, 2200);
    expect(service.attendance.single.hoursWorked, 8);

    await service.saveAttendance(
      workerId: worker.id,
      date: date,
      status: WorkerAttendanceStatus.halfDay,
      hoursWorked: 4,
      overtimeHours: 0,
      databaseService: databaseService,
    );
    expect(
      databaseService
          .getTransaction(
            'worker_wage_earned_attendance_worker-hourly_2026-11-24',
          )
          ?.amount,
      800,
    );
  });

  test('keeps bonus entries out of the worker account ledger', () async {
    final box = await Hive.openBox('worker_payroll_box_v1');
    await box.clear();
    final date = DateTime(2026, 11, 25);
    final worker = Account(
      id: 'worker-adjustments',
      name: 'Adjusted Worker',
      phone: '',
      category: 'worker',
      initialBalance: 0,
      balanceType: 'Receivable',
      balance: 0,
      createdAt: date,
      updatedAt: date,
    );
    final databaseService = _MemoryDatabaseService(
      accounts: {worker.id: worker},
      transactions: [],
    );
    final legacyBonus = WorkerPayrollAdjustment(
      id: 'legacy-bonus',
      workerId: worker.id,
      type: WorkerPayrollAdjustmentType.bonus,
      amount: 500,
      note: 'Performance bonus',
      date: date,
    );
    await box.put('adjustment_${legacyBonus.id}', legacyBonus.toMap());
    await expectLater(
      service.addPayrollAdjustment(
        workerId: worker.id,
        type: WorkerPayrollAdjustmentType.bonus,
        amount: 500,
        note: 'Performance bonus',
        databaseService: databaseService,
        date: date,
      ),
      throwsArgumentError,
    );
    await service.addPayrollAdjustment(
      workerId: worker.id,
      type: WorkerPayrollAdjustmentType.deduction,
      amount: 100,
      note: 'Approved tool damage',
      databaseService: databaseService,
      date: date,
    );

    expect(service.adjustments, hasLength(2));
    expect(
      databaseService.getTransaction(
        'worker_payroll_adjustment_${service.adjustments.firstWhere((entry) => entry.type == WorkerPayrollAdjustmentType.bonus).id}',
      ),
      isNull,
    );
    final bonus = service.adjustments.singleWhere(
      (entry) => entry.type == WorkerPayrollAdjustmentType.bonus,
    );
    await databaseService.addTransaction(
      Transaction(
        id: 'worker_payroll_adjustment_${bonus.id}',
        accountId: worker.id,
        amount: 500,
        type: 'income',
        category: 'اجرت کا بونس',
        description: 'Performance bonus',
        date: date,
        referenceNumber: 'WORKER_PAYROLL:ADJUSTMENT:${bonus.id}',
        createdAt: date,
        updatedAt: date,
      ),
    );
    await service.reconcileWorkerLedger(
      workerId: worker.id,
      databaseService: databaseService,
    );
    expect(
      databaseService.getTransaction('worker_payroll_adjustment_${bonus.id}'),
      isNull,
    );
    expect(
      databaseService.transactions
          .singleWhere((entry) => entry.category == 'اجرت کی کٹوتی')
          .type,
      'expense',
    );

    await service.editPayrollAdjustment(
      adjustment: bonus,
      type: WorkerPayrollAdjustmentType.fixedWork,
      amount: 800,
      note: 'Completed fitting job',
      databaseService: databaseService,
    );
    expect(
      databaseService
          .getTransaction('worker_payroll_adjustment_${bonus.id}')
          ?.amount,
      800,
    );
    final fixedWork = service.adjustments.singleWhere(
        (entry) => entry.type == WorkerPayrollAdjustmentType.fixedWork);
    await service.deletePayrollAdjustment(
      adjustment: fixedWork,
      databaseService: databaseService,
    );
    expect(service.adjustments, hasLength(1));
    expect(
      databaseService.getTransaction(
        'worker_payroll_adjustment_${bonus.id}',
      ),
      isNull,
    );
    final deduction = service.adjustments.single;
    await databaseService.deleteTransaction(
      'worker_payroll_adjustment_${deduction.id}',
    );
    await service.reconcileWorkerLedger(
      workerId: worker.id,
      databaseService: databaseService,
    );
    expect(
      databaseService
          .getTransaction('worker_payroll_adjustment_${deduction.id}')
          ?.amount,
      100,
    );
  });

  test('rejects new bonus payments but cleans legacy bonus entries', () async {
    final box = await Hive.openBox('worker_payroll_box_v1');
    await box.clear();
    final date = DateTime(2026, 11, 26);
    final worker = Account(
      id: 'worker-bonus-payment',
      name: 'Bonus Worker',
      phone: '',
      category: 'worker',
      initialBalance: 0,
      balanceType: 'Receivable',
      balance: 0,
      createdAt: date,
      updatedAt: date,
    );
    final databaseService = _MemoryDatabaseService(
      accounts: {worker.id: worker},
      transactions: [],
    );
    final contractService = _TestContractService();

    await expectLater(
      service.addWagePayment(
        workerId: worker.id,
        amount: 350,
        note: 'Excellent work',
        contractId: null,
        contractService: contractService,
        databaseService: databaseService,
        date: date,
        type: WorkerWagePaymentType.bonus,
      ),
      throwsArgumentError,
    );
    final legacyBonus = WorkerWagePayment(
      id: 'legacy-bonus-payment',
      workerId: worker.id,
      amount: 350,
      date: date,
      note: 'Excellent work',
      type: WorkerWagePaymentType.bonus,
    );
    await box.put('payment_${legacyBonus.id}', legacyBonus.toMap());
    for (var attempt = 0;
        !service.payments.any((entry) => entry.id == legacyBonus.id) &&
            attempt < 100;
        attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    final loadedBonus = service.payments.singleWhere(
      (entry) => entry.id == legacyBonus.id,
    );
    expect(loadedBonus.type, WorkerWagePaymentType.bonus);
    expect(databaseService.transactions, isEmpty);
    final legacyBonusTransaction = Transaction(
      id: 'worker_wage_${legacyBonus.id}',
      accountId: worker.id,
      amount: 350,
      type: 'expense',
      category: 'اجرت کا بونس',
      description: 'Excellent work',
      date: date,
      referenceNumber:
          '${Transaction.workerWagePaymentReference}:${legacyBonus.id}',
      createdAt: date,
      updatedAt: date,
    );
    await databaseService.addTransaction(legacyBonusTransaction);
    await service.removeBonusEntriesFromLedger(
      workerId: worker.id,
      databaseService: databaseService,
      contractService: contractService,
    );
    expect(databaseService.transactions, isEmpty);
    await expectLater(
      service.editWagePayment(
        payment: loadedBonus,
        amount: 450,
        note: 'Updated performance bonus',
        type: WorkerWagePaymentType.bonus,
        contractId: null,
        date: DateTime(2026, 11, 27),
        contractService: contractService,
        databaseService: databaseService,
      ),
      throwsArgumentError,
    );
    await service.deleteWagePayment(
      payment: loadedBonus,
      contractService: contractService,
      databaseService: databaseService,
    );
    expect(service.payments, isEmpty);
    expect(databaseService.transactions, isEmpty);
    await box.clear();
  });

  test('recovers legacy worker type without losing the overwritten profession',
      () async {
    final workerBox = await Hive.openBox('workers_box_v1');
    await workerBox.clear();
    final date = DateTime(2026, 11, 23);
    final worker = WorkerModel(
      id: 'legacy-worker',
      name: 'Ali',
      phone: '03001234567',
      skill: '',
      createdAt: date,
    );
    await workerBox.put(worker.id, worker.toMap());
    final workerService = WorkerService();
    await workerService.ensureInitialized();

    final databaseService = _MemoryDatabaseService(
      accounts: {
        worker.id: Account(
          id: worker.id,
          name: worker.name,
          phone: worker.phone,
          category: 'Electrician',
          initialBalance: 0,
          balanceType: 'none',
          balance: 0,
          createdAt: date,
          updatedAt: date,
        ),
      },
      transactions: [],
    );

    final accounts = await workerService.ensureWorkerAccounts(databaseService);

    expect(accounts.single.accountType, 'worker');
    expect(accounts.single.profession, 'Electrician');
    expect(databaseService.getAccount(worker.id)!.accountType, 'worker');
    await workerBox.clear();
  });
}

class _TestContractService extends ChangeNotifier implements ContractService {
  @override
  String? contractIdForPayrollPayment(String paymentId) => null;

  @override
  String? contractNameForId(String? contractId) => null;

  @override
  Future<void> syncPayrollLaborPayment({
    required String paymentId,
    required String workerId,
    required String workerName,
    required double amount,
    required DateTime date,
    required String note,
    required String? contractId,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryDatabaseService implements DatabaseService {
  _MemoryDatabaseService({
    required Map<String, Account> accounts,
    required List<Transaction> transactions,
  })  : _accountById = accounts,
        _transactions = transactions;

  final Map<String, Account> _accountById;
  final List<Transaction> _transactions;

  @override
  List<Account> get accounts => List.unmodifiable(_accountById.values);

  @override
  List<Transaction> get transactions => List.unmodifiable(_transactions);

  @override
  Account? getAccount(String id) => _accountById[id];

  @override
  List<Transaction> getAllTransactions() => List.unmodifiable(_transactions);

  @override
  Transaction? getTransaction(String id) {
    for (final transaction in _transactions) {
      if (transaction.id == id) return transaction;
    }
    return null;
  }

  @override
  Future<bool> updateTransaction(Transaction transaction) async {
    final index =
        _transactions.indexWhere((existing) => existing.id == transaction.id);
    if (index < 0) {
      _transactions.add(transaction);
    } else {
      _transactions[index] = transaction;
    }
    return true;
  }

  @override
  Future<bool> addTransaction(Transaction transaction) async {
    _transactions.add(transaction);
    return true;
  }

  @override
  Future<void> deleteTransaction(String transactionId) async {
    _transactions.removeWhere((transaction) => transaction.id == transactionId);
  }

  @override
  Future<void> updateAccount(Account account) async {
    _accountById[account.id] = account;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
