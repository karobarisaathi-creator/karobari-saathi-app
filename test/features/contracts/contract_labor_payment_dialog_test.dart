import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/features/contracts/contract_labor_payment_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final date = DateTime(2026, 12, 7);
  final workers = List.generate(
    5,
    (index) => Account(
      id: 'worker-$index',
      name: index == 0 ? 'Ali Worker' : 'Ali Worker $index',
      phone: '',
      accountType: 'worker',
      initialBalance: 0,
      balanceType: 'debit',
      balance: 0,
      createdAt: date,
      updatedAt: date,
    ),
  );

  Future<void> openDialog(
    WidgetTester tester, {
    required ValueChanged<ContractLaborPaymentDraft?> onResult,
  }) async {
    SharedPreferences.setMockInitialValues({'language': 'en'});
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => LanguageService(),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  final result = await showDialog<ContractLaborPaymentDraft>(
                    context: context,
                    builder: (_) => ContractLaborPaymentDialog(
                      isUrdu: false,
                      isEditing: false,
                      workerAccounts: workers,
                      initialWorker: null,
                      initialWorkerName: '',
                      initialAmount: null,
                      initialNote: '',
                    ),
                  );
                  onResult(result);
                },
                child: const Text('Open labor dialog'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open labor dialog'));
    await tester.pumpAndSettle();
  }

  testWidgets('suggests saved workers and returns selected account and amount',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    ContractLaborPaymentDraft? result;
    await openDialog(tester, onResult: (value) => result = value);
    expect(
      tester
          .widget<ElevatedButton>(
            find.byKey(const ValueKey('contract_labor_save')),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(
      find.byKey(const ValueKey('contract_labor_worker_name')),
      'Ali',
    );
    await tester.pumpAndSettle();
    expect(find.text('Ali Worker'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(ListTile, 'Ali Worker'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('contract_labor_amount')),
      '850',
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ElevatedButton>(
            find.byKey(const ValueKey('contract_labor_save')),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const ValueKey('contract_labor_save')));
    await tester.pumpAndSettle();

    expect(result?.worker.id, 'worker-0');
    expect(result?.amount, 850);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposing the dialog after cancel keeps controllers safe',
      (tester) async {
    ContractLaborPaymentDraft? result;
    await openDialog(tester, onResult: (value) => result = value);
    await tester.enterText(
      find.byKey(const ValueKey('contract_labor_worker_name')),
      'Ali',
    );
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(result, isNull);
    expect(tester.takeException(), isNull);
  });
}
