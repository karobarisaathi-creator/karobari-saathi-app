import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/contract_model.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/models/stock_item_model.dart';
import 'package:account_app/core/models/transaction_model.dart' as model;
import 'package:account_app/core/models/worker_payroll_model.dart';
import 'package:account_app/core/models/notification_model.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/notification_service.dart';
import 'package:account_app/core/services/stock_service.dart';
import 'package:account_app/core/services/worker_payroll_service.dart';
import 'package:account_app/features/accounts/add_transaction_screen.dart';
import 'package:account_app/core/widgets/party_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'language': 'en'});
  });

  testWidgets('general mode keeps the itemized transaction form',
      (tester) async {
    await tester.pumpWidget(_testApp(const AddTransactionScreen()));
    await tester.pumpAndSettle();

    expect(find.text('General Transaction'), findsOneWidget);
    expect(find.text('Bill Number'), findsOneWidget);
    expect(find.text('Items & Total Amount'), findsOneWidget);
    expect(find.text('Payment / receipt method'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('party payment mode shows only the payment action',
      (tester) async {
    await tester.pumpWidget(_testApp(
      const AddTransactionScreen(
        mode: AddTransactionMode.partySettlement,
        fixedTransactionType: 'expense',
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Bill Number'), findsOneWidget);
    expect(find.text('Test profession'), findsOneWidget);
    expect(find.text('Items & Total Amount'), findsOneWidget);
    expect(find.text('Save payment'), findsOneWidget);
    expect(find.text('Save receipt'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('party receipt mode shows only the receipt action',
      (tester) async {
    await tester.pumpWidget(_testApp(
      const AddTransactionScreen(
        mode: AddTransactionMode.partySettlement,
        fixedTransactionType: 'income',
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Save receipt'), findsOneWidget);
    expect(find.text('Save payment'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('worker mode uses a note and hides bill and item controls',
      (tester) async {
    await tester.pumpWidget(_testApp(
      const AddTransactionScreen(
        mode: AddTransactionMode.workerWagePayment,
        fixedTransactionType: 'expense',
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Bill Number'), findsNothing);
    expect(find.text('Items & Total Amount'), findsNothing);
    expect(find.text('Wage details'), findsOneWidget);
    expect(find.text('Note (optional)'), findsOneWidget);
    expect(find.text('Pay wages'), findsOneWidget);
    expect(find.text('Wage payment'), findsOneWidget);
    expect(find.text('Advance'), findsOneWidget);
    expect(find.text('Bonus'), findsNothing);
    expect(find.text('Payment method'), findsOneWidget);
    expect(find.text('Related contract'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('worker selector appears below the date card', (tester) async {
    await tester.pumpWidget(_testApp(
      const AddTransactionScreen(
        mode: AddTransactionMode.workerWagePayment,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Select worker'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Select worker')).dy,
      greaterThan(tester.getTopLeft(find.text('Date')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('worker payment edit uses the payment form and values',
      (tester) async {
    final payment = WorkerWagePayment(
      id: 'payment-1',
      workerId: _testWorker.id,
      amount: 350,
      date: DateTime(2026, 11, 26),
      note: 'Excellent work',
      type: WorkerWagePaymentType.wage,
    );
    final transaction = model.Transaction(
      id: 'worker_wage_${payment.id}',
      accountId: _testWorker.id,
      amount: payment.amount,
      type: 'expense',
      category: 'مزدوری',
      description: payment.note,
      date: payment.date,
      referenceNumber:
          '${model.Transaction.workerWagePaymentReference}:${payment.id}',
      createdAt: payment.date,
      updatedAt: payment.date,
    );
    await tester.pumpWidget(_testApp(
      AddTransactionScreen(
        account: _testWorker,
        transactionToEdit: transaction,
        workerWagePaymentToEdit: payment,
        fixedTransactionType: 'expense',
        mode: AddTransactionMode.workerWagePayment,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Update payment'), findsOneWidget);
    expect(find.text('350'), findsOneWidget);
    expect(find.text('Excellent work'), findsOneWidget);
    expect(find.text('Bonus'), findsNothing);
    final workerCard = tester.widget<PartyCard>(find.byType(PartyCard));
    expect(workerCard.party.profileImage, _testWorker.profileImage);
    expect(find.text('To Receive'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('contract installment mode hides item selection', (tester) async {
    await tester.pumpWidget(_testApp(
      const AddTransactionScreen(
        mode: AddTransactionMode.contractInstallment,
        fixedTransactionType: 'income',
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Bill Number'), findsNothing);
    expect(find.text('Items & Total Amount'), findsNothing);
    expect(find.text('Installment details'), findsOneWidget);
    expect(find.text('Note (optional)'), findsOneWidget);
    expect(find.text('Receive installment'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('payroll adjustment mode saves a deduction for the worker',
      (tester) async {
    final payrollService = _FakeWorkerPayrollService();
    await tester.pumpWidget(
      _testApp(
        AddTransactionScreen(
          account: _testWorker,
          mode: AddTransactionMode.workerPayrollAdjustment,
        ),
        payrollService: payrollService,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Worker Payroll Entry'), findsOneWidget);
    expect(find.text('Entry type'), findsOneWidget);
    expect(find.text('Save payroll entry'), findsOneWidget);
    expect(find.text('Bill Number'), findsNothing);
    expect(find.text('Items & Total Amount'), findsNothing);

    await tester
        .tap(find.byType(DropdownButtonFormField<WorkerPayrollAdjustmentType>));
    await tester.pumpAndSettle();
    expect(find.text('Bonus'), findsNothing);
    await tester.tap(find.text('Deduction').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '250');
    await tester.enterText(
      find.widgetWithText(TextField, 'Reason / details'),
      'Damaged tools',
    );
    await tester.tap(find.text('Save payroll entry'));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    expect(payrollService.savedWorkerId, _testWorker.id);
    expect(payrollService.savedType, WorkerPayrollAdjustmentType.deduction);
    expect(payrollService.savedAmount, 250);
    expect(payrollService.savedNote, 'Damaged tools');
    expect(tester.takeException(), isNull);
  });
}

final _testWorker = Account(
  id: 'worker-1',
  name: 'Test worker',
  phone: '',
  accountType: 'worker',
  initialBalance: 500,
  balanceType: 'Receivable',
  balance: 0,
  profileImage: 'assets/avatars/avatar.svg',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

Widget _testApp(
  AddTransactionScreen screen, {
  _FakeWorkerPayrollService? payrollService,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<LanguageService>(
        create: (_) => LanguageService(),
      ),
      ChangeNotifierProvider<DatabaseService>(
        create: (_) => _FakeDatabaseService(),
      ),
      ChangeNotifierProvider<StockService>(
        create: (_) => _FakeStockService(),
      ),
      ChangeNotifierProvider<ContractService>(
        create: (_) => _FakeContractService(),
      ),
      ChangeNotifierProvider<WorkerPayrollService>(
        create: (_) => payrollService ?? _FakeWorkerPayrollService(),
      ),
      ChangeNotifierProvider<NotificationService>(
        create: (_) => _FakeNotificationService(),
      ),
    ],
    child: MaterialApp(home: screen),
  );
}

class _FakeDatabaseService extends ChangeNotifier implements DatabaseService {
  @override
  List<Profession> getMasterProfessions() => [
        Profession(
          id: 'profession-1',
          name: 'Test profession',
          categories: [],
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      ];

  @override
  List<Profession> getSeasons(String parentId) => [];

  @override
  List<model.Transaction> getAllTransactions() => [];

  @override
  List<Account> getAccounts() => [];

  @override
  Account? getAccount(String id) => id == _testWorker.id ? _testWorker : null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNotificationService extends ChangeNotifier
    implements NotificationService {
  @override
  List<AppNotification> get notifications => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStockService extends ChangeNotifier implements StockService {
  @override
  List<StockItem> get items => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeContractService extends ChangeNotifier implements ContractService {
  @override
  List<ContractModel> get contracts => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWorkerPayrollService extends ChangeNotifier
    implements WorkerPayrollService {
  String? savedWorkerId;
  WorkerPayrollAdjustmentType? savedType;
  double? savedAmount;
  String? savedNote;

  @override
  Future<void> addPayrollAdjustment({
    required String workerId,
    required WorkerPayrollAdjustmentType type,
    required double amount,
    required String note,
    required DatabaseService databaseService,
    DateTime? date,
  }) async {
    savedWorkerId = workerId;
    savedType = type;
    savedAmount = amount;
    savedNote = note;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
