import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/notification_model.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/models/transaction_model.dart' as model;
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/notification_service.dart';
import 'package:account_app/features/professions/add_project_transaction_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'language': 'en'});
  });

  testWidgets('can assign a profession transaction to a party account',
      (tester) async {
    final database = _FakeDatabaseService([_supplier]);
    final transaction = model.Transaction(
      id: 'profession-expense-1',
      accountId: 'default_account',
      amount: 1250,
      type: 'expense',
      category: 'EXP:Supplies',
      description: 'Seed purchase',
      date: DateTime(2026, 12, 1),
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    );

    await tester.pumpWidget(
      _testApp(
        AddProjectTransactionScreen(
          profession: _profession,
          transactionToEdit: transaction,
        ),
        database,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open transaction form'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('project-party-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_supplier.name).first);
    await tester.pumpAndSettle();

    final saveButton = find.text('Expense');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(database.updatedTransaction?.accountId, _supplier.id);
    expect(
      database.updatedTransaction?.partyLedgerSide,
      model.Transaction.partyLedgerPending,
    );
    expect(tester.takeException(), isNull);
  });
}

Widget _testApp(Widget screen, _FakeDatabaseService database) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<LanguageService>(
        create: (_) => LanguageService(),
      ),
      ChangeNotifierProvider<NotificationService>(
        create: (_) => _FakeNotificationService(),
      ),
      ChangeNotifierProvider<DatabaseService>.value(value: database),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => screen),
              );
            },
            child: const Text('Open transaction form'),
          ),
        ),
      ),
    ),
  );
}

class _FakeDatabaseService extends ChangeNotifier implements DatabaseService {
  _FakeDatabaseService(this._accounts);

  final List<Account> _accounts;
  model.Transaction? updatedTransaction;

  @override
  List<Account> getAccounts() => _accounts;

  @override
  List<model.Transaction> getAllTransactions() => [];

  @override
  model.Transaction? getTransaction(String id) => null;

  @override
  Profession? getProfession(String id) =>
      id == _profession.id ? _profession : null;

  @override
  Account? getAccount(String id) {
    for (final account in _accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  @override
  Future<bool> updateTransaction(model.Transaction transaction) async {
    updatedTransaction = transaction;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNotificationService extends ChangeNotifier
    implements NotificationService {
  @override
  List<AppNotification> get notifications => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _supplier = Account(
  id: 'supplier-1',
  name: 'Test supplier',
  phone: '',
  accountType: 'supplier',
  initialBalance: 0,
  balanceType: 'none',
  balance: 0,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

final _profession = Profession(
  id: 'season-1',
  name: 'Test season',
  categories: ['EXP:Supplies'],
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);
