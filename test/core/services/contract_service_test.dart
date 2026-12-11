import 'dart:io';

import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/contract_model.dart';
import 'package:account_app/core/models/transaction_model.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/utils/account_balance_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory hiveDirectory;
  late ContractService contractService;

  setUpAll(() async {
    hiveDirectory =
        await Directory.systemTemp.createTemp('contract-service-test-');
    Hive.init(hiveDirectory.path);
    contractService = ContractService();
  });

  tearDownAll(() async {
    contractService.dispose();
    await Hive.close();
    await hiveDirectory.delete(recursive: true);
  });

  test('syncs payroll payments into one contract and moves/removes them',
      () async {
    final now = DateTime(2026, 11, 20);
    final firstContract = ContractModel(
      id: 'contract-1',
      partyId: 'party',
      partyName: 'Customer',
      title: 'Kitchen',
      totalAmount: 10000,
      startDate: now,
      createdAt: now,
      updatedAt: now,
    );
    final secondContract = firstContract.copyWith(
      title: 'Store',
      updatedAt: now,
    );
    await contractService.addContract(firstContract);
    await contractService.addContract(
      ContractModel(
        id: 'contract-2',
        partyId: secondContract.partyId,
        partyName: secondContract.partyName,
        title: secondContract.title,
        totalAmount: secondContract.totalAmount,
        startDate: secondContract.startDate,
        createdAt: secondContract.createdAt,
        updatedAt: secondContract.updatedAt,
      ),
    );

    await contractService.syncPayrollLaborPayment(
      paymentId: 'payment-1',
      workerId: 'worker-1',
      workerName: 'Ali',
      amount: 1500,
      date: now,
      note: 'Advance',
      contractId: firstContract.id,
    );
    await contractService.syncPayrollLaborPayment(
      paymentId: 'payment-1',
      workerId: 'worker-1',
      workerName: 'Ali',
      amount: 2000,
      date: now,
      note: 'Updated',
      contractId: firstContract.id,
    );

    var linked = contractService.contracts
        .singleWhere((contract) => contract.id == firstContract.id);
    expect(linked.totalLaborPaid, 2000);
    expect(linked.laborPayments, hasLength(1));
    expect(contractService.contractIdForPayrollPayment('payment-1'),
        firstContract.id);

    await contractService.syncPayrollLaborPayment(
      paymentId: 'payment-1',
      workerId: 'worker-1',
      workerName: 'Ali',
      amount: 2000,
      date: now,
      note: 'Updated',
      contractId: 'contract-2',
    );
    expect(
      contractService.contracts
          .singleWhere((contract) => contract.id == firstContract.id)
          .totalLaborPaid,
      0,
    );
    expect(
      contractService.contracts
          .singleWhere((contract) => contract.id == 'contract-2')
          .totalLaborPaid,
      2000,
    );

    await contractService.syncPayrollLaborPayment(
      paymentId: 'payment-1',
      workerId: 'worker-1',
      workerName: 'Ali',
      amount: 2000,
      date: now,
      note: 'Updated',
      contractId: null,
    );
    expect(
      contractService.contracts
          .every((contract) => contract.laborPayments.isEmpty),
      isTrue,
    );
    expect(contractService.contractIdForPayrollPayment('payment-1'), isNull);
  });

  test('completed work can still collect an outstanding client balance',
      () async {
    final now = DateTime(2026, 11, 20);
    final contract = ContractModel(
      id: 'completed-contract',
      partyId: 'customer',
      partyName: 'Customer',
      title: 'Finished project',
      totalAmount: 10000,
      status: 'completed',
      startDate: now,
      createdAt: now,
      updatedAt: now,
    );
    await contractService.addContract(contract);

    final databaseService = _NoopDatabaseService();
    await contractService.addClientPayment(
      contractId: contract.id,
      amount: 2500,
      note: 'Final collection',
      databaseService: databaseService,
    );
    final savedContract =
        contractService.contracts.singleWhere((item) => item.id == contract.id);
    final paymentTransaction = databaseService.getTransaction(
      'contract_${contract.id}_${savedContract.payments.single.id}',
    );
    expect(paymentTransaction?.contractId, contract.id);
    expect(paymentTransaction?.contractName, contract.title);
    expect(
      databaseService
          .getTransaction('contract_charge_${contract.id}')
          ?.pendingAmount,
      7500,
    );

    final updatedContract =
        contractService.contracts.singleWhere((item) => item.id == contract.id);
    expect(updatedContract.status, 'completed');
    expect(updatedContract.totalPaid, 2500);
    expect(updatedContract.remainingBalance, 7500);
    await expectLater(
      contractService.addClientPayment(
        contractId: contract.id,
        amount: 8000,
        note: 'Over collection',
        databaseService: _NoopDatabaseService(),
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('editing a given contract preserves direction and paid amount limits',
      () async {
    final now = DateTime(2026, 11, 20);
    final contract = ContractModel(
      id: 'given-contract',
      partyId: 'contractor',
      partyName: 'Contractor',
      title: 'Roof repair',
      totalAmount: 10000,
      isIncoming: false,
      startDate: now,
      payments: [
        ContractPayment(
          id: 'installment-1',
          amount: 3000,
          date: now,
          note: 'Advance',
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
    await contractService.addContract(contract);

    await expectLater(
      contractService.updateContract(contract.copyWith(isIncoming: true)),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      contractService.updateContract(contract.copyWith(partyId: 'another')),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      contractService.updateContract(contract.copyWith(totalAmount: 2500)),
      throwsA(isA<StateError>()),
    );

    final unchanged =
        contractService.contracts.singleWhere((item) => item.id == contract.id);
    expect(unchanged.isIncoming, isFalse);
    expect(unchanged.totalAmount, 10000);
  });

  test('cannot record a contract installment without a linked party account',
      () async {
    final now = DateTime(2026, 11, 20);
    await contractService.addContract(
      ContractModel(
        id: 'unlinked-contract',
        partyId: '',
        partyName: 'Unlinked Party',
        title: 'Unlinked work',
        totalAmount: 10000,
        startDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    );

    await expectLater(
      contractService.addClientPayment(
        contractId: 'unlinked-contract',
        amount: 1000,
        note: 'Advance',
        databaseService: _NoopDatabaseService(),
      ),
      throwsA(isA<StateError>()),
    );
  });

  test(
      'records, edits, and deletes an advance in the contract and party ledger',
      () async {
    final now = DateTime(2026, 11, 20);
    final databaseService = _NoopDatabaseService();
    final contract = ContractModel(
      id: 'contract-with-advance',
      partyId: 'customer',
      partyName: 'Customer',
      title: 'Painting',
      totalAmount: 1000,
      advanceAmount: 200,
      startDate: now,
      createdAt: now,
      updatedAt: now,
    );

    await contractService.addContract(
      contract,
      databaseService: databaseService,
    );

    final saved =
        contractService.contracts.singleWhere((item) => item.id == contract.id);
    expect(saved.totalPaid, 200);
    expect(saved.remainingBalance, 800);
    expect(saved.payments.single.id, 'advance_${contract.id}');
    expect(
      AccountBalanceUtils.ledgerBalance(databaseService.transactions),
      800,
    );
    expect(
      databaseService.transactions.map((transaction) => transaction.id),
      containsAll([
        'contract_charge_${contract.id}',
        'contract_${contract.id}_advance_${contract.id}',
      ]),
    );
    final editedDate = now.add(const Duration(days: 1));
    await contractService.editClientPayment(
      contractId: contract.id,
      paymentId: saved.payments.single.id,
      amount: 300,
      note: 'Updated advance',
      databaseService: databaseService,
      date: editedDate,
      paymentMethod: 'bank_transfer',
    );
    final edited =
        contractService.contracts.singleWhere((item) => item.id == contract.id);
    final advanceTransaction = databaseService.getTransaction(
      'contract_${contract.id}_advance_${contract.id}',
    );
    expect(edited.advanceAmount, 300);
    expect(edited.totalPaid, 300);
    expect(edited.payments.single.date, editedDate);
    expect(advanceTransaction?.paymentMethod, 'bank_transfer');
    expect(advanceTransaction?.date, editedDate);

    await contractService.deleteClientPayment(
      contractId: contract.id,
      paymentId: edited.payments.single.id,
      databaseService: databaseService,
    );
    final deleted =
        contractService.contracts.singleWhere((item) => item.id == contract.id);
    expect(deleted.advanceAmount, 0);
    expect(deleted.totalPaid, 0);
    expect(
      databaseService.getTransaction(
        'contract_${contract.id}_advance_${contract.id}',
      ),
      isNull,
    );
  });

  test('open amount contract accepts a recorded advance without an estimate',
      () async {
    final now = DateTime(2026, 11, 20);
    final databaseService = _NoopDatabaseService();
    final contract = ContractModel(
      id: 'open-contract-with-advance',
      partyId: 'customer',
      partyName: 'Customer',
      title: 'Repair',
      totalAmount: 0,
      isOpenAmount: true,
      advanceAmount: 250,
      startDate: now,
      createdAt: now,
      updatedAt: now,
    );

    await contractService.addContract(
      contract,
      databaseService: databaseService,
    );

    final saved =
        contractService.contracts.singleWhere((item) => item.id == contract.id);
    expect(saved.totalPaid, 250);
    expect(saved.remainingBalance, 0);
    expect(databaseService.transactions, hasLength(1));
    expect(databaseService.transactions.single.id,
        'contract_${contract.id}_advance_${contract.id}');
  });

  test('fixed amount contracts reject advances greater than the contract',
      () async {
    final now = DateTime(2026, 11, 20);
    await expectLater(
      contractService.addContract(
        ContractModel(
          id: 'invalid-advance-contract',
          partyId: 'customer',
          partyName: 'Customer',
          title: 'Repair',
          totalAmount: 100,
          advanceAmount: 101,
          startDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      ),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('labor payment is linked to the selected worker ledger account',
      () async {
    final now = DateTime(2026, 11, 20);
    final databaseService = _NoopDatabaseService();
    final worker = Account(
      id: 'worker-account',
      name: 'Ali Worker',
      phone: '',
      accountType: 'worker',
      initialBalance: 0,
      balanceType: 'debit',
      balance: 0,
      createdAt: now,
      updatedAt: now,
    );
    databaseService.seedAccount(worker);
    final contract = ContractModel(
      id: 'labor-ledger-link',
      partyId: 'customer',
      partyName: 'Customer',
      title: 'Kitchen',
      totalAmount: 10000,
      startDate: now,
      createdAt: now,
      updatedAt: now,
    );
    await contractService.addContract(contract);

    await contractService.addLaborPayment(
      contractId: contract.id,
      workerId: worker.id,
      amount: 750,
      note: 'Daily wages',
      databaseService: databaseService,
    );

    final savedContract =
        contractService.contracts.singleWhere((item) => item.id == contract.id);
    final laborPayment = savedContract.laborPayments.single;
    final ledgerTransaction = databaseService.getTransaction(
      'labor_${contract.id}_${laborPayment.id}',
    );
    expect(laborPayment.workerId, worker.id);
    expect(laborPayment.workerName, worker.name);
    expect(laborPayment.amount, 750);
    expect(ledgerTransaction?.accountId, worker.id);
    expect(ledgerTransaction?.type, 'expense');
    expect(ledgerTransaction?.amount, 750);
  });

  test('reassigning a worker account updates linked contract labor records',
      () async {
    final now = DateTime(2026, 11, 20);
    final contract = ContractModel(
      id: 'worker-id-migration',
      partyId: 'customer',
      partyName: 'Customer',
      title: 'Kitchen',
      totalAmount: 10000,
      startDate: now,
      laborPayments: [
        ContractLaborPayment(
          id: 'labor-1',
          workerName: 'Ali',
          amount: 500,
          date: now,
          note: 'Wage',
          workerId: 'old-worker-id',
          workerPayrollPaymentId: 'payment-1',
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
    await contractService.addContract(contract);

    await contractService.reassignPayrollWorkerId(
      fromWorkerId: 'old-worker-id',
      toWorkerId: 'worker-account-id',
    );

    final laborPayment = contractService.contracts
        .singleWhere((c) => c.id == contract.id)
        .laborPayments
        .single;
    expect(laborPayment.workerId, 'worker-account-id');
    expect(laborPayment.workerPayrollPaymentId, 'payment-1');
    expect(laborPayment.amount, 500);
  });

  test('deleting a contract unlinks but keeps its expense transaction',
      () async {
    final now = DateTime(2026, 11, 20);
    final contract = ContractModel(
      id: 'contract-with-expense',
      partyId: 'customer',
      partyName: 'Customer',
      title: 'Kitchen',
      totalAmount: 10000,
      startDate: now,
      createdAt: now,
      updatedAt: now,
    );
    final databaseService = _NoopDatabaseService()
      ..seedTransaction(
        Transaction(
          id: 'material-expense',
          accountId: 'default_account',
          amount: 1250,
          type: 'expense',
          category: 'EXP:Materials',
          description: 'Cement',
          date: now,
          createdAt: now,
          updatedAt: now,
          contractId: contract.id,
          contractName: contract.title,
        ),
      );
    await contractService.addContract(contract);

    await contractService.deleteContract(
      contract.id,
      databaseService: databaseService,
    );

    expect(
      databaseService.transactions.single.contractId,
      isNull,
    );
    expect(databaseService.transactions.single.contractName, isNull);
    expect(databaseService.transactions.single.amount, 1250);
    expect(
      contractService.contracts.any((item) => item.id == contract.id),
      isFalse,
    );
  });

  test('open amount contract allows payments without cap and finalizes safely',
      () async {
    final now = DateTime(2026, 11, 20);
    final openContract = ContractModel(
      id: 'open-workshop-job',
      partyId: 'customer',
      partyName: 'Workshop Client',
      title: 'Gate Welding',
      totalAmount: 0,
      isOpenAmount: true,
      startDate: now,
      createdAt: now,
      updatedAt: now,
    );
    await contractService.addContract(openContract);

    expect(openContract.remainingBalance, 0.0);

    final databaseService = _NoopDatabaseService();
    await contractService.addClientPayment(
      contractId: openContract.id,
      amount: 1500,
      note: 'Advance',
      databaseService: databaseService,
    );
    await contractService.addClientPayment(
      contractId: openContract.id,
      amount: 2500,
      note: 'Extra work',
      databaseService: databaseService,
    );

    var saved = contractService.contracts
        .singleWhere((item) => item.id == openContract.id);
    expect(saved.totalPaid, 4000);
    expect(saved.remainingBalance, 0.0);

    await contractService.editClientPayment(
      contractId: openContract.id,
      paymentId: saved.payments.first.id,
      amount: 2000,
      note: 'Updated advance',
      databaseService: databaseService,
    );

    saved = contractService.contracts
        .singleWhere((item) => item.id == openContract.id);
    expect(saved.totalPaid, 4500);

    // Finalizing below already paid amount must fail when locking as fixed.
    await expectLater(
      contractService.updateContract(
        saved.copyWith(totalAmount: 4000, isOpenAmount: false),
      ),
      throwsA(isA<StateError>()),
    );

    // Finalizing at or above totalPaid succeeds and enforces fixed cap afterwards.
    await contractService.updateContract(
      saved.copyWith(totalAmount: 5500, isOpenAmount: false),
    );
    saved = contractService.contracts
        .singleWhere((item) => item.id == openContract.id);
    expect(saved.isOpenAmount, isFalse);
    expect(saved.remainingBalance, 1000);

    await expectLater(
      contractService.addClientPayment(
        contractId: openContract.id,
        amount: 1200,
        note: 'Too much',
        databaseService: databaseService,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('ContractModel.fromMap defaults isOpenAmount to false and round-trips',
      () {
    final now = DateTime(2026, 11, 20);
    final legacy = ContractModel.fromMap({
      'id': 'legacy-1',
      'partyId': 'p1',
      'partyName': 'Ali',
      'title': 'Legacy Contract',
      'totalAmount': 5000,
      'startDate': now.toIso8601String(),
      'createdAt': now.toIso8601String(),
      'updatedAt': now.toIso8601String(),
    });
    expect(legacy.isOpenAmount, isFalse);

    final open = legacy.copyWith(isOpenAmount: true, totalAmount: 0);
    final roundTrip = ContractModel.fromMap(open.toMap());
    expect(roundTrip.isOpenAmount, isTrue);
    expect(roundTrip.totalAmount, 0);
    expect(roundTrip.remainingBalance, 0);
  });
}

class _NoopDatabaseService implements DatabaseService {
  final List<Transaction> _transactions = [];
  final List<Account> _accounts = [];

  @override
  List<Transaction> get transactions => List.unmodifiable(_transactions);

  @override
  List<Account> get accounts => List.unmodifiable(_accounts);

  void seedAccount(Account account) {
    _accounts.add(account);
  }

  void seedTransaction(Transaction transaction) {
    _transactions.add(transaction);
  }

  @override
  Future<bool> addTransaction(Transaction transaction) async {
    _transactions.add(transaction);
    return true;
  }

  @override
  Transaction? getTransaction(String id) {
    for (final item in _transactions) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<bool> updateTransaction(Transaction transaction) async {
    final index = _transactions.indexWhere((item) => item.id == transaction.id);
    if (index >= 0) _transactions[index] = transaction;
    return true;
  }

  @override
  Future<bool> deleteTransaction(String id) async {
    _transactions.removeWhere((item) => item.id == id);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
