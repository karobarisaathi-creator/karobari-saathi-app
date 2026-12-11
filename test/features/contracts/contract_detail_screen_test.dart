import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/contract_model.dart';
import 'package:account_app/core/models/transaction_model.dart' as model;
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/features/contracts/contract_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'language': 'en'});
  });

  testWidgets('incoming contract shows ordered totals and profit to date',
      (tester) async {
    final contract = _contract(isIncoming: true);
    await tester.pumpWidget(_testApp(
      contract,
      [
        _expense(contract.id, 500),
      ],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Contract total'), findsNothing);
    expect(find.text('Received'), findsOneWidget);
    expect(find.text('To receive'), findsNothing);
    expect(find.text('Milestones'), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
    expect(find.text('Profit so far'), findsNothing);

    final receivedY = tester.getTopLeft(find.text('Received').first).dy;
    final milestonesY = tester.getTopLeft(find.text('Milestones')).dy;
    final timeY = tester.getTopLeft(find.text('Time')).dy;
    expect(milestonesY, greaterThan(receivedY));
    expect(timeY, greaterThan(milestonesY));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Money Flow'));
    await tester.pumpAndSettle();
    expect(find.text('Contract total'), findsOneWidget);
    expect(find.text('Received'), findsNWidgets(2));
    expect(find.text('To receive'), findsOneWidget);
    expect(find.text('Profit so far'), findsOneWidget);
    expect(find.text(Formatters.formatCompact(4500)), findsOneWidget);

    await tester.tap(find.text('Money Flow'));
    await tester.pumpAndSettle();
    expect(find.text('Profit so far'), findsNothing);
  });

  testWidgets('outgoing contract labels payment direction and hides profit',
      (tester) async {
    final contract = _contract(isIncoming: false);
    await tester.pumpWidget(_testApp(
      contract,
      [
        _expense(contract.id, 500),
      ],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('To pay'), findsNothing);
    expect(find.text('Profit so far'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Money Flow'));
    await tester.pumpAndSettle();
    expect(find.text('Paid'), findsNWidgets(2));
    expect(find.text('To pay'), findsOneWidget);
    expect(find.text('Profit so far'), findsNothing);
  });
}

ContractModel _contract({required bool isIncoming}) {
  final date = DateTime(2026, 12, 1);
  return ContractModel(
    id: 'contract-1',
    partyId: '',
    partyName: 'Test customer',
    title: 'Test contract',
    totalAmount: 10000,
    isIncoming: isIncoming,
    startDate: date,
    payments: [
      ContractPayment(
        id: 'payment-1',
        amount: 6000,
        date: date,
        note: 'Installment',
      ),
    ],
    laborPayments: [
      ContractLaborPayment(
        id: 'labor-1',
        workerName: 'Test worker',
        amount: 1000,
        date: date,
        note: 'Wages',
      ),
    ],
    createdAt: date,
    updatedAt: date,
  );
}

model.Transaction _expense(String contractId, double amount) {
  final date = DateTime(2026, 12, 2);
  return model.Transaction(
    id: 'expense-1',
    accountId: 'account-1',
    amount: amount,
    type: 'expense',
    category: 'Materials',
    description: 'Materials',
    date: date,
    createdAt: date,
    updatedAt: date,
    contractId: contractId,
  );
}

Widget _testApp(ContractModel contract, List<model.Transaction> transactions) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<LanguageService>(
        create: (_) => LanguageService(),
      ),
      ChangeNotifierProvider<ContractService>(
        create: (_) => _FakeContractService(contract),
      ),
      ChangeNotifierProvider<DatabaseService>(
        create: (_) => _FakeDatabaseService(transactions),
      ),
    ],
    child: const MaterialApp(
      home: ContractDetailScreen(contractId: 'contract-1'),
    ),
  );
}

class _FakeContractService extends ChangeNotifier implements ContractService {
  _FakeContractService(this.contract);

  final ContractModel contract;

  @override
  List<ContractModel> get contracts => [contract];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDatabaseService extends ChangeNotifier implements DatabaseService {
  _FakeDatabaseService(this.transactions);

  @override
  final List<model.Transaction> transactions;

  @override
  List<Account> get accounts => const [];

  @override
  List<model.Transaction> getAllTransactions() => transactions;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
