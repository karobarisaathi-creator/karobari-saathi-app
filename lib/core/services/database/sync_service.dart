import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show debugPrint, debugPrintStack;
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/transaction_model.dart' as model;
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/models/category_model.dart';
import 'package:account_app/core/models/contract_model.dart';
import 'dart:async';
import 'base_service.dart';
import 'account_service.dart';
import 'profession_service.dart';
import 'transaction_service.dart';

class SyncService extends BaseService {
  final AccountService _accountService = AccountService();
  final ProfessionService _professionService = ProfessionService();
  final TransactionService _transactionService = TransactionService();

  StreamSubscription? _accountsSub,
      _txSub,
      _proSub,
      _catSub,
      _contractsSub,
      _connectivitySub;
  bool _hasCompletedInitialFetch = false;
  String? _listeningUserId;

  void _logRealtimeSyncError(
    String collection,
    Object error,
    StackTrace stackTrace,
  ) {
    debugPrint('Firestore $collection sync listener failed: $error');
    debugPrintStack(stackTrace: stackTrace);
  }

  void startRealtimeSync() {
    final user = auth.currentUser;
    if (user == null) return;
    if (_listeningUserId == user.uid && _accountsSub != null) return;
    stopRealtimeSync();
    _listeningUserId = user.uid;

    final userDoc = firestore.collection('users').doc(user.uid);

    _accountsSub = userDoc.collection('accounts').snapshots().listen((snap) {
      for (var c in snap.docChanges) {
        if (c.doc.data() == null) continue;
        final a = Account.fromMap(c.doc.data()!);
        if (c.type == DocumentChangeType.removed)
          accountsBox?.delete(a.id);
        else
          accountsBox?.put(a.id, a);
      }
      notifyListeners();
    }, onError: (Object error, StackTrace stackTrace) {
      _logRealtimeSyncError('accounts', error, stackTrace);
    });

    _txSub =
        userDoc.collection('transactions').snapshots().listen((snap) async {
      var quickBillMetricsChanged = false;
      for (var c in snap.docChanges) {
        final existing = transactionsBox?.get(c.doc.id);
        if (c.type == DocumentChangeType.removed) {
          if (existing != null) {
            quickBillMetricsChanged =
                quickBillMetricsChanged || existing.isQuickBill;
            await transactionsBox?.delete(existing.id);
            await _accountService.recalculateAccountBalance(existing.accountId);
          }
          continue;
        }
        if (c.doc.data() == null) continue;
        final t = model.Transaction.fromMap(c.doc.data()!);
        quickBillMetricsChanged = quickBillMetricsChanged ||
            t.isQuickBill ||
            (existing?.isQuickBill ?? false);
        await transactionsBox?.put(t.id, t);
        await _accountService.recalculateAccountBalance(t.accountId);
        if (t.professionId != null)
          await _professionService
              .recalculateProfessionFinance(t.professionId!);
      }
      if (quickBillMetricsChanged) {}
      notifyListeners();
    }, onError: (Object error, StackTrace stackTrace) {
      _logRealtimeSyncError('transactions', error, stackTrace);
    });

    _catSub = userDoc.collection('categories').snapshots().listen((snap) {
      for (var c in snap.docChanges) {
        if (c.doc.data() == null) continue;
        final cat = Category.fromMap(c.doc.data()!);
        if (c.type == DocumentChangeType.removed)
          categoriesBox?.delete(cat.id);
        else
          categoriesBox?.put(cat.id, cat);
      }
      notifyListeners();
    }, onError: (Object error, StackTrace stackTrace) {
      _logRealtimeSyncError('categories', error, stackTrace);
    });

    _proSub = userDoc.collection('professions').snapshots().listen((snap) {
      for (var c in snap.docChanges) {
        if (c.type == DocumentChangeType.removed) {
          professionsBox?.delete(c.doc.id);
        } else if (c.doc.data() != null) {
          final p = Profession.fromMap(c.doc.data()!);
          professionsBox?.put(p.id, p);
        }
      }
      notifyListeners();
    }, onError: (Object error, StackTrace stackTrace) {
      _logRealtimeSyncError('professions', error, stackTrace);
    });

    _contractsSub = userDoc.collection('contracts').snapshots().listen(
      (snap) async {
        for (final change in snap.docChanges) {
          if (change.type == DocumentChangeType.removed) {
            await contractsBox?.delete(change.doc.id);
            continue;
          }
          final data = change.doc.data();
          if (data == null) continue;
          final contractData = Map<String, dynamic>.from(data)
            ..putIfAbsent('id', () => change.doc.id);
          final contract = ContractModel.fromMap(contractData);
          await contractsBox?.put(contract.id, contract.toMap());
        }
        notifyListeners();
      },
      onError: (Object error, StackTrace stackTrace) {
        _logRealtimeSyncError('contracts', error, stackTrace);
      },
    );
  }

  void stopRealtimeSync() {
    _accountsSub?.cancel();
    _txSub?.cancel();
    _proSub?.cancel();
    _catSub?.cancel();
    _contractsSub?.cancel();
    _accountsSub = null;
    _txSub = null;
    _proSub = null;
    _catSub = null;
    _contractsSub = null;
    _listeningUserId = null;
  }

  Future<void> syncWithFirebase() async {
    final user = auth.currentUser;
    if (user == null) return;

    final batch = firestore.batch();
    final userDoc = firestore.collection('users').doc(user.uid);

    if (accountsBox != null) {
      for (var a in accountsBox!.values)
        batch.set(userDoc.collection('accounts').doc(a.id), a.toMap());
    }
    if (transactionsBox != null) {
      for (var t in transactionsBox!.values)
        batch.set(userDoc.collection('transactions').doc(t.id), t.toMap());
    }
    if (professionsBox != null) {
      for (var p in professionsBox!.values)
        batch.set(userDoc.collection('professions').doc(p.id), p.toMap());
    }
    if (categoriesBox != null) {
      for (var c in categoriesBox!.values)
        batch.set(userDoc.collection('categories').doc(c.id), c.toMap());
    }
    if (contractsBox != null) {
      final localContractIds = <String>{};
      for (final value in contractsBox!.values) {
        if (value is! Map) continue;
        final contract = ContractModel.fromMap(value);
        localContractIds.add(contract.id);
        batch.set(
          userDoc.collection('contracts').doc(contract.id),
          contract.toMap(),
        );
      }
      if (_hasCompletedInitialFetch) {
        final remoteContracts = await userDoc.collection('contracts').get();
        for (final document in remoteContracts.docs) {
          if (!localContractIds.contains(document.id)) {
            batch.delete(document.reference);
          }
        }
      }
    }
    await batch.commit();
  }

  Future<void> fetchFromFirebase() async {
    final user = auth.currentUser;
    if (user == null) return;
    startRealtimeSync();
    final userDoc = firestore.collection('users').doc(user.uid);

    final snaps = await Future.wait([
      userDoc.collection('accounts').get(),
      userDoc.collection('transactions').get(),
      userDoc.collection('professions').get(),
      userDoc.collection('categories').get(),
      userDoc.collection('contracts').get(),
    ]);

    for (var d in snaps[0].docs)
      await accountsBox?.put(d.id, Account.fromMap(d.data()));
    for (var d in snaps[1].docs)
      await transactionsBox?.put(d.id, model.Transaction.fromMap(d.data()));
    for (var d in snaps[2].docs)
      await professionsBox?.put(d.id, Profession.fromMap(d.data()));
    for (var d in snaps[3].docs)
      await categoriesBox?.put(d.id, Category.fromMap(d.data()));
    for (final document in snaps[4].docs) {
      final data = Map<String, dynamic>.from(document.data())
        ..putIfAbsent('id', () => document.id);
      final contract = ContractModel.fromMap(data);
      await contractsBox?.put(contract.id, contract.toMap());
    }

    for (final account in accountsBox?.values ?? <Account>[]) {
      await _accountService.recalculateAccountBalance(account.id);
    }
    for (final profession in professionsBox?.values ?? <Profession>[]) {
      await _professionService.recalculateProfessionFinance(profession.id);
    }
    _hasCompletedInitialFetch = true;
    notifyListeners();
  }

  void setupConnectivityListener() {
    if (_connectivitySub != null) return;
    _connectivitySub =
        Connectivity().onConnectivityChanged.listen(_handleConnectivityChange);
  }

  void stopConnectivityListener() {
    _connectivitySub?.cancel();
    _connectivitySub = null;
  }

  Future<void> _handleConnectivityChange(
    List<ConnectivityResult> results,
  ) async {
    if (!results.any((result) => result != ConnectivityResult.none)) return;
    try {
      if (_hasCompletedInitialFetch) {
        await syncWithFirebase();
      } else {
        await fetchFromFirebase();
      }
    } catch (error) {
      debugPrint('Connectivity data sync failed: $error');
    }
  }

  Future<void> prepareForLogout() async {
    stopRealtimeSync();
    stopConnectivityListener();
    _hasCompletedInitialFetch = false;
    await clearAllBoxes();
  }
}
