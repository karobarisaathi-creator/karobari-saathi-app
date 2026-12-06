import 'package:flutter/material.dart';
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/utils/account_balance_utils.dart';
import 'base_service.dart';

class AccountService extends BaseService {
  Future<void> addAccount(Account account) async {
    // 1. Save locally (Guaranteed success)
    await accountsBox?.put(account.id, account);
    notifyListeners();

    // 2. Fire and Forget Cloud Sync (Don't make user wait)
    if (auth.currentUser != null) {
      firestore
          .collection('users')
          .doc(auth.currentUser!.uid)
          .collection('accounts')
          .doc(account.id)
          .set(account.toMap())
          .catchError(
              (e) => debugPrint("Offline Sync: Account addition delayed"));
    }
  }

  Future<void> updateAccount(Account account) async {
    // 1. Update locally
    await accountsBox?.put(account.id, account);
    notifyListeners();

    // 2. Fire and Forget Cloud Sync
    if (auth.currentUser != null) {
      firestore
          .collection('users')
          .doc(auth.currentUser!.uid)
          .collection('accounts')
          .doc(account.id)
          .update(account.toMap())
          .catchError(
              (e) => debugPrint("Offline Sync: Account update delayed"));
    }
  }

  Future<void> deleteAccount(String accountId) async {
    final account = accountsBox?.get(accountId);
    if (account == null) return;
    final transactionsToDelete = transactionsBox?.values
            .where((t) => t.accountId == accountId)
            .toList() ??
        [];
    // Local delete — parallel
    await Future.wait(
      transactionsToDelete.map((t) async => transactionsBox?.delete(t.id)),
    );

    // Cloud delete — parallel (fire and forget)
    if (auth.currentUser != null) {
      final uid = auth.currentUser!.uid;
      Future.wait(
        transactionsToDelete.map(
          (t) => firestore
              .collection('users')
              .doc(uid)
              .collection('transactions')
              .doc(t.id)
              .delete()
              .catchError(
                  (e) => debugPrint('Offline Sync: Transaction deletion delayed: $e')),
        ),
      ).ignore();
    }

    // 🆕 کلاؤڈ سے اکاؤنٹ ڈیلیٹ کریں (Fire and Forget)
    if (auth.currentUser != null) {
      firestore
          .collection('users')
          .doc(auth.currentUser!.uid)
          .collection('accounts')
          .doc(accountId)
          .delete()
          .catchError(
              (e) => debugPrint("Offline Sync: Account deletion delayed"));
    }

    await accountsBox?.delete(accountId);
    notifyListeners();
  }

  List<Account> getAccounts() => accountsBox?.values.toList() ?? [];
  Account? getAccount(String id) => accountsBox?.get(id);

  Future<void> recalculateAccountBalance(String accountId) async {
    final account = accountsBox?.get(accountId);
    if (account != null) {
      final transactions = transactionsBox?.values
              .where((t) => t.accountId == accountId)
              .toList() ??
          [];
      final isParty =
          AccountBalanceUtils.isPartyAccountCategory(account.category);
      if (isParty) {
        double openingBalance = account.initialBalance;
        if (account.balanceType.toLowerCase() == 'payable') {
          openingBalance = -openingBalance;
        }
        final newBalance = AccountBalanceUtils.ledgerBalance(
          transactions,
          initialBalance: openingBalance,
        );
        await accountsBox?.put(
          account.id,
          account.copyWith(balance: newBalance),
        );
        return;
      }

      double income = transactions
          .where((t) => t.type == 'income')
          .fold(0.0, (sum, t) => sum + t.accountBalanceAmount);
      double expense = transactions
          .where((t) => t.type == 'expense')
          .fold(0.0, (sum, t) => sum + t.accountBalanceAmount);
      double openingBalance = account.initialBalance;
      if (account.balanceType.toLowerCase() == 'payable') {
        openingBalance = -openingBalance;
      }
      double newBalance = openingBalance + income - expense;
      await accountsBox?.put(account.id, account.copyWith(balance: newBalance));
    }
  }

  Future<void> recalculateAllAccountBalances() async {
    final accountIds = accountsBox?.keys.toList() ?? [];
    for (final id in accountIds) {
      await recalculateAccountBalance(id.toString());
    }
  }

  Future<int> getPartiesCount() async => accountsBox?.length ?? 0;
  Future<int> getPendingDuesCount() async =>
      accountsBox?.values.where((p) => p.balance != 0).length ?? 0;
}
