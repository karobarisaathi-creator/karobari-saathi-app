import 'dart:async';

import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/notification_model.dart';
import 'package:account_app/core/models/transaction_model.dart' as model;
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/notification_service.dart';
import 'package:account_app/core/widgets/party_card.dart';
import 'package:account_app/core/widgets/profile_info_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'language': 'en'});
  });

  testWidgets('changing party clears previous profile update indicator',
      (tester) async {
    final firstParty = _party('first', '0300000001', 'First party');
    final secondParty = _party('second', '0300000002', 'Second party');
    final databaseService = _FakeDatabaseService({
      firstParty.phone: {'name': 'Updated first party'},
    });
    Account selectedParty = firstParty;
    late StateSetter updateSelection;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<LanguageService>(
            create: (_) => LanguageService(),
          ),
          ChangeNotifierProvider<DatabaseService>.value(
            value: databaseService,
          ),
          ChangeNotifierProvider<NotificationService>.value(
            value: _FakeNotificationService(),
          ),
        ],
        child: MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              updateSelection = setState;
              return PartyCard(
                party: selectedParty,
                onView: () {},
                onMessage: () {},
                showActions: false,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_profileInfo(tester).hasUpdate, isTrue);

    updateSelection(() => selectedParty = secondParty);
    await tester.pumpAndSettle();

    expect(_profileInfo(tester).hasUpdate, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('late profile lookup from previous party is ignored',
      (tester) async {
    final firstParty = _party('first', '0300000001', 'First party');
    final secondParty = _party('second', '0300000002', 'Second party');
    final firstLookup = Completer<Map<String, String>?>();
    final databaseService = _FakeDatabaseService(
      {},
      pendingLookups: {firstParty.phone: firstLookup.future},
    );
    Account selectedParty = firstParty;
    late StateSetter updateSelection;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<LanguageService>(
            create: (_) => LanguageService(),
          ),
          ChangeNotifierProvider<DatabaseService>.value(
            value: databaseService,
          ),
          ChangeNotifierProvider<NotificationService>.value(
            value: _FakeNotificationService(),
          ),
        ],
        child: MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              updateSelection = setState;
              return PartyCard(
                party: selectedParty,
                onView: () {},
                onMessage: () {},
                showActions: false,
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();

    updateSelection(() => selectedParty = secondParty);
    await tester.pumpAndSettle();
    firstLookup.complete({'name': 'Updated first party'});
    await tester.pumpAndSettle();

    expect(_profileInfo(tester).hasUpdate, isFalse);
    expect(tester.takeException(), isNull);
  });
}

ProfileInfoWidget _profileInfo(WidgetTester tester) =>
    tester.widget<ProfileInfoWidget>(find.byType(ProfileInfoWidget));

Account _party(String id, String phone, String name) => Account(
      id: id,
      name: name,
      phone: phone,
      accountType: 'Customer',
      initialBalance: 0,
      balanceType: 'none',
      balance: 0,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

class _FakeDatabaseService extends ChangeNotifier implements DatabaseService {
  _FakeDatabaseService(
    this.profiles, {
    this.pendingLookups = const {},
  });

  final Map<String, Map<String, String>> profiles;
  final Map<String, Future<Map<String, String>?>> pendingLookups;

  @override
  Future<Map<String, String>?> findPublicProfileByPhone(String phone) =>
      pendingLookups[phone] ?? Future.value(profiles[phone]);

  @override
  List<model.Transaction> getAllTransactions() => const [];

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
