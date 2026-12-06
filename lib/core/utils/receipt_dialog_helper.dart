// lib/core/utils/receipt_dialog_helper.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart' hide Transaction;
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/models/transaction_model.dart';
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/contract_model.dart';
import 'package:account_app/core/models/notification_model.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/notification_service.dart';
import 'package:account_app/core/services/worker_payroll_service.dart';
import 'package:account_app/core/models/worker_payroll_model.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/app_button.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/constants/quick_bill_constants.dart';

// ═══ نئی تین فائلیں ═══
import 'package:account_app/features/quick_bill/widgets/base_ledger_widget.dart';
import 'package:account_app/features/quick_bill/widgets/incoming_receipt_widget.dart';
import 'package:account_app/features/quick_bill/widgets/outgoing_receipt_widget.dart';

import 'package:account_app/features/quick_bill/quick_bill_item_selection_screen.dart';
import 'package:account_app/features/accounts/add_transaction_screen.dart';
import 'package:account_app/features/professions/add_project_transaction_screen.dart';

class ReceiptDialogHelper {
  static Future<void> showReceiptDialog(
    BuildContext context, {
    required Transaction transaction,
    Account? account,
    AppNotification? notification,
    bool isLocalTransaction = true,
    bool showAddButton = false,
    bool showDeleteButton = false,
    VoidCallback? onAddPressed,
    VoidCallback? onDeletePressed,
  }) async {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return _ReceiptDialogContent(
          transaction: transaction,
          account: account,
          notification: notification,
          isLocalTransaction: isLocalTransaction,
          showAddButton: showAddButton,
          showDeleteButton: showDeleteButton,
          onAddPressed: onAddPressed,
          onDeletePressed: onDeletePressed,
        );
      },
    );
  }
}

class _ReceiptDialogContent extends StatefulWidget {
  final Transaction transaction;
  final Account? account;
  final AppNotification? notification;
  final bool isLocalTransaction;
  final bool showAddButton;
  final bool showDeleteButton;
  final VoidCallback? onAddPressed;
  final VoidCallback? onDeletePressed;

  const _ReceiptDialogContent({
    required this.transaction,
    this.account,
    this.notification,
    required this.isLocalTransaction,
    required this.showAddButton,
    required this.showDeleteButton,
    this.onAddPressed,
    this.onDeletePressed,
  });

  @override
  State<_ReceiptDialogContent> createState() => _ReceiptDialogContentState();
}

class _ReceiptDialogContentState extends State<_ReceiptDialogContent> {
  final ScreenshotController _screenshotController = ScreenshotController();
  String _businessName = '';
  String _businessPhone = '';
  String _businessAddress = '';
  String _billedToName = '';
  String _billedToPhone = '';
  bool _showCounterpartyOnTop = false;
  bool _showSavedEntry = false;
  bool _isSharing = false;
  bool _initialized = false;

  // ═══════════════════════════════════════════════════════════
  // INIT — ناموں کا تعین
  // ═══════════════════════════════════════════════════════════
  void _initReceiptData(BuildContext context) {
    if (_initialized) return;
    _initialized = true;

    final user = FirebaseAuth.instance.currentUser;
    final notificationData = widget.notification?.data;
    final isIncomingNotification =
        !widget.isLocalTransaction && notificationData != null;

    final senderName = notificationData?['senderName']?.toString().trim() ?? '';
    final senderPhone = notificationData?['senderPhone']?.toString() ?? '';
    final userName =
        user?.displayName?.trim() ?? user?.email?.split('@').first ?? '';
    final userPhone = user?.phoneNumber ?? '';

    final db = Provider.of<DatabaseService>(context, listen: false);
    final savedEntry = _savedCounterpartyTransaction(db);
    final targetAccount = widget.account ??
        db.getAccount(widget.transaction.accountId) ??
        (savedEntry == null ? null : db.getAccount(savedEntry.accountId));

    final accountName = targetAccount?.name?.trim() ?? '';
    final accountPhone = targetAccount?.phone ?? '';
    final addedNotification = Provider.of<NotificationService>(
      context,
      listen: false,
    ).notifications.where((notification) {
      final data = notification.data;
      return notification.type == NotificationType.transaction &&
          data?['isAdded'] == true &&
          data?['transactionId']?.toString() == widget.transaction.id;
    }).firstOrNull;
    final addedNotificationData = addedNotification?.data;
    final addedSenderName =
        addedNotificationData?['senderName']?.toString().trim() ?? '';
    final addedSenderPhone =
        addedNotificationData?['senderPhone']?.toString() ?? '';

    // ═══ سمت کا تعین ═══
    _showCounterpartyOnTop = isIncomingNotification ||
        widget.transaction.receiptFromCounterparty ||
        addedNotification != null;
    _showSavedEntry = savedEntry != null &&
        (widget.isLocalTransaction || isIncomingNotification);

    final partyName = isIncomingNotification
        ? senderName
        : (addedSenderName.isNotEmpty ? addedSenderName : accountName);
    final partyPhone = isIncomingNotification
        ? senderPhone
        : (addedSenderPhone.isNotEmpty
            ? addedSenderPhone
            : (accountPhone.isNotEmpty
                ? accountPhone
                : widget.transaction.customerPhone ?? ''));

    // ⭐ اصول: اوپر ہمیشہ میرا نام (Business Name)، نیچے بنام میں پارٹی کا نام
    _businessName = userName;
    _businessPhone = userPhone;
    _businessAddress = '';
    _billedToName = partyName.isNotEmpty
        ? partyName
        : (targetAccount?.name ?? 'Cash Customer');
    _billedToPhone = partyPhone;
  }

  Transaction? _savedCounterpartyTransaction(DatabaseService db) {
    if (widget.isLocalTransaction &&
        widget.transaction.receiptFromCounterparty) {
      return widget.transaction;
    }
    final saved = db.getTransaction(widget.transaction.id);
    return saved?.receiptFromCounterparty == true ? saved : null;
  }

  Transaction _originalTransaction(Transaction savedEntry) {
    return Transaction(
      id: savedEntry.id,
      accountId: savedEntry.accountId,
      amount: savedEntry.amount,
      subtotal: savedEntry.subtotal,
      discountAmount: savedEntry.discountAmount,
      discountPercent: savedEntry.discountPercent,
      discountReason: savedEntry.discountReason,
      type: savedEntry.type == 'income' ? 'expense' : 'income',
      category: savedEntry.category,
      description: savedEntry.description,
      date: savedEntry.date,
      billImage: savedEntry.billImage,
      quantity: savedEntry.quantity,
      rate: savedEntry.rate,
      receivedAmount: savedEntry.receivedAmount,
      pendingAmount: savedEntry.pendingAmount,
      referenceNumber: savedEntry.referenceNumber,
      paymentMethod: savedEntry.paymentMethod,
      isPending: savedEntry.isPending,
      createdAt: savedEntry.createdAt,
      updatedAt: savedEntry.updatedAt,
      professionId: savedEntry.professionId,
      professionName: savedEntry.professionName,
      contractId: savedEntry.contractId,
      contractName: savedEntry.contractName,
      partnershipId: savedEntry.partnershipId,
      voiceNote: savedEntry.voiceNote,
      items: savedEntry.items,
    );
  }

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) _loadBusinessProfile(user.uid);
  }

  Future<void> _loadBusinessProfile(String userId) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();
      if (!mounted) return;
      final profile = snapshot.data();
      setState(() {
        final profileName = (profile?['displayName'] ??
                profile?['name'] ??
                profile?['businessName'] ??
                '')
            .toString()
            .trim();
        final profilePhone = (profile?['phoneNumber'] ?? '').toString();
        final profileAddress =
            (profile?['businessAddress'] ?? '').toString().trim();

        // ⭐ ہمیشہ اوپر میرا نام (profileName) رہے گا
        if (profileName.isNotEmpty) _businessName = profileName;
        if (profilePhone.isNotEmpty) _businessPhone = profilePhone;
        if (profileAddress.isNotEmpty && _businessAddress.isEmpty) {
          _businessAddress = profileAddress;
        }

        if (widget.account != null && _billedToName.isEmpty) {
          _billedToName = widget.account!.name;
          _billedToPhone = widget.account!.phone ?? '';
        }
      });
    } catch (error) {
      debugPrint('Failed to load receipt business profile: $error');
    }
  }

  // ═══════════════════════════════════════════════════════════
  // Share
  // ═══════════════════════════════════════════════════════════
  Future<void> _shareReceipt(bool isUrdu) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final imageBytes = await _screenshotController.capture();
      if (imageBytes == null) return;
      final tempDir = await getTemporaryDirectory();
      final file = File(
          '${tempDir.path}/receipt_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(imageBytes);
      await Share.shareXFiles([XFile(file.path)],
          text: isUrdu ? 'رسید' : 'Receipt');
    } catch (e) {
      debugPrint('Error sharing receipt: $e');
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  // ═══════════════════════════════════════════════════════════
  // Edit
  // ═══════════════════════════════════════════════════════════
  void _onEditPressed(BuildContext context) {
    Navigator.of(context).pop();

    final reference = widget.transaction.referenceNumber;
    final paymentPrefix = '${Transaction.workerWagePaymentReference}:';
    if (reference?.startsWith(paymentPrefix) == true) {
      final paymentId = reference!.substring(paymentPrefix.length);
      final payrollService =
          Provider.of<WorkerPayrollService>(context, listen: false);
      WorkerWagePayment? payment;
      for (final entry in payrollService.getPaymentsForWorker(
        widget.transaction.accountId,
      )) {
        if (entry.id == paymentId) {
          payment = entry;
          break;
        }
      }
      final databaseService =
          Provider.of<DatabaseService>(context, listen: false);
      final worker = widget.account ??
          databaseService.getAccount(widget.transaction.accountId);
      final resolvedPayment = payment;
      if (resolvedPayment == null || worker == null) {
        final isUrdu =
            Provider.of<LanguageService>(context, listen: false).isUrdu;
        AppToast.error(
          context,
          isUrdu
              ? 'ادائیگی میں ترمیم کے لیے ریکارڈ نہیں ملا'
              : 'Could not load worker payment for editing',
        );
        return;
      }
      final contractService =
          Provider.of<ContractService>(context, listen: false);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AddTransactionScreen(
            account: worker,
            transactionToEdit: widget.transaction,
            workerWagePaymentToEdit: resolvedPayment,
            fixedTransactionType: 'expense',
            mode: AddTransactionMode.workerWagePayment,
            initialContractId: contractService.contractIdForPayrollPayment(
              resolvedPayment.id,
            ),
          ),
        ),
      );
      return;
    }

    final databaseService =
        Provider.of<DatabaseService>(context, listen: false);
    final contractService =
        Provider.of<ContractService>(context, listen: false);
    final supplierCreditPrefix =
        Transaction.contractSupplierCreditReferencePrefix;
    if (reference?.startsWith(supplierCreditPrefix) == true) {
      final baseTransactionId =
          reference!.substring(supplierCreditPrefix.length);
      final baseTransaction = databaseService.getTransaction(baseTransactionId);
      ContractModel? contract;
      for (final entry in contractService.contracts) {
        if (entry.id == widget.transaction.contractId) {
          contract = entry;
          break;
        }
      }
      if (baseTransaction == null || contract == null) {
        final isUrdu =
            Provider.of<LanguageService>(context, listen: false).isUrdu;
        AppToast.error(
          context,
          isUrdu
              ? 'سپلائر کے خرچ میں ترمیم کے لیے ریکارڈ نہیں ملا'
              : 'Could not load the linked supplier expense',
        );
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AddProjectTransactionScreen(
            contract: contract,
            transactionToEdit: baseTransaction,
          ),
        ),
      );
      return;
    }

    final contractPaymentId = contractService.clientPaymentIdForTransaction(
      widget.transaction.contractId,
      widget.transaction.id,
    );
    if (contractPaymentId != null) {
      final party = widget.account ??
          databaseService.getAccount(widget.transaction.accountId);
      if (party == null) {
        final isUrdu =
            Provider.of<LanguageService>(context, listen: false).isUrdu;
        AppToast.error(
          context,
          isUrdu
              ? 'قسط میں ترمیم کے لیے پارٹی کا کھاتہ نہیں ملا'
              : 'Could not load the party account for editing',
        );
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AddTransactionScreen(
            account: party,
            transactionToEdit: widget.transaction,
            fixedTransactionType: widget.transaction.type,
            mode: AddTransactionMode.contractInstallment,
            initialContractId: widget.transaction.contractId,
          ),
        ),
      );
      return;
    }

    if (widget.transaction.isQuickBill) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => QuickBillItemSelectionScreen(
            transactionToEdit: widget.transaction,
          ),
        ),
      );
      return;
    }

    if (widget.transaction.accountId == 'default_account' &&
        widget.transaction.professionId != null) {
      final db = databaseService;
      final profession = db.getProfession(widget.transaction.professionId!);
      if (profession != null) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AddProjectTransactionScreen(
              profession: profession,
              transactionToEdit: widget.transaction,
            ),
          ),
        );
        return;
      }
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddTransactionScreen(
          transactionToEdit: widget.transaction,
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    _initReceiptData(context);
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;

    final db = Provider.of<DatabaseService>(context, listen: false);
    final savedEntry = _savedCounterpartyTransaction(db);
    final targetAccount = widget.account ??
        db.getAccount(widget.transaction.accountId) ??
        (savedEntry == null ? null : db.getAccount(savedEntry.accountId));
    final showSavedEntry = savedEntry != null && _showSavedEntry;
    final originalTransaction = savedEntry == null
        ? widget.transaction
        : _originalTransaction(savedEntry);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          decoration: BoxDecoration(
            // 🎨 صرف سلیٹ کلر
            color: AppTheme.backgroundColor,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.20),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ═══ ہیڈر: "رسید" ═══
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                child: Center(
                  child: Text(
                    isUrdu ? 'رسید' : 'Receipt',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.verifiedGold,
                      letterSpacing: 2,
                      shadows: [
                        Shadow(
                          color: Colors.black26,
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // ═══ رسید ═══
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Screenshot(
                    controller: _screenshotController,
                    child: savedEntry == null
                        // کوئی کھاتے کی انٹری نہیں → Base (Outgoing)
                        ? BaseLedgerWidget(
                            transaction: widget.transaction,
                            account: targetAccount,
                            businessName: _businessName,
                            businessPhone: _businessPhone,
                            businessAddress: _businessAddress,
                            billedToName: _billedToName,
                            billedToPhone: _billedToPhone,
                            isIncomingReceipt: _showCounterpartyOnTop,
                          )
                        : showSavedEntry
                            // کھاتے کی انٹری — Incoming (پارٹی کی طرف)
                            ? IncomingReceiptWidget(
                                transaction: savedEntry,
                                account: targetAccount,
                                businessName: _businessName,
                                businessPhone: _businessPhone,
                                businessAddress: _businessAddress,
                                billedToName: _billedToName,
                                billedToPhone: _billedToPhone,
                              )
                            // اصل ٹرانزیکشن — Outgoing (میری طرف)
                            : OutgoingReceiptWidget(
                                transaction: originalTransaction,
                                account: null,
                                businessName: _businessName,
                                businessPhone: _businessPhone,
                                businessAddress: _businessAddress,
                                billedToName: _billedToName,
                                billedToPhone: _billedToPhone,
                              ),
                  ),
                ),
              ),

              // ═══ Bottom buttons ═══
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  border: const Border(
                    top: BorderSide(color: Colors.white24, width: 1),
                  ),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(24),
                  ),
                ),
                child: Column(
                  children: [
                    if (widget.showAddButton) ...[
                      SizedBox(
                        width: double.infinity,
                        child: AppButton(
                          text: isUrdu ? 'کھاتے میں شامل کریں' : 'Add to Khata',
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onAddPressed?.call();
                          },
                          icon: PhosphorIcons.plusCircle(),
                          color: AppTheme.themeColor,
                          size: AppButtonSize.small,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        if (widget.isLocalTransaction &&
                            !widget.transaction.isQuickBill) ...[
                          Expanded(
                            child: AppButton(
                              text: isUrdu ? 'ایڈٹ کریں' : 'Edit',
                              onPressed: () => _onEditPressed(context),
                              icon: PhosphorIcons.pencilLine(),
                              color: Colors.blueGrey,
                              size: AppButtonSize.small,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        if (!widget.isLocalTransaction &&
                            widget.showDeleteButton)
                          Expanded(
                            child: AppButton(
                              text: isUrdu ? 'حذف کریں' : 'Delete',
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onDeletePressed?.call();
                              },
                              icon: PhosphorIcons.trash(),
                              color: AppTheme.expenseColor,
                              size: AppButtonSize.small,
                            ),
                          ),
                        if (!widget.isLocalTransaction &&
                            widget.showDeleteButton)
                          const SizedBox(width: 10),
                        Expanded(
                          child: AppButton(
                            text: isUrdu ? 'شیئر کریں' : 'Share',
                            onPressed:
                                _isSharing ? null : () => _shareReceipt(isUrdu),
                            icon: PhosphorIcons.shareNetwork(),
                            color: AppTheme.themeColor,
                            size: AppButtonSize.small,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
