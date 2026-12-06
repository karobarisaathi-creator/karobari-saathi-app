import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/notification_service.dart';
import 'package:account_app/core/models/transaction_model.dart';
import 'package:account_app/core/models/transaction_item_model.dart';
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/models/stock_item_model.dart';
import 'package:account_app/core/models/worker_payroll_model.dart';
import 'package:account_app/core/config/professions_config.dart';
import 'package:account_app/core/services/stock_service.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/worker_payroll_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/features/accounts/widgets/contract_installment_form.dart';
import 'package:account_app/features/accounts/widgets/general_transaction_form.dart';
import 'package:account_app/features/accounts/widgets/party_settlement_form.dart';
import 'package:account_app/features/accounts/widgets/transaction_form_sections.dart';
import 'package:account_app/features/accounts/widgets/worker_payroll_adjustment_form.dart';
import 'package:account_app/features/accounts/widgets/worker_payment_form.dart';
import 'package:account_app/core/widgets/app_button.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/constants/quick_bill_constants.dart';
import 'package:account_app/core/utils/bill_numbering.dart';
import 'package:account_app/core/utils/account_balance_utils.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/core/utils/helpers.dart';

enum AddTransactionMode {
  standard,
  partySettlement,
  workerWagePayment,
  contractInstallment,
  workerPayrollAdjustment,
}

class AddTransactionScreen extends StatefulWidget {
  final Account? account;
  final Transaction? transactionToEdit;
  final String? initialDescription;
  final double? initialAmount;
  final Profession? forcedProfession;
  final String? fixedTransactionType;
  final AddTransactionMode mode;
  final String? initialContractId;
  final WorkerWagePayment? workerWagePaymentToEdit;

  const AddTransactionScreen({
    super.key,
    this.account,
    this.transactionToEdit,
    this.initialDescription,
    this.initialAmount,
    this.forcedProfession,
    this.fixedTransactionType,
    this.mode = AddTransactionMode.standard,
    this.initialContractId,
    this.workerWagePaymentToEdit,
  })  : assert(
          mode != AddTransactionMode.partySettlement ||
              fixedTransactionType == 'income' ||
              fixedTransactionType == 'expense',
        ),
        assert(
          mode != AddTransactionMode.workerPayrollAdjustment || account != null,
        );

  bool get isPartySettlement => mode == AddTransactionMode.partySettlement;
  bool get isWorkerWagePayment => mode == AddTransactionMode.workerWagePayment;
  bool get isContractInstallment =>
      mode == AddTransactionMode.contractInstallment;
  bool get isItemizedMode =>
      mode == AddTransactionMode.standard ||
      mode == AddTransactionMode.partySettlement;
  bool get usesPaymentMethod => mode != AddTransactionMode.standard;
  bool get usesInventory => mode == AddTransactionMode.standard;

  @override
  _AddTransactionScreenState createState() => _AddTransactionScreenState();
}

class _ItemEntry {
  final String id = AppHelpers.generateId();
  final TextEditingController descriptionController = TextEditingController();
  final TextEditingController quantityController =
      TextEditingController(text: '');
  final TextEditingController subQuantityController =
      TextEditingController(text: ''); // For KG or Pieces
  final TextEditingController rateController = TextEditingController();
  final TextEditingController totalController = TextEditingController();
  final FocusNode descriptionFocusNode = FocusNode();
  String? unit = 'Pieces';
  String? stockItemId;
  double? stockSuggestedRate;
  bool rateWasManuallyEdited = false;
  bool applyingSuggestedRate = false;

  void dispose() {
    descriptionController.dispose();
    quantityController.dispose();
    subQuantityController.dispose();
    rateController.dispose();
    totalController.dispose();
    descriptionFocusNode.dispose();
  }
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _referenceNumberController =
      TextEditingController();
  final TextEditingController _dateInputController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  final List<_ItemEntry> _itemEntries = [];
  String? _selectedAccountId;
  String? _selectedContractId;
  String? _selectedProfessionId;
  String? _selectedCategory;
  String? _professionSyncType; // 'income' or 'expense'
  DateTime _selectedDate = DateTime.now();
  String _selectedPaymentMethod = 'cash';
  WorkerWagePaymentType _workerWagePaymentType = WorkerWagePaymentType.wage;
  WorkerPayrollAdjustmentType _workerPayrollAdjustmentType =
      WorkerPayrollAdjustmentType.deduction;
  List<Account> _accounts = [];
  List<Profession> _professions = [];
  List<String> _allItemNames = [];
  final Map<String, StockItem> _stockItemsByName = {};
  late StockService _stockService;
  bool _isLoading = false;
  String? _activeActionType; // 'income' or 'expense'
  String _saveStage = 'local';
  bool _isProfessionCentric = false;
  bool _didLoadNextBillNumber = false;

  List<File> _billImages = [];

  @override
  void initState() {
    super.initState();
    _selectedContractId = widget.initialContractId;
    _stockService = Provider.of<StockService>(context, listen: false);

    if (widget.transactionToEdit != null) {
      final t = widget.transactionToEdit!;
      if (widget.usesPaymentMethod) {
        _selectedPaymentMethod = t.paymentMethod;
      }
      _amountController.text = Formatters.formatAmountWithoutCurrency(t.amount);
      _selectedDate = t.date;
      _selectedAccountId = t.accountId;
      _selectedProfessionId = t.professionId;
      _isProfessionCentric = t.accountId == 'default_account';

      if (t.professionId != null) {
        _professionSyncType =
            (t.category.startsWith('INC:') || t.category == 'income')
                ? 'income'
                : 'expense';
        _selectedCategory =
            t.category.contains(':') ? t.category.split(':')[1] : t.category;
        _loadCategoriesFromProfession(t.professionId!);
      }

      _referenceNumberController.text = t.referenceNumber ?? '';
      if (t.billImage != null && t.billImage!.isNotEmpty) {
        _billImages = t.billImage!.split(',').map((p) => File(p)).toList();
      }

      if (t.items.isNotEmpty) {
        for (var item in t.items) {
          final entry = _ItemEntry();
          entry.descriptionController.text = item.description;
          entry.quantityController.text = item.quantity.toString();
          entry.rateController.text =
              Formatters.formatAmountWithoutCurrency(item.rate);
          entry.totalController.text =
              Formatters.formatAmountWithoutCurrency(item.total);
          entry.unit = item.unit ?? 'Pieces';
          entry.stockItemId = item.stockItemId;
          entry.rateWasManuallyEdited = item.stockItemId != null;
          _itemEntries.add(entry);
          _setupEntryListeners(entry);
        }
      } else if (widget.isItemizedMode) {
        final entry = _ItemEntry();
        if (!widget.isPartySettlement) {
          entry.descriptionController.text = t.description;
          entry.quantityController.text = t.quantity.toString();
          entry.rateController.text =
              Formatters.formatAmountWithoutCurrency(t.amount);
          entry.totalController.text =
              Formatters.formatAmountWithoutCurrency(t.amount);
        }
        _itemEntries.add(entry);
        _setupEntryListeners(entry);
      } else {
        _noteController.text =
            widget.workerWagePaymentToEdit?.note ?? t.description;
      }
      if (widget.workerWagePaymentToEdit != null) {
        _workerWagePaymentType = widget.workerWagePaymentToEdit!.type;
      }
    } else {
      if (widget.isItemizedMode) {
        _addNewItem();
      } else if (widget.initialDescription != null) {
        _noteController.text = widget.initialDescription!;
      }

      if (widget.usesPaymentMethod) {
        if (widget.initialAmount != null) {
          _amountController.text =
              Formatters.formatAmountWithoutCurrency(widget.initialAmount!);
        }
      } else if (widget.initialDescription != null ||
          widget.initialAmount != null) {
        final entry = _itemEntries.first;
        if (widget.initialDescription != null) {
          entry.descriptionController.text = widget.initialDescription!;
        }
        if (widget.initialAmount != null) {
          entry.rateController.text =
              Formatters.formatAmountWithoutCurrency(widget.initialAmount!);
          entry.quantityController.text = '1';
          entry.totalController.text =
              Formatters.formatAmountWithoutCurrency(widget.initialAmount!);
          _amountController.text =
              Formatters.formatAmountWithoutCurrency(widget.initialAmount!);
        }
      }
    }

    _dateInputController.text = DateFormat('dd/MM/yy').format(_selectedDate);
    _setupDateListener();

    Provider.of<StockService>(context, listen: false).addListener(_loadData);
    _loadData();
    if (widget.account != null && _selectedAccountId == null) {
      _selectedAccountId = widget.account!.id;
      _isProfessionCentric = false;
    }

    if (widget.forcedProfession != null) {
      _selectedProfessionId = widget.forcedProfession!.id;
      _isProfessionCentric = true;
      _loadCategoriesFromProfession(_selectedProfessionId!);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didLoadNextBillNumber || widget.transactionToEdit != null) return;
    _didLoadNextBillNumber = true;
    // Bill number left empty by default as requested
  }

  bool _validateStockAvailability(String type, bool isUrdu) {
    final stockService = Provider.of<StockService>(context, listen: false);
    final requestedStockById = <String, double>{};
    for (final entry in _itemEntries) {
      if (!widget.usesInventory) continue;
      final stockItemId = entry.stockItemId;
      if (stockItemId == null) continue;
      final stockItem = stockService.items.firstWhere(
        (item) => item.id == stockItemId,
        orElse: () => StockItem(
          id: '',
          name: '',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      if (stockItem.id.isEmpty) continue;

      final defaultRate =
          type == 'income' ? stockItem.sellingPrice : stockItem.purchasePrice;
      final currentRate =
          Formatters.tryParseAmount(entry.rateController.text) ?? 0;
      if (defaultRate > 0 &&
          (!entry.rateWasManuallyEdited ||
              currentRate == entry.stockSuggestedRate)) {
        _setSuggestedStockRate(entry, defaultRate);
      }

      if (type == 'income' && stockItem.trackStock) {
        requestedStockById.update(
          stockItemId,
          (quantity) => quantity + _effectiveEntryQuantity(entry),
          ifAbsent: () => _effectiveEntryQuantity(entry),
        );
      }
    }

    for (final requested in requestedStockById.entries) {
      final stockItem = stockService.items.firstWhere(
        (item) => item.id == requested.key,
        orElse: () => StockItem(
          id: '',
          name: '',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      if (stockItem.id.isEmpty) continue;
      final availableQuantity = stockService.availableStockForTransaction(
        stockItem.id,
        excludingTransactionId: widget.transactionToEdit?.id,
      );
      if (!StockService.canSellQuantity(
        availableStock: availableQuantity,
        quantity: requested.value,
        stopWhenOut: stockItem.stopWhenOut,
      )) {
        _showSnackBar(
          isUrdu
              ? '${stockItem.name} کا دستیاب اسٹاک ${availableQuantity.toStringAsFixed(1)} ہے'
              : 'Available ${stockItem.name} stock is ${availableQuantity.toStringAsFixed(1)}',
          true,
        );
        return false;
      }
    }
    return true;
  }

  Future<void> _saveSpecialPayment(double amount, bool isUrdu) async {
    try {
      final databaseService =
          Provider.of<DatabaseService>(context, listen: false);
      final contractService =
          Provider.of<ContractService>(context, listen: false);
      final notificationService =
          Provider.of<NotificationService>(context, listen: false);
      final note = _noteController.text.trim();

      if (widget.isWorkerWagePayment) {
        final payrollService =
            Provider.of<WorkerPayrollService>(context, listen: false);
        final paymentToEdit = widget.workerWagePaymentToEdit;
        final transaction = paymentToEdit == null
            ? await payrollService.addWagePayment(
                workerId: _selectedAccountId!,
                amount: amount,
                note: note,
                contractId: _selectedContractId,
                contractService: contractService,
                databaseService: databaseService,
                date: _selectedDate,
                paymentMethod: _selectedPaymentMethod,
                type: _workerWagePaymentType,
              )
            : await payrollService.editWagePayment(
                payment: paymentToEdit,
                amount: amount,
                note: note,
                type: _workerWagePaymentType,
                contractId: _selectedContractId,
                date: _selectedDate,
                contractService: contractService,
                databaseService: databaseService,
              );
        if (!mounted) return;
        if (_workerWagePaymentType == WorkerWagePaymentType.bonus) {
          AppToast.success(
            context,
            paymentToEdit != null
                ? (isUrdu ? 'بونس اپڈیٹ ہو گیا' : 'Bonus updated')
                : (isUrdu ? 'بونس کا اندراج محفوظ ہو گیا' : 'Bonus recorded'),
            subtitle: isUrdu
                ? 'یہ اندراج صرف مزدور کے ریکارڈ میں رہے گا'
                : 'This stays in the worker payroll record only',
          );
          Navigator.pop(context, true);
          return;
        }

        final savedTransaction = transaction;
        if (savedTransaction == null) {
          throw StateError('Worker payment transaction was not created.');
        }
        final worker = databaseService.getAccount(savedTransaction.accountId);
        final hasWorkerPhone = worker != null && worker.phone.trim().isNotEmpty;
        final paymentLabel = switch (_workerWagePaymentType) {
          WorkerWagePaymentType.wage => isUrdu ? 'مزدوری' : 'Wage payment',
          WorkerWagePaymentType.advance => isUrdu ? 'ایڈوانس' : 'Advance',
          WorkerWagePaymentType.bonus => isUrdu ? 'بونس' : 'Bonus',
        };
        final savedMessageUrdu = switch (_workerWagePaymentType) {
          WorkerWagePaymentType.wage => 'مزدوری محفوظ ہو گئی',
          WorkerWagePaymentType.advance => 'ایڈوانس محفوظ ہو گیا',
          WorkerWagePaymentType.bonus => 'بونس ادا ہو گیا',
        };
        final feedWarningUrdu = switch (_workerWagePaymentType) {
          WorkerWagePaymentType.wage =>
            'مزدوری محفوظ؛ سرگرمی فیڈ میں شامل نہیں ہو سکی',
          WorkerWagePaymentType.advance =>
            'ایڈوانس محفوظ؛ سرگرمی فیڈ میں شامل نہیں ہو سکی',
          WorkerWagePaymentType.bonus =>
            'بونس محفوظ؛ سرگرمی فیڈ میں شامل نہیں ہو سکی',
        };
        if (hasWorkerPhone) {
          AppToast.success(
            context,
            paymentToEdit != null
                ? (isUrdu ? 'ادائیگی اپڈیٹ ہو گئی' : 'Payment updated')
                : (isUrdu ? savedMessageUrdu : '$paymentLabel saved'),
            subtitle: isUrdu
                ? 'مزدور کے کھاتے میں بھی درج ہو رہی ہے'
                : 'Syncing to the worker ledger in the background',
          );
        } else {
          AppToast.warning(
            context,
            isUrdu
                ? feedWarningUrdu
                : '$paymentLabel saved; activity could not be added to the feed',
            subtitle: hasWorkerPhone
                ? (isUrdu
                    ? 'سرگرمی دوبارہ شامل کرنے کے لیے محفوظ نہیں ہو سکی'
                    : 'Could not queue the worker activity')
                : (isUrdu
                    ? 'مزدور کا فون نمبر نہیں ملا'
                    : 'Worker phone number is missing'),
          );
        }
        Navigator.pop(context, true);
        return;
      }

      final contractId = widget.initialContractId!;
      final contract = contractService.contracts
          .where((entry) => entry.id == contractId)
          .firstOrNull;
      if (contract == null) {
        throw StateError('The selected contract is unavailable.');
      }
      if (widget.transactionToEdit != null) {
        final paymentId = contractService.clientPaymentIdForTransaction(
          contractId,
          widget.transactionToEdit!.id,
        );
        if (paymentId == null) {
          throw StateError('The contract installment record is unavailable.');
        }
        await contractService.editClientPayment(
          contractId: contractId,
          paymentId: paymentId,
          amount: amount,
          note: note,
          databaseService: databaseService,
          date: _selectedDate,
          paymentMethod: _selectedPaymentMethod,
        );
        if (!mounted) return;
        AppToast.success(
          context,
          isUrdu ? 'قسط اپڈیٹ ہو گئی' : 'Installment updated',
        );
        Navigator.pop(context, true);
        return;
      }

      final existingPaymentIds =
          contract.payments.map((payment) => payment.id).toSet();
      await contractService.addClientPayment(
        contractId: contractId,
        amount: amount,
        note: note,
        databaseService: databaseService,
        date: _selectedDate,
        paymentMethod: _selectedPaymentMethod,
      );

      final updatedContract = contractService.contracts
          .where((entry) => entry.id == contractId)
          .firstOrNull;
      final newPayment = updatedContract?.payments
          .where((payment) => !existingPaymentIds.contains(payment.id))
          .firstOrNull;
      final noticeMessage = newPayment == null
          ? (isUrdu
              ? 'قسط محفوظ ہے، مگر فیڈ کے لیے لین دین نہیں ملا'
              : 'Installment saved, but its transaction was unavailable for the activity feed')
          : await _notifyContractInstallment(
              transactionId: 'contract_${contractId}_${newPayment.id}',
              databaseService: databaseService,
              notificationService: notificationService,
              isUrdu: isUrdu,
            );
      if (!mounted) return;
      if (noticeMessage == null) {
        AppToast.success(
          context,
          isUrdu
              ? 'قسط محفوظ؛ سرگرمی انٹرنیٹ ملنے پر فیڈ میں شامل ہو گی'
              : 'Installment saved; activity will be added to the feed when online',
        );
      } else {
        AppToast.warning(
          context,
          isUrdu
              ? 'قسط محفوظ؛ سرگرمی فیڈ میں شامل نہیں ہو سکی'
              : 'Installment saved; activity could not be added to the feed',
          subtitle: noticeMessage,
        );
      }
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      if (error is StateError && widget.isContractInstallment) {
        AppToast.error(
          context,
          isUrdu
              ? 'متعلقہ ٹھیکہ دستیاب نہیں'
              : 'The selected contract is unavailable',
        );
      } else {
        AppToast.error(
          context,
          isUrdu ? 'ادائیگی محفوظ نہیں ہو سکی' : 'Could not save payment',
          subtitle: error.toString(),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _activeActionType = null;
        });
      }
    }
  }

  void _setupDateListener() {
    _dateInputController.addListener(() {
      String text = _dateInputController.text;

      // Auto-insert slash after DD
      if (text.length == 2 && !text.contains('/')) {
        _dateInputController.text = '$text/';
        _dateInputController.selection = TextSelection.fromPosition(
            TextPosition(offset: _dateInputController.text.length));
      }
      // Auto-insert slash after MM
      else if (text.length == 5 && text.split('/').length == 2) {
        _dateInputController.text = '$text/';
        _dateInputController.selection = TextSelection.fromPosition(
            TextPosition(offset: _dateInputController.text.length));
      }

      final parsedDate = _parseDateInput(text);
      if (parsedDate != null) _selectedDate = parsedDate;
    });
  }

  DateTime? _parseDateInput(String text) {
    final match = RegExp(r'^(\d{2})/(\d{2})/(\d{2})$').firstMatch(text.trim());
    if (match == null) return null;

    final day = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final yearPart = int.parse(match.group(3)!);
    final year = yearPart < 50 ? 2000 + yearPart : 1900 + yearPart;
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  Future<String?> _notifyContractInstallment({
    required String transactionId,
    required DatabaseService databaseService,
    required NotificationService notificationService,
    required bool isUrdu,
  }) async {
    final transaction = databaseService.getTransaction(transactionId);
    if (transaction == null) {
      return isUrdu
          ? 'قسط محفوظ ہے، مگر فیڈ کے لیے لین دین نہیں ملا'
          : 'Installment saved, but its transaction was unavailable for the activity feed';
    }

    final party = databaseService.getAccount(transaction.accountId);
    if (party == null || party.phone.trim().isEmpty) {
      return isUrdu
          ? 'قسط محفوظ ہے، مگر پارٹی کا فون نمبر نہیں ملا'
          : 'Installment saved, but the party phone number is missing';
    }

    return _sendPaymentNotification(
      transaction: transaction,
      recipientPhoneNumber: party.phone,
      notificationService: notificationService,
      isUrdu: isUrdu,
      paymentUrdu: 'قسط',
      paymentEnglish: 'Installment',
      activityKind: 'contract_installment',
      contractName: _contractTitleFor(transaction.contractId),
    );
  }

  String? _contractTitleFor(String? contractId) {
    if (contractId == null || contractId.isEmpty) return null;
    for (final contract
        in Provider.of<ContractService>(context, listen: false).contracts) {
      if (contract.id == contractId) return contract.title;
    }
    return null;
  }

  Future<String?> _sendPaymentNotification({
    required Transaction transaction,
    required String recipientPhoneNumber,
    required NotificationService notificationService,
    required bool isUrdu,
    required String paymentUrdu,
    required String paymentEnglish,
    String? activityKind,
    String? contractName,
  }) async {
    final queued = await notificationService.enqueuePendingPartyNotification(
      transaction: transaction,
      partyPhoneNumber: recipientPhoneNumber,
      activityKind: activityKind,
      contractName: contractName,
    );
    if (queued) return null;
    return isUrdu
        ? '$paymentUrdu محفوظ ہے، سرگرمی کی قطار میں محفوظ نہیں ہو سکی'
        : '$paymentEnglish saved, but its activity could not be queued for retry';
  }

  void _addNewItem() {
    final entry = _ItemEntry();
    setState(() {
      _itemEntries.add(entry);
    });
    _setupEntryListeners(entry);
  }

  void _removeItem(int index) {
    if (_itemEntries.length > 1) {
      final entry = _itemEntries[index];
      entry.dispose();
      setState(() {
        _itemEntries.removeAt(index);
      });
      _calculateGrandTotal();
    }
  }

  bool _isSyncingGrandTotal = false;

  void _setupEntryListeners(_ItemEntry entry) {
    bool isSyncing = false;

    void calculateFromRate() {
      if (isSyncing) return;
      isSyncing = true;
      try {
        final finalQuantity = _effectiveEntryQuantity(entry);
        final rate = Formatters.tryParseAmount(entry.rateController.text) ?? 0;

        final total = finalQuantity * rate;
        final formattedTotal = Formatters.formatAmountWithoutCurrency(total);
        if (entry.totalController.text != formattedTotal) {
          entry.totalController.text = formattedTotal;
        }
        _calculateGrandTotal();
      } finally {
        isSyncing = false;
      }
      if (mounted) setState(() {});
    }

    entry.quantityController.addListener(calculateFromRate);
    entry.subQuantityController.addListener(calculateFromRate);
    entry.rateController.addListener(() {
      if (!entry.applyingSuggestedRate) entry.rateWasManuallyEdited = true;
      calculateFromRate();
    });
    entry.descriptionController.addListener(() {
      final previousStockItemId = entry.stockItemId;
      final stockItem = _stockItemsByName[
          entry.descriptionController.text.trim().toLowerCase()];
      if (stockItem?.id != previousStockItemId) {
        entry.stockItemId = stockItem?.id;
        if (stockItem != null) {
          entry.unit = stockItem.unit;
          if (widget.transactionToEdit != null) {
            entry.rateWasManuallyEdited = true;
          }
        } else if (previousStockItemId != null) {
          entry.unit = null;
          entry.rateWasManuallyEdited = false;
          entry.stockSuggestedRate = null;
        }
      }
      setState(() {});
    });
  }

  double _effectiveEntryQuantity(_ItemEntry entry) {
    final rawQty = entry.quantityController.text.trim();
    final rawSubQty = entry.subQuantityController.text.trim();
    final bool isQtyBlank = rawQty.isEmpty && rawSubQty.isEmpty;
    final quantity = isQtyBlank ? 1.0 : (double.tryParse(rawQty) ?? 0);
    final subQuantity = double.tryParse(rawSubQty) ?? 0;

    if (entry.unit == 'من' || entry.unit == 'maund') {
      return quantity + (subQuantity / 40);
    }
    if (entry.unit == 'درجن' || entry.unit == 'doz') {
      return quantity + (subQuantity / 12);
    }
    return quantity;
  }

  void _setSuggestedStockRate(_ItemEntry entry, double rate) {
    if (rate <= 0) return;
    entry.stockSuggestedRate = rate;
    entry.rateWasManuallyEdited = false;
    entry.applyingSuggestedRate = true;
    entry.rateController.text = Formatters.formatAmountWithoutCurrency(rate);
    entry.applyingSuggestedRate = false;
  }

  void _calculateGrandTotal() {
    if (_isSyncingGrandTotal) return;
    _isSyncingGrandTotal = true;
    try {
      double grandTotal = 0;
      for (var entry in _itemEntries) {
        grandTotal +=
            Formatters.tryParseAmount(entry.totalController.text) ?? 0;
      }
      final formattedGrandTotal =
          Formatters.formatAmountWithoutCurrency(grandTotal);
      if (_amountController.text != formattedGrandTotal) {
        setState(() {
          _amountController.text = formattedGrandTotal;
        });
      }
    } finally {
      _isSyncingGrandTotal = false;
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    final databaseService =
        Provider.of<DatabaseService>(context, listen: false);
    final stockService = _stockService;
    _accounts = databaseService.getAccounts().where((account) {
      return account.id != QuickBillConstants.cashCustomerAccountId ||
          account.id == _selectedAccountId;
    }).toList();
    final masterProfessions = databaseService.getMasterProfessions();
    _professions = masterProfessions.where((p) {
      if (!(p.isActive ?? true)) return false;
      final seasons = databaseService.getSeasons(p.id);
      if (seasons.isEmpty) return true;
      return seasons.any((s) => s.isActive ?? true);
    }).toList();

    // Collect unique item names from past transactions
    Set<String> names = {};
    final allTxs = databaseService.getAllTransactions();
    for (var tx in allTxs) {
      if (tx.items.isNotEmpty) {
        for (var item in tx.items) {
          if (item.description.isNotEmpty) names.add(item.description);
        }
      } else if (tx.description.isNotEmpty &&
          tx.description != 'دیگر' &&
          tx.description != 'Other') {
        names.add(tx.description);
      }
    }

    _stockItemsByName.clear();
    for (final stockItem in stockService.items) {
      names.add(stockItem.name);
      _stockItemsByName[stockItem.name.trim().toLowerCase()] = stockItem;
      if (stockItem.nameUrdu.trim().isNotEmpty) {
        names.add(stockItem.nameUrdu);
        _stockItemsByName[stockItem.nameUrdu.trim().toLowerCase()] = stockItem;
      }
    }

    for (final entry in _itemEntries) {
      if (!widget.usesInventory) continue;
      final stockItem = _stockItemsByName[
          entry.descriptionController.text.trim().toLowerCase()];
      if (stockItem != null) {
        entry.unit = stockItem.unit;
        if (widget.transactionToEdit != null) {
          entry.rateWasManuallyEdited = true;
        }
      }
    }

    if (mounted) {
      setState(() {
        _allItemNames = names.toList();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;
    final isEditing = widget.transactionToEdit != null;

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: ScreenAppBar(
        title: _screenTitle(isUrdu, isEditing),
        isUrdu: isUrdu,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(
              top: BorderSide(color: AppTheme.darkColor.withValues(alpha: 0.1)),
            ),
          ),
          child: _buildSaveActions(isUrdu),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
        child: _buildModeForm(isUrdu),
      ),
    );
  }

  String _screenTitle(bool isUrdu, bool isEditing) {
    if (isEditing) {
      return isUrdu ? 'لین دین میں ترمیم' : 'Edit Transaction';
    }
    switch (widget.mode) {
      case AddTransactionMode.standard:
        return isUrdu ? 'عام لین دین' : 'General Transaction';
      case AddTransactionMode.partySettlement:
        return isUrdu ? 'پارٹی کا لین دین' : 'Party Transaction';
      case AddTransactionMode.workerWagePayment:
        return isUrdu ? 'مزدور کی ادائیگی' : 'Worker Payment';
      case AddTransactionMode.contractInstallment:
        return isUrdu ? 'ٹھیکے کی قسط' : 'Contract Installment';
      case AddTransactionMode.workerPayrollAdjustment:
        return isUrdu
            ? 'مزدور کی اجرت میں اضافہ / کٹوتی'
            : 'Worker Payroll Entry';
    }
  }

  Widget _buildModeForm(bool isUrdu) {
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';
    final fontWeight = isUrdu ? FontWeight.bold : FontWeight.normal;
    final showProfession = widget.isItemizedMode &&
        widget.forcedProfession == null &&
        _professions.isNotEmpty;
    final basicInfo = TransactionBasicInfoSection(
      isUrdu: isUrdu,
      showBillNumber: widget.isItemizedMode,
      billNumberController: _referenceNumberController,
      dateField: _buildEditableDateSelector(isUrdu, fontFamily, fontWeight),
      professionSelector: showProfession
          ? _buildProfessionSelectionArea(isUrdu, fontFamily, fontWeight)
          : null,
    );
    final amountField = _buildTextField(
      controller: _amountController,
      label: isUrdu ? 'کل رقم' : 'Grand Total',
      isCurrency: true,
      icon: PhosphorIcons.wallet(),
      fontFamily: fontFamily,
      fontWeight: FontWeight.bold,
      readOnly: _itemEntries.any(
        (item) =>
            item.quantityController.text.trim().isNotEmpty ||
            item.subQuantityController.text.trim().isNotEmpty ||
            item.rateController.text.trim().isNotEmpty,
      ),
    );
    final itemSection = TransactionItemsSection(
      isUrdu: isUrdu,
      itemRows: List<Widget>.generate(
        _itemEntries.length,
        (index) => _buildItemRow(index, isUrdu, fontFamily, fontWeight),
      ),
      amountField: amountField,
    );
    final specialPaymentSection = SpecialPaymentDetailsSection(
      isUrdu: isUrdu,
      isWorkerPayment: widget.isWorkerWagePayment,
      noteController: _noteController,
      amountField: _buildTextField(
        controller: _amountController,
        label: isUrdu ? 'رقم' : 'Amount',
        isCurrency: true,
        icon: PhosphorIcons.wallet(),
        fontFamily: fontFamily,
        fontWeight: FontWeight.bold,
      ),
    );
    final paymentMethodLabel = widget.isWorkerWagePayment
        ? (isUrdu ? 'ادائیگی کا طریقہ' : 'Payment method')
        : widget.isContractInstallment
            ? (isUrdu ? 'قسط کا طریقہ' : 'Installment method')
            : (isUrdu
                ? 'ادائیگی / وصولی کا طریقہ'
                : 'Payment / receipt method');
    final paymentMethods = PaymentMethodSection(
      isUrdu: isUrdu,
      label: paymentMethodLabel,
      selectedMethod: _selectedPaymentMethod,
      onChanged: (method) => setState(() => _selectedPaymentMethod = method),
    );
    final attachments = TransactionAttachmentsSection(
      isUrdu: isUrdu,
      selectedFiles: _billImages,
      onFilesChanged: (files) => setState(() => _billImages = files),
    );
    final payrollAdjustmentForm = WorkerPayrollAdjustmentForm(
      isUrdu: isUrdu,
      dateField: TransactionBasicInfoSection(
        isUrdu: isUrdu,
        showBillNumber: false,
        dateField: _buildEditableDateSelector(isUrdu, fontFamily, fontWeight),
      ),
      selectedType: _workerPayrollAdjustmentType,
      onTypeChanged: (type) =>
          setState(() => _workerPayrollAdjustmentType = type),
      amountField: _buildTextField(
        controller: _amountController,
        label: isUrdu ? 'رقم' : 'Amount',
        isCurrency: true,
        icon: PhosphorIcons.wallet(),
        fontFamily: fontFamily,
        fontWeight: FontWeight.bold,
      ),
      noteController: _noteController,
    );

    switch (widget.mode) {
      case AddTransactionMode.standard:
        return GeneralTransactionForm(
          basicInfo: basicInfo,
          items: itemSection,
          attachments: attachments,
        );
      case AddTransactionMode.partySettlement:
        return PartySettlementForm(
          basicInfo: basicInfo,
          items: itemSection,
          paymentMethods: paymentMethods,
          attachments: attachments,
        );
      case AddTransactionMode.workerWagePayment:
        return WorkerPaymentForm(
          basicInfo: basicInfo,
          paymentDetails: specialPaymentSection,
          wageControls: WorkerPaymentOptionsSection(
            isUrdu: isUrdu,
            title: null,
            controls: Column(
              children: [
                _buildWorkerPaymentTypeSelector(isUrdu, fontFamily),
                const SizedBox(height: 12),
                _buildWorkerContractSelector(isUrdu, fontFamily),
              ],
            ),
          ),
          paymentMethods: paymentMethods,
        );
      case AddTransactionMode.contractInstallment:
        return ContractInstallmentForm(
          basicInfo: basicInfo,
          paymentDetails: specialPaymentSection,
          paymentMethods: paymentMethods,
        );
      case AddTransactionMode.workerPayrollAdjustment:
        return payrollAdjustmentForm;
    }
  }

  Widget _buildSaveActions(bool isUrdu) {
    if (widget.mode == AddTransactionMode.workerPayrollAdjustment) {
      return AppButton(
        key: const ValueKey('worker_payroll_adjustment_save'),
        text: isUrdu ? 'اندراج محفوظ کریں' : 'Save payroll entry',
        icon: PhosphorIcons.floppyDisk(),
        color: AppTheme.slateColor,
        variant: AppButtonVariant.primary,
        size: AppButtonSize.large,
        isFullWidth: true,
        isLoading: _isLoading,
        loadingText: _saveStageText(isUrdu),
        onPressed:
            _isLoading ? null : () => _saveWorkerPayrollAdjustment(isUrdu),
      );
    }

    final fixedType = widget.isWorkerWagePayment
        ? 'expense'
        : widget.isPartySettlement
            ? widget.fixedTransactionType ?? 'expense'
            : widget.fixedTransactionType;

    if (fixedType != null) {
      final buttonText = widget.isWorkerWagePayment &&
              widget.workerWagePaymentToEdit != null
          ? (_workerWagePaymentType == WorkerWagePaymentType.bonus
              ? (isUrdu ? 'بونس اپڈیٹ کریں' : 'Update bonus')
              : (isUrdu ? 'ادائیگی اپڈیٹ کریں' : 'Update payment'))
          : widget.isWorkerWagePayment
              ? switch (_workerWagePaymentType) {
                  WorkerWagePaymentType.wage =>
                    isUrdu ? 'مزدوری ادا کریں' : 'Pay wages',
                  WorkerWagePaymentType.advance =>
                    isUrdu ? 'ایڈوانس ادا کریں' : 'Pay advance',
                  WorkerWagePaymentType.bonus =>
                    isUrdu ? 'بونس درج کریں' : 'Record bonus',
                }
              : widget.isPartySettlement
                  ? (isUrdu
                      ? (fixedType == 'income'
                          ? 'وصولی محفوظ کریں'
                          : 'ادائیگی محفوظ کریں')
                      : (fixedType == 'income'
                          ? 'Save receipt'
                          : 'Save payment'))
                  : widget.isContractInstallment
                      ? (fixedType == 'income'
                          ? (isUrdu ? 'قسط وصول کریں' : 'Receive installment')
                          : (isUrdu ? 'قسط ادا کریں' : 'Pay installment'))
                      : (fixedType == 'income'
                          ? (isUrdu ? 'رقم لی / جمع' : 'Received')
                          : (isUrdu ? 'رقم دی / بنام' : 'Paid'));
      return AppButton(
        key: ValueKey('${fixedType}_save_$_saveStage'),
        text: buttonText,
        isLoading: _isLoading && _activeActionType == fixedType,
        loadingText: (_isLoading && _activeActionType == fixedType)
            ? _saveStageText(isUrdu)
            : null,
        icon: fixedType == 'income'
            ? PhosphorIcons.arrowDownLeft(PhosphorIconsStyle.bold)
            : PhosphorIcons.arrowUpRight(PhosphorIconsStyle.bold),
        color: fixedType == 'income'
            ? AppTheme.incomeColor
            : AppTheme.expenseColor,
        variant: AppButtonVariant.primary,
        size: AppButtonSize.large,
        isFullWidth: true,
        onPressed: _isLoading ? null : () => _saveTransaction(fixedType),
      );
    }

    return Row(
      children: [
        Expanded(
          child: AppButton(
            key: ValueKey('income_save_$_saveStage'),
            text: isUrdu ? 'رقم لی / جمع' : 'Received',
            isLoading: _isLoading && _activeActionType == 'income',
            loadingText: (_isLoading && _activeActionType == 'income')
                ? _saveStageText(isUrdu)
                : null,
            icon: PhosphorIcons.arrowDownLeft(PhosphorIconsStyle.bold),
            color: AppTheme.incomeColor,
            variant: AppButtonVariant.primary,
            size: AppButtonSize.large,
            isFullWidth: true,
            onPressed: _isLoading ? null : () => _saveTransaction('income'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AppButton(
            key: ValueKey('expense_save_$_saveStage'),
            text: isUrdu ? 'رقم دی / بنام' : 'Paid',
            isLoading: _isLoading && _activeActionType == 'expense',
            loadingText: (_isLoading && _activeActionType == 'expense')
                ? _saveStageText(isUrdu)
                : null,
            icon: PhosphorIcons.arrowUpRight(PhosphorIconsStyle.bold),
            color: AppTheme.expenseColor,
            variant: AppButtonVariant.primary,
            size: AppButtonSize.large,
            isFullWidth: true,
            onPressed: _isLoading ? null : () => _saveTransaction('expense'),
          ),
        ),
      ],
    );
  }

  Future<void> _saveWorkerPayrollAdjustment(bool isUrdu) async {
    if (_isLoading) return;
    final workerId = widget.account?.id;
    if (workerId == null) {
      _showSnackBar(
        isUrdu
            ? 'مزدور کی معلومات دستیاب نہیں'
            : 'Worker details are unavailable',
        true,
      );
      return;
    }

    final enteredDate = _parseDateInput(_dateInputController.text);
    if (enteredDate == null) {
      _showSnackBar(
        isUrdu
            ? 'درست تاریخ درج کریں (دن/مہینہ/سال)'
            : 'Enter a valid date (DD/MM/YY)',
        true,
      );
      return;
    }
    final amount = Formatters.tryParseAmount(
          _amountController.text,
          allowDecimals: true,
        ) ??
        0;
    if (!amount.isFinite || amount <= 0) {
      _showSnackBar(
          isUrdu ? 'درست رقم درج کریں' : 'Enter a valid amount', true);
      return;
    }
    final note = _noteController.text.trim();
    if (note.isEmpty) {
      _showSnackBar(
        isUrdu ? 'وجہ یا تفصیل درج کریں' : 'Enter a reason or details',
        true,
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _saveStage = 'local';
    });
    try {
      final payrollService =
          Provider.of<WorkerPayrollService>(context, listen: false);
      final databaseService =
          Provider.of<DatabaseService>(context, listen: false);
      await payrollService.addPayrollAdjustment(
        workerId: workerId,
        type: _workerPayrollAdjustmentType,
        amount: amount,
        note: note,
        databaseService: databaseService,
        date: enteredDate,
      );
      if (!mounted) return;
      AppToast.success(
        context,
        isUrdu ? 'اجرت کا اندراج محفوظ ہو گیا' : 'Payroll entry saved',
      );
      Navigator.pop(context, true);
    } catch (error, stackTrace) {
      debugPrint('Could not save worker payroll entry: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        AppToast.error(
          context,
          isUrdu
              ? 'اجرت کا اندراج محفوظ نہیں ہو سکا'
              : 'Could not save payroll entry',
          subtitle: error.toString(),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _buildWorkerContractSelector(bool isUrdu, String fontFamily) {
    final contracts = Provider.of<ContractService>(context)
        .contracts
        .where(
            (contract) => contract.isIncoming && contract.status != 'completed')
        .toList();
    final selectedContractId =
        contracts.any((contract) => contract.id == _selectedContractId)
            ? _selectedContractId
            : null;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonFormField<String?>(
        initialValue: selectedContractId,
        isExpanded: true,
        dropdownColor: Colors.white,
        borderRadius: BorderRadius.circular(16),
        elevation: 6,
        menuMaxHeight: 300,
        icon: Icon(
          PhosphorIcons.caretDown(),
          color: AppTheme.themeColor,
          size: 18,
        ),
        style: TextStyle(
          color: AppTheme.darkColor,
          fontFamily: fontFamily,
          fontSize: 14,
        ),
        decoration: InputDecoration(
          labelText: isUrdu ? 'متعلقہ ٹھیکہ' : 'Related contract',
          labelStyle: TextStyle(
            fontFamily: isUrdu ? 'NooriNastaleeq' : '',
            color: Colors.grey.shade600,
            fontSize: 13,
            fontWeight: isUrdu ? FontWeight.bold : FontWeight.normal,
          ),
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          fillColor: Colors.white,
          filled: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12.0),
            borderSide: BorderSide(color: Colors.grey[300]!),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12.0),
            borderSide: BorderSide(color: Colors.grey[300]!),
          ),
          focusedBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(12.0)),
            borderSide: BorderSide(color: AppTheme.themeColor, width: 1.5),
          ),
        ),
        items: [
          DropdownMenuItem<String?>(
            value: null,
            child: Row(
              children: [
                Icon(
                  PhosphorIcons.clock(),
                  size: 18,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: UrduAwareText(
                    isUrdu
                        ? 'پرانا بقایا / ٹھیکے سے منسلک نہیں'
                        : 'Old due / Not linked to a contract',
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 13,
                      color: AppTheme.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          ...contracts.map(
            (contract) => DropdownMenuItem<String?>(
              value: contract.id,
              child: Row(
                children: [
                  Icon(
                    PhosphorIcons.fileText(PhosphorIconsStyle.fill),
                    size: 18,
                    color: AppTheme.themeColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: UrduAwareText(
                      contract.title,
                      style: TextStyle(
                        fontFamily: fontFamily,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.darkColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        onChanged: (value) => setState(() => _selectedContractId = value),
      ),
    );
  }

  Widget _buildWorkerPaymentTypeSelector(
    bool isUrdu,
    String? fontFamily,
  ) {
    final types = [
      (
        value: WorkerWagePaymentType.wage,
        label: isUrdu ? 'اجرت کی ادائیگی' : 'Wage payment',
        icon: PhosphorIcons.money(),
      ),
      (
        value: WorkerWagePaymentType.advance,
        label: isUrdu ? 'ایڈوانس' : 'Advance',
        icon: PhosphorIcons.handCoins(),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UrduAwareText(
          isUrdu ? 'ادائیگی کی قسم' : 'Payment type',
          style: TextStyle(
            fontFamily: fontFamily ?? '',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (int i = 0; i < types.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _typeBoxButton(
                  value: types[i].value,
                  label: types[i].label,
                  icon: types[i].icon,
                  fontFamily: fontFamily ?? '',
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _typeBoxButton({
    required WorkerWagePaymentType value,
    required String label,
    required IconData icon,
    required String fontFamily,
  }) {
    final isSelected = _workerWagePaymentType == value;
    return GestureDetector(
      onTap: () => setState(() {
        _workerWagePaymentType = value;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.themeColor.withValues(alpha: 0.12)
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppTheme.themeColor : Colors.grey.shade300,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? AppTheme.themeColor : AppTheme.textSecondary,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: UrduAwareText(
                label,
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected ? AppTheme.themeColor : AppTheme.darkColor,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemRow(
      int index, bool isUrdu, String fontFamily, FontWeight fontWeight) {
    final entry = _itemEntries[index];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F7F9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 5,
                child: RawAutocomplete<String>(
                  key: ValueKey('item_autocomplete_${entry.id}'),
                  focusNode: entry.descriptionFocusNode,
                  textEditingController: entry.descriptionController,
                  optionsBuilder: (TextEditingValue textEditingValue) {
                    if (textEditingValue.text.isEmpty)
                      return const Iterable<String>.empty();
                    final query = textEditingValue.text.toLowerCase();
                    return _allItemNames.where((String option) {
                      return option.toLowerCase().contains(query);
                    });
                  },
                  onSelected: (String selection) {
                    entry.descriptionController.text = selection;

                    final stockItem =
                        _stockItemsByName[selection.trim().toLowerCase()];
                    if (stockItem != null) {
                      entry.unit = stockItem.unit;
                      if (entry.stockItemId != stockItem.id) {
                        entry.stockItemId = null;
                      }
                      final suggestedRate = stockItem.sellingPrice > 0
                          ? stockItem.sellingPrice
                          : stockItem.purchasePrice;
                      _setSuggestedStockRate(entry, suggestedRate);
                      return;
                    }
                    entry.stockItemId = null;

                    // Search in past transactions for the rate
                    final databaseService =
                        Provider.of<DatabaseService>(context, listen: false);
                    final allTxs = databaseService.getAllTransactions();
                    for (var tx in allTxs.reversed) {
                      bool found = false;
                      if (tx.items.isNotEmpty) {
                        for (var it in tx.items) {
                          if (it.description.trim().toLowerCase() ==
                              selection.trim().toLowerCase()) {
                            if (mounted) {
                              setState(() {
                                entry.rateController.text =
                                    Formatters.formatAmountWithoutCurrency(
                                        it.rate);
                                entry.unit = it.unit ?? 'Pieces';
                              });
                            }
                            found = true;
                            break;
                          }
                        }
                      } else if (tx.description.trim().toLowerCase() ==
                          selection.trim().toLowerCase()) {
                        if (mounted) {
                          setState(() {
                            entry.rateController.text =
                                Formatters.formatAmountWithoutCurrency(tx.rate);
                          });
                        }
                        found = true;
                      }
                      if (found) break;
                    }
                  },
                  fieldViewBuilder:
                      (context, controller, focusNode, onFieldSubmitted) {
                    return TextFormField(
                      controller: controller,
                      focusNode: focusNode,
                      maxLines: 1,
                      keyboardType: TextInputType.multiline,
                      textAlign:
                          RegExp(r'[\u0600-\u06FF]').hasMatch(controller.text)
                              ? TextAlign.right
                              : TextAlign.left,
                      style: TextStyle(
                          color: AppTheme.darkColor,
                          fontFamily: fontFamily,
                          fontWeight: fontWeight,
                          fontSize: 16),
                      cursorColor: AppTheme.themeColor,
                      decoration: InputDecoration(
                        labelText: isUrdu ? 'تفصیل' : 'Description',
                        labelStyle: TextStyle(
                            fontFamily: fontFamily,
                            color: Colors.grey.shade600,
                            fontWeight: fontWeight,
                            fontSize: 13),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                        fillColor: Colors.white,
                        filled: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.0),
                            borderSide: BorderSide(color: Colors.grey[300]!)),
                        enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.0),
                            borderSide: BorderSide(color: Colors.grey[300]!)),
                        focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.0),
                            borderSide: const BorderSide(
                                color: AppTheme.themeColor, width: 1.5)),
                        prefixIcon: Icon(PhosphorIcons.note(),
                            color: AppTheme.themeColor, size: 20),
                      ),
                    );
                  },
                  optionsViewBuilder: (context, onSelected, options) {
                    return Align(
                      alignment: Alignment.topLeft,
                      child: Material(
                        elevation: 4.0,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: MediaQuery.of(context).size.width * 0.6,
                          constraints: const BoxConstraints(maxHeight: 200),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListView.builder(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            itemCount: options.length,
                            itemBuilder: (BuildContext context, int index) {
                              final String option = options.elementAt(index);
                              return ListTile(
                                title: UrduAwareText(option,
                                    style: TextStyle(
                                        fontFamily: fontFamily, fontSize: 14)),
                                onTap: () => onSelected(option),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: _buildSmallTextField(
                  controller: entry.quantityController,
                  label: isUrdu ? 'تعداد' : 'Qty',
                  fontFamily: fontFamily,
                  fontWeight: FontWeight.bold,
                  isNumber: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              IconButton(
                onPressed: _addNewItem,
                icon: Icon(PhosphorIcons.plusCircle(PhosphorIconsStyle.fill),
                    color: AppTheme.themeColor, size: 28),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 12),
              Expanded(
                  flex: 3,
                  child: _buildSmallTextField(
                      controller: entry.rateController,
                      label: isUrdu ? 'ریٹ' : 'Rate',
                      fontFamily: fontFamily,
                      fontWeight: FontWeight.bold,
                      isCurrency: true)),
              const SizedBox(width: 8),
              Expanded(
                  flex: 3,
                  child: _buildSmallTextField(
                      controller: entry.totalController,
                      label: isUrdu ? 'کل' : 'Total',
                      fontFamily: fontFamily,
                      fontWeight: FontWeight.bold,
                      isCurrency: true,
                      readOnly: true)),
              if (_itemEntries.length > 1)
                IconButton(
                    icon: Icon(
                        PhosphorIcons.minusCircle(PhosphorIconsStyle.fill),
                        color: AppTheme.expenseColor),
                    onPressed: () => _removeItem(index)),
            ],
          ),
        ],
      ),
    );
  }

  List<String> _availableCategories = [];

  void _loadCategoriesFromProfession(String professionId) {
    final db = Provider.of<DatabaseService>(context, listen: false);
    final masterProfession = db.getProfession(professionId);

    if (masterProfession == null) {
      setState(() => _availableCategories = []);
      return;
    }

    List<String> categories = [];
    if (masterProfession.categories.isNotEmpty) {
      categories = masterProfession.categories
          .map((c) {
            if (c.startsWith('INC:')) return c.substring(4);
            if (c.startsWith('EXP:')) return c.substring(4);
            return c;
          })
          .toSet()
          .toList();
    }

    if (categories.isEmpty) {
      categories = [
        'تنخواہ',
        'فری لانس',
        'کاروبار',
        'کرایہ',
        'بجلی',
        'پانی',
        'دیگر'
      ];
    }

    setState(() => _availableCategories = categories);
  }

  void _resetProfession() {
    setState(() {
      _selectedProfessionId = null;
      _professionSyncType = null;
      _selectedCategory = null;
      _availableCategories = [];
    });
  }

  Widget _buildProfessionSelectionArea(
      bool isUrdu, String fontFamily, FontWeight fontWeight) {
    return _buildProfessionSelector(isUrdu, fontFamily, fontWeight);
  }

  Widget _buildProfessionSelector(
      bool isUrdu, String fontFamily, FontWeight fontWeight) {
    final bool isSelected = _selectedProfessionId != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.themeColor.withValues(alpha: 0.15),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            child: !isSelected
                ? SizedBox(
                    height: 50,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _professions.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, i) {
                        final prof = _professions[i];
                        return _buildProfessionChip(
                          prof: prof,
                          fontFamily: fontFamily,
                        );
                      },
                    ),
                  )
                : Row(
                    children: [
                      GestureDetector(
                        onTap: _resetProfession,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppTheme.themeColor,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    AppTheme.themeColor.withValues(alpha: 0.3),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  _getProfessionIcon(
                                    _professions.firstWhere(
                                      (p) => p.id == _selectedProfessionId,
                                      orElse: () => _professions.first,
                                    ),
                                  ),
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 8),
                              UrduAwareText(
                                _professions
                                    .firstWhere(
                                      (p) => p.id == _selectedProfessionId,
                                      orElse: () => _professions.first,
                                    )
                                    .name,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  fontFamily: fontFamily,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.edit,
                                    color: Colors.white, size: 11),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildTypeMiniButton(
                          type: 'income',
                          icon: PhosphorIcons.arrowDownLeft(),
                          label: isUrdu ? 'آمدن' : 'In',
                          fontFamily: fontFamily,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildTypeMiniButton(
                          type: 'expense',
                          icon: PhosphorIcons.arrowUpRight(),
                          label: isUrdu ? 'خرچ' : 'Out',
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            child: (_selectedProfessionId != null &&
                    _professionSyncType != null)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),
                      Container(
                        height: 1,
                        color: AppTheme.themeColor.withValues(alpha: 0.12),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: _selectedCategory != null
                                  ? AppTheme.incomeColor
                                  : AppTheme.themeColor,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: _selectedCategory != null
                                ? const Icon(Icons.check,
                                    color: Colors.white, size: 13)
                                : Text(
                                    '2',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 6),
                          UrduAwareText(
                            _professionSyncType == 'income'
                                ? (isUrdu
                                    ? 'آمدن کا زمرہ منتخب کریں'
                                    : 'Select income category')
                                : (isUrdu
                                    ? 'خرچ کا زمرہ منتخب کریں'
                                    : 'Select expense category'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _availableCategories.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: UrduAwareText(
                                isUrdu
                                    ? 'اس پیشے میں کوئی زمرہ نہیں'
                                    : 'No categories for this profession',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppTheme.textSecondary,
                                  fontStyle: FontStyle.italic,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            )
                          : SizedBox(
                              height: 70,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: _availableCategories.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (context, i) {
                                  final catName = _availableCategories[i];
                                  return _buildCategoryChip(
                                    id: catName,
                                    name: catName,
                                    icon: _getCategoryIcon(catName),
                                    fontFamily: fontFamily,
                                  );
                                },
                              ),
                            ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildProfessionChip({
    required Profession prof,
    required String fontFamily,
  }) {
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedProfessionId = prof.id;
          _professionSyncType = null;
          _selectedCategory = null;
          _availableCategories = [];
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F7F9),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.themeColor.withValues(alpha: 0.15),
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                _getProfessionIcon(prof),
                color: AppTheme.themeColor,
                size: 17,
              ),
            ),
            const SizedBox(width: 8),
            UrduAwareText(
              prof.name,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.darkColor,
                fontFamily: fontFamily,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeMiniButton({
    required String type,
    required IconData icon,
    required String label,
    required String fontFamily,
  }) {
    final bool isSelected = _professionSyncType == type;
    final Color color =
        type == 'income' ? AppTheme.incomeColor : AppTheme.expenseColor;

    return GestureDetector(
      onTap: () {
        setState(() {
          _professionSyncType = type;
          _selectedCategory = null;
          _loadCategoriesFromProfession(_selectedProfessionId!);
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : color.withValues(alpha: 0.3),
            width: 1.5,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isSelected ? Colors.white : color, size: 15),
            const SizedBox(width: 4),
            Flexible(
              child: UrduAwareText(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: isSelected ? Colors.white : color,
                  fontFamily: fontFamily,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChip({
    required String id,
    required String name,
    required IconData icon,
    required String fontFamily,
  }) {
    final bool isSelected = _selectedCategory == id;

    return GestureDetector(
      onTap: () {
        setState(() => _selectedCategory = id);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 82,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.themeColor.withValues(alpha: 0.08)
              : const Color(0xFFF5F7F9),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppTheme.themeColor : Colors.transparent,
            width: 1.5,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppTheme.themeColor.withValues(alpha: 0.15),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : [],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                color: isSelected ? AppTheme.themeColor : AppTheme.darkColor,
                size: 18),
            const SizedBox(height: 4),
            UrduAwareText(
              name,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: isSelected ? AppTheme.themeColor : AppTheme.darkColor,
                fontFamily: fontFamily,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  IconData _getProfessionIcon(Profession p) {
    IconData displayIcon = PhosphorIcons.briefcase();
    if (p.description != null && p.description!.startsWith('ICON:')) {
      try {
        final parts = p.description!.split('|');
        final iconKey = parts[0].substring(5);
        if (ProfessionsConfig.iconMap.containsKey(iconKey)) {
          displayIcon = ProfessionsConfig.iconMap[iconKey]!;
        }
      } catch (_) {}
    }
    return displayIcon;
  }

  IconData _getCategoryIcon(String categoryName) {
    final name = categoryName.toLowerCase();
    if (name.contains('نقد') || name.contains('cash'))
      return PhosphorIcons.money();
    if (name.contains('ادھار') || name.contains('udhar'))
      return PhosphorIcons.notebook();
    if (name.contains('واپسی') || name.contains('return'))
      return PhosphorIcons.arrowUUpLeft();
    if (name.contains('خریداری') || name.contains('buy'))
      return PhosphorIcons.shoppingBag();
    if (name.contains('کرایہ') || name.contains('rent'))
      return PhosphorIcons.house();
    if (name.contains('بجلی') || name.contains('bill'))
      return PhosphorIcons.lightbulb();
    if (name.contains('پانی') || name.contains('water'))
      return PhosphorIcons.drop();
    if (name.contains('ٹرانسپورٹ') || name.contains('transport'))
      return PhosphorIcons.truck();
    if (name.contains('تنخواہ') || name.contains('salary'))
      return PhosphorIcons.user();
    if (name.contains('اسٹاک') || name.contains('stock'))
      return PhosphorIcons.package();
    if (name.contains('فصل') || name.contains('crop'))
      return PhosphorIcons.plant();
    if (name.contains('بیج') || name.contains('seed'))
      return PhosphorIcons.leaf();
    if (name.contains('کھاد') || name.contains('fertilizer'))
      return PhosphorIcons.flask();
    if (name.contains('مزدوری') || name.contains('labour'))
      return PhosphorIcons.hardHat();
    if (name.contains('دودھ') || name.contains('milk'))
      return PhosphorIcons.drop();
    if (name.contains('چارہ') || name.contains('feed'))
      return PhosphorIcons.plant();
    if (name.contains('دوا') || name.contains('med'))
      return PhosphorIcons.pill();
    if (name.contains('کپڑا') || name.contains('cloth'))
      return PhosphorIcons.scissors();
    if (name.contains('سلائی') || name.contains('stitch'))
      return PhosphorIcons.scissors();
    if (name.contains('فروخت') || name.contains('sale'))
      return PhosphorIcons.shoppingCart();
    if (name.contains('سروس') || name.contains('service'))
      return PhosphorIcons.wrench();
    if (name.contains('دیگر') || name.contains('other'))
      return PhosphorIcons.dotsThree();
    return PhosphorIcons.tag();
  }

  Widget _buildSmallTextField(
      {required TextEditingController controller,
      required String label,
      required String fontFamily,
      required FontWeight fontWeight,
      bool isNumber = false,
      bool isCurrency = false,
      bool readOnly = false,
      String? suffixText}) {
    final isUrdu = isUrduHelper(context);
    return TextFormField(
      controller: controller,
      keyboardType: (isNumber || isCurrency)
          ? TextInputType.numberWithOptions(
              decimal: isNumber && !isCurrency,
            )
          : TextInputType.text,
      inputFormatters: isCurrency
          ? [CurrencyInputFormatter(allowDecimals: false)]
          : (isNumber
              ? [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))]
              : null),
      style: TextStyle(
          color: readOnly ? Colors.grey : AppTheme.darkColor,
          fontFamily: (isNumber || isCurrency) ? '' : fontFamily,
          fontSize: (isNumber || isCurrency) ? 16 : 14,
          fontWeight: fontWeight),
      readOnly: readOnly,
      cursorColor: AppTheme.themeColor,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
            fontFamily: isUrdu ? 'NooriNastaleeq' : '',
            color: Colors.grey.shade600,
            fontSize: 14,
            fontWeight: isUrdu ? FontWeight.bold : FontWeight.normal),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        suffixText: suffixText,
        suffixStyle: const TextStyle(fontSize: 10, color: Colors.grey),
        fillColor: Colors.white,
        filled: true,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12.0),
            borderSide: BorderSide(color: Colors.grey[300]!)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12.0),
            borderSide: BorderSide(color: Colors.grey[300]!)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12.0),
            borderSide:
                const BorderSide(color: AppTheme.themeColor, width: 1.5)),
      ),
    );
  }

  bool isUrduHelper(BuildContext context) {
    return Provider.of<LanguageService>(context, listen: false).isUrdu;
  }

  Widget _buildTextField(
      {required TextEditingController controller,
      required String label,
      bool isNumber = false,
      bool isCurrency = false,
      IconData? icon,
      required String fontFamily,
      required FontWeight fontWeight,
      bool readOnly = false}) {
    final isUrdu = isUrduHelper(context);
    return TextFormField(
      controller: controller,
      keyboardType: (isNumber || isCurrency)
          ? TextInputType.numberWithOptions(
              decimal: isNumber && !isCurrency,
            )
          : TextInputType.text,
      inputFormatters: isCurrency
          ? [CurrencyInputFormatter(allowDecimals: false)]
          : (isNumber
              ? [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))]
              : null),
      readOnly: readOnly,
      style: TextStyle(
          color: AppTheme.darkColor,
          fontFamily: (isNumber || isCurrency) ? '' : fontFamily,
          fontSize: 16,
          fontWeight: fontWeight),
      cursorColor: AppTheme.themeColor,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
            fontFamily: isUrdu ? 'NooriNastaleeq' : '',
            color: Colors.grey.shade600,
            fontSize: 13,
            fontWeight: isUrdu ? FontWeight.bold : FontWeight.normal),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        fillColor: Colors.white,
        filled: true,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12.0),
            borderSide: BorderSide(color: Colors.grey[300]!)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12.0),
            borderSide: BorderSide(color: Colors.grey[300]!)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12.0),
            borderSide:
                const BorderSide(color: AppTheme.themeColor, width: 1.5)),
        prefixIcon: icon != null
            ? Icon(icon, color: AppTheme.themeColor, size: 20)
            : null,
      ),
    );
  }

  Widget _buildEditableDateSelector(
      bool isUrdu, String fontFamily, FontWeight fontWeight) {
    return _buildTextField(
      controller: _dateInputController,
      label: isUrdu ? 'تاریخ' : 'Date',
      icon: PhosphorIcons.calendar(),
      fontFamily: '',
      fontWeight: FontWeight.bold,
    );
  }

  Future<void> _saveTransaction(String type) async {
    if (_isLoading) return;
    final isUrdu = Provider.of<LanguageService>(context, listen: false).isUrdu;
    if (!widget.isPartySettlement &&
        widget.fixedTransactionType != null &&
        widget.fixedTransactionType != type) {
      _showSnackBar(
        isUrdu ? 'اس کارروائی کی اجازت نہیں' : 'This action is not available',
        true,
      );
      return;
    }

    final enteredDate = _parseDateInput(_dateInputController.text);
    if (enteredDate == null) {
      _showSnackBar(
        isUrdu
            ? 'درست تاریخ درج کریں (دن/مہینہ/سال)'
            : 'Enter a valid date (DD/MM/YY)',
        true,
      );
      return;
    }
    _selectedDate = enteredDate;

    if (widget.isWorkerWagePayment && _selectedAccountId == null) {
      _showSnackBar(
        isUrdu ? 'مزدور منتخب کریں' : 'Select a worker',
        true,
      );
      return;
    }
    if (widget.isContractInstallment && widget.initialContractId == null) {
      _showSnackBar(
        isUrdu ? 'متعلقہ ٹھیکہ منتخب نہیں ہے' : 'No contract is selected',
        true,
      );
      return;
    }

    if (!_validateStockAvailability(type, isUrdu)) return;

    final grandTotal = Formatters.tryParseAmount(_amountController.text) ?? 0;
    if (grandTotal <= 0) {
      _showSnackBar(isUrdu ? 'رقم درج کریں' : 'Please enter amount', true);
      return;
    }
    if (widget.isContractInstallment && widget.transactionToEdit != null) {
      AppToast.error(
        context,
        isUrdu
            ? 'اس ادائیگی میں ترمیم یہاں سے ممکن نہیں'
            : 'Editing this payment is not available here',
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _activeActionType = type;
      _saveStage = 'local';
    });
    if (widget.isWorkerWagePayment || widget.isContractInstallment) {
      await _saveSpecialPayment(grandTotal, isUrdu);
      return;
    }

    try {
      final databaseService =
          Provider.of<DatabaseService>(context, listen: false);
      final notificationService =
          Provider.of<NotificationService>(context, listen: false);

      List<TransactionItem> items = [];
      String mainDescription = "";
      for (var entry in _itemEntries) {
        final desc = entry.descriptionController.text;
        final total =
            Formatters.tryParseAmount(entry.totalController.text) ?? 0;
        if (total > 0 || desc.isNotEmpty) {
          items.add(TransactionItem(
            description: desc,
            quantity: _effectiveEntryQuantity(entry),
            rate: Formatters.tryParseAmount(entry.rateController.text) ?? total,
            total: total,
            unit: entry.unit,
            stockItemId: widget.usesInventory ? entry.stockItemId : null,
          ));
          if (desc.isNotEmpty)
            mainDescription += (mainDescription.isEmpty ? "" : ", ") + desc;
        }
      }

      String? profName;
      String? targetProfessionId = _selectedProfessionId;

      if (_selectedProfessionId != null) {
        // Look up profession globally as it could be a Season ID.
        final profession =
            databaseService.getProfession(_selectedProfessionId!);
        if (profession != null) {
          profName = profession.name;

          // If it's a master profession, try to find an active season.
          if (profession.parentId == null) {
            final seasons = databaseService.getSeasons(_selectedProfessionId!);
            final activeSeason =
                seasons.where((season) => season.isActive ?? true).firstOrNull;
            if (activeSeason != null) {
              targetProfessionId = activeSeason.id;
            }
          }
        }
      }

      final existingTransaction = widget.transactionToEdit;
      final isPartySettlement = widget.isPartySettlement;
      final paymentMethod = isPartySettlement ? _selectedPaymentMethod : 'cash';
      final transaction = Transaction(
        id: widget.transactionToEdit?.id ?? AppHelpers.generateId(),
        accountId: _selectedAccountId ?? 'default_account',
        amount: grandTotal,
        receivedAmount: isPartySettlement
            ? grandTotal
            : existingTransaction?.receivedAmount ?? 0,
        pendingAmount: isPartySettlement
            ? 0
            : existingTransaction == null
                ? grandTotal
                : (grandTotal - existingTransaction.receivedAmount)
                    .clamp(0.0, double.infinity)
                    .toDouble(),
        type: type,
        category: widget.isPartySettlement
            ? AccountBalanceUtils.partySettlementCategory
            : (_selectedProfessionId != null && _professionSyncType != null)
                ? '${_professionSyncType == 'income' ? 'INC:' : 'EXP:'}${_selectedCategory ?? 'دیگر'}'
                : (_selectedCategory ?? type),
        paymentMethod: paymentMethod,
        description: isPartySettlement
            ? AccountBalanceUtils.partySettlementDescription(
                type: type,
                paymentMethod: paymentMethod,
                isUrdu: isUrdu,
              )
            : mainDescription.isEmpty
                ? 'دیگر'
                : mainDescription,
        date: _selectedDate,
        quantity: isPartySettlement ? 0 : 1,
        rate: isPartySettlement ? 0 : grandTotal,
        createdAt: widget.transactionToEdit?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
        billImage: _billImages.isNotEmpty
            ? _billImages.map((f) => f.path).join(',')
            : null,
        referenceNumber: _referenceNumberController.text.trim(),
        items: items,
        professionId: targetProfessionId,
        professionName: profName,
        voiceNote: existingTransaction?.voiceNote,
        receiptFromCounterparty:
            widget.transactionToEdit?.receiptFromCounterparty ?? false,
        contractId: existingTransaction?.contractId,
        contractName: existingTransaction?.contractName,
      );

      final isEditing = widget.transactionToEdit != null;
      var billNumberSaveFailed = false;
      if (isEditing) {
        await databaseService.updateTransaction(transaction);
      } else {
        await databaseService.addTransaction(transaction);
        final referenceNumber = transaction.referenceNumber?.trim() ?? '';
        if (referenceNumber.isNotEmpty) {
          try {
            await BillNumbering.saveNextNumber(
              databaseService,
              referenceNumber,
            );
          } catch (error, stackTrace) {
            billNumberSaveFailed = true;
            debugPrint('Could not update the next bill number: $error');
            debugPrintStack(stackTrace: stackTrace);
          }
        }
      }

      var notificationFailed = false;
      var partyNotificationQueued = false;
      if (!isEditing) {
        final account = _accounts
            .where((candidate) => candidate.id == _selectedAccountId)
            .firstOrNull;
        if (account == null || account.phone.trim().isEmpty) {
          notificationFailed = true;
        } else {
          partyNotificationQueued =
              await notificationService.enqueuePendingPartyNotification(
            transaction: transaction,
            partyPhoneNumber: account.phone,
          );
          notificationFailed = !partyNotificationQueued;
        }
      }

      if (!mounted) return;

      final resultMessages = <String>[
        isUrdu
            ? 'فون میں محفوظ؛ کلاؤڈ سنک نیٹ ورک دستیاب ہونے پر ہوگی'
            : 'Saved on this phone; cloud sync will retry when available',
      ];
      if (billNumberSaveFailed) {
        resultMessages.add(isUrdu
            ? 'اگلا بل نمبر اپڈیٹ نہیں ہو سکا۔'
            : 'The next bill number could not be updated.');
      }
      if (!isEditing) {
        if (partyNotificationQueued) {
          resultMessages.add(isUrdu
              ? 'سرگرمی قطار میں محفوظ؛ انٹرنیٹ ملنے پر فیڈ میں شامل ہو گی'
              : 'Activity queued; it will be added to the feed when online');
        } else if (notificationFailed) {
          resultMessages.add(isUrdu
              ? 'پارٹی کا فون نمبر نہیں ملا یا سرگرمی فیڈ میں محفوظ نہیں ہو سکی'
              : 'Party phone missing or activity could not be added to the feed');
        }
      }

      final needsAttention = billNumberSaveFailed ||
          (!isEditing && (notificationFailed || !partyNotificationQueued));
      final toastTitle = needsAttention
          ? (isUrdu
              ? 'لین دین محفوظ؛ توجہ درکار'
              : 'Transaction saved; attention needed')
          : (isUrdu ? 'لین دین محفوظ ہوگیا' : 'Transaction saved');
      final toastSubtitle = resultMessages.join(' • ');

      if (needsAttention) {
        AppToast.warning(context, toastTitle, subtitle: toastSubtitle);
      } else {
        AppToast.success(context, toastTitle, subtitle: toastSubtitle);
      }
      Navigator.pop(context, transaction);
    } catch (error, stackTrace) {
      debugPrint('Could not save transaction: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        AppToast.error(
          context,
          isUrdu ? 'لین دین محفوظ نہیں ہو سکا' : 'Could not save transaction',
          subtitle: error.toString(),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _activeActionType = null;
        });
      }
    }
  }

  void _showSnackBar(String message, bool isError) {
    if (isError) {
      AppToast.error(context, message);
    } else {
      AppToast.success(context, message);
    }
  }

  String _saveStageText(bool isUrdu) {
    switch (_saveStage) {
      case 'cloud':
        return isUrdu ? 'کلاؤڈ سنک...' : 'Cloud sync...';
      case 'notification':
        return isUrdu ? 'اطلاع جا رہی ہے...' : 'Notifying...';
      default:
        return isUrdu ? 'محفوظ ہو رہا ہے...' : 'Saving...';
    }
  }

  @override
  void dispose() {
    _stockService.removeListener(_loadData);
    _amountController.dispose();
    _referenceNumberController.dispose();
    _dateInputController.dispose();
    _noteController.dispose();
    for (var entry in _itemEntries) {
      entry.dispose();
    }
    super.dispose();
  }
}
