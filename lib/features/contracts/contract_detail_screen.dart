// lib/features/contracts/contract_detail_screen.dart

import 'package:account_app/features/accounts/add_transaction_screen.dart';
import 'package:account_app/features/contracts/contract_labor_payment_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/contract_document_service.dart';
import 'package:account_app/core/services/pdf_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/core/models/contract_model.dart';
import 'package:account_app/core/models/transaction_model.dart';
import '../../core/models/account_model.dart';
import 'add_edit_contract_screen.dart';
import 'contract_documents_screen.dart';
import 'package:account_app/core/models/category_model.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/features/professions/add_project_transaction_screen.dart';
import 'package:account_app/features/professions/categories_management_screen.dart';
import 'package:account_app/core/widgets/profile_info_widget.dart';
import 'package:uuid/uuid.dart';

class ContractDetailScreen extends StatefulWidget {
  final String contractId;

  const ContractDetailScreen({super.key, required this.contractId});

  @override
  State<ContractDetailScreen> createState() => _ContractDetailScreenState();
}

class _ContractDetailScreenState extends State<ContractDetailScreen> {
  // ٹیب انڈیکس (0: قسطیں، 1: مزدوری، 2: خرچ)
  int _currentTab = 0;
  bool _isMoneyFlowExpanded = false;

  Future<void> _shareContractPdf(
      ContractModel contract, DatabaseService dbService, bool isUrdu) async {
    try {
      await PdfService().shareContractStatement(
        contract: contract,
        expenses: dbService.transactions
            .where((t) => t.contractId == contract.id && t.type == 'expense')
            .toList(),
        isUrdu: isUrdu,
      );
    } catch (error) {
      if (!mounted) return;
      AppToast.error(
        context,
        isUrdu ? 'PDF شیئر نہیں ہو سکی' : 'Could not share PDF',
        subtitle: error.toString(),
      );
    }
  }

  // ═══════════════════════════════════════════════════════════
  // موجودہ ڈائلاگ/فنکشنز — برقرار
  // ═══════════════════════════════════════════════════════════
  Future<void> _manageContractExpenseCategories(
    BuildContext context,
    DatabaseService db,
    bool isUrdu,
  ) async {
    const parentId = 'contract_expenses';
    final categories = db
        .getCategories()
        .where((category) => category.parentId == parentId)
        .toList();
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => CategoriesManagementScreen(
          categories: categories.map((category) => category.name).toList(),
          isUrdu: isUrdu,
          categoryType: ProfessionCategory.general,
          title: isUrdu ? 'ٹھیکہ خرچ کے زمرے' : 'Contract Expense Categories',
          description: isUrdu
              ? 'یہ زمرے صرف ٹھیکے کے اخراجات کے لیے ہیں، پیشوں سے الگ۔'
              : 'These categories are only for contract expenses, separate from professions.',
          useDefaultCategories: false,
          onCategoriesUpdated: (updatedNames) async {
            final currentByName = {
              for (final category in categories)
                category.name.toLowerCase(): category,
            };
            final updatedNamesLower =
                updatedNames.map((name) => name.toLowerCase()).toSet();
            for (final category in categories) {
              if (!updatedNamesLower.contains(category.name.toLowerCase())) {
                await db.deleteCategory(category.id);
              }
            }
            for (final name in updatedNames) {
              if (currentByName.containsKey(name.toLowerCase())) continue;
              final now = DateTime.now();
              await db.addCategory(
                Category(
                  id: 'contract_expense_${const Uuid().v4()}',
                  name: name,
                  type: CategoryType.expense,
                  parentId: parentId,
                  color: '#D97706',
                  icon: 'package',
                  createdAt: now,
                  updatedAt: now,
                ),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _confirmStatusChange(
    ContractModel contract,
    ContractService contractService,
    bool isUrdu,
  ) async {
    final completing = contract.status != 'completed';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: UrduAwareText(
          completing
              ? (isUrdu ? 'ٹھیکہ مکمل کریں؟' : 'Complete this contract?')
              : (isUrdu ? 'ٹھیکہ دوبارہ جاری کریں؟' : 'Reopen this contract?'),
        ),
        content: UrduAwareText(
          completing
              ? (isUrdu
                  ? 'کیا اس ٹھیکے کا کام مکمل ہو چکا ہے؟ بقایا رقم الگ رہے گی اور مکمل ہونے کے بعد بھی وصول کی جا سکے گی۔'
                  : 'Is the work complete? Any outstanding balance will remain and can still be collected.')
              : (isUrdu
                  ? 'کیا آپ اس ٹھیکے کو دوبارہ جاری کرنا چاہتے ہیں؟'
                  : 'Do you want to reopen this contract?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: UrduAwareText(isUrdu ? 'واپس' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: UrduAwareText(
              completing
                  ? (isUrdu ? 'کام مکمل ہے' : 'Mark complete')
                  : (isUrdu ? 'دوبارہ جاری کریں' : 'Reopen'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final databaseService =
          Provider.of<DatabaseService>(context, listen: false);
      await contractService.updateContract(
        contract.copyWith(status: completing ? 'completed' : 'active'),
        databaseService: databaseService,
      );
      await databaseService.syncWithFirebase();
    } catch (error) {
      if (!mounted) return;
      AppToast.error(
        context,
        isUrdu ? 'اسٹیٹس تبدیل نہیں ہو سکا' : 'Could not update status',
        subtitle: error.toString(),
      );
    }
  }

  void _showAddPaymentDialog(
    BuildContext context,
    ContractModel contract,
    bool isUrdu, {
    ContractPayment? paymentToEdit,
  }) {
    if (paymentToEdit == null) {
      final party = Provider.of<DatabaseService>(context, listen: false)
          .getAccount(contract.partyId);
      if (party == null) {
        AppToast.error(
          context,
          isUrdu
              ? 'پارٹی کا کھاتہ نہیں ملا'
              : 'Contract party account not found',
        );
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AddTransactionScreen(
            account: party,
            fixedTransactionType: contract.isIncoming ? 'income' : 'expense',
            mode: AddTransactionMode.contractInstallment,
            initialContractId: contract.id,
            initialDescription: contract.title,
          ),
        ),
      );
      return;
    }

    final amountController =
        TextEditingController(text: paymentToEdit.amount.round().toString());
    final noteController = TextEditingController(text: paymentToEdit.note);
    final databaseService =
        Provider.of<DatabaseService>(context, listen: false);
    var paymentDate = paymentToEdit.date;
    final savedPaymentMethod = databaseService
        .getTransaction('contract_${contract.id}_${paymentToEdit.id}')
        ?.paymentMethod;
    var paymentMethod = const {
      'cash',
      'bank_transfer',
      'mobile_wallet',
      'cheque',
    }.contains(savedPaymentMethod)
        ? savedPaymentMethod!
        : 'cash';

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.lightColor,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: UrduAwareText(
            isUrdu ? 'قسط میں ترمیم کریں' : 'Edit Installment',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppTheme.darkColor,
              fontSize: 16,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _dialogField(
                controller: amountController,
                label: isUrdu ? 'رقم (Rs)' : 'Amount (Rs)',
                isNumber: true,
              ),
              const SizedBox(height: 12),
              _dialogField(
                controller: noteController,
                label: isUrdu ? 'نوٹ / تفصیل' : 'Note',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: dialogContext,
                    initialDate: paymentDate,
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (picked != null) {
                    setDialogState(() => paymentDate = picked);
                  }
                },
                icon: const Icon(Icons.calendar_today_outlined),
                label: UrduAwareText(Formatters.formatDate(paymentDate)),
              ),
              DropdownButtonFormField<String>(
                value: paymentMethod,
                decoration: InputDecoration(
                  labelText: isUrdu ? 'ادائیگی کا طریقہ' : 'Payment method',
                ),
                items: [
                  DropdownMenuItem(
                    value: 'cash',
                    child: UrduAwareText(isUrdu ? 'نقد' : 'Cash'),
                  ),
                  DropdownMenuItem(
                    value: 'bank_transfer',
                    child: UrduAwareText(isUrdu ? 'بینک' : 'Bank'),
                  ),
                  DropdownMenuItem(
                    value: 'mobile_wallet',
                    child:
                        UrduAwareText(isUrdu ? 'موبائل والٹ' : 'Mobile wallet'),
                  ),
                  DropdownMenuItem(
                    value: 'cheque',
                    child: UrduAwareText(isUrdu ? 'چیک' : 'Cheque'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => paymentMethod = value);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel',
                  style: const TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.themeColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                final amount =
                    Formatters.tryParseAmount(amountController.text.trim())
                            ?.roundToDouble() ??
                        0.0;
                if (amount <= 0) {
                  AppToast.warning(context,
                      isUrdu ? 'درست رقم درج کریں' : 'Enter a valid amount');
                  return;
                }
                final contractService =
                    Provider.of<ContractService>(context, listen: false);
                final dbService =
                    Provider.of<DatabaseService>(context, listen: false);
                try {
                  await contractService.editClientPayment(
                    contractId: contract.id,
                    paymentId: paymentToEdit.id,
                    amount: amount,
                    note: noteController.text.trim(),
                    databaseService: dbService,
                    date: paymentDate,
                    paymentMethod: paymentMethod,
                  );
                } catch (error) {
                  if (!context.mounted) return;
                  AppToast.error(
                    context,
                    isUrdu
                        ? 'قسط محفوظ نہیں ہو سکی'
                        : 'Could not save installment',
                    subtitle: error.toString(),
                  );
                  return;
                }
                if (!dialogContext.mounted || !context.mounted) return;
                Navigator.pop(dialogContext);
                AppToast.success(
                  context,
                  isUrdu ? 'قسط اپڈیٹ ہو گئی' : 'Installment updated',
                );
              },
              child: UrduAwareText(
                isUrdu ? 'محفوظ کریں' : 'Save',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDescriptionDialog(BuildContext context, String rawDescription,
      bool isUrdu, String? fontFamily) {
    final lines = rawDescription
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.lightColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(PhosphorIcons.bookOpen(),
                color: AppTheme.slateColor, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: UrduAwareText(
                isUrdu
                    ? 'کام کی تفصیل (ریڈنگ موڈ)'
                    : 'Work Details (Reading Mode)',
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: AppTheme.darkColor,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: MediaQuery.of(context).size.width * 0.85,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.55,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(lines.length, (index) {
                  final text =
                      lines[index].replaceAll(RegExp(r'^\d+[\.\-\)]\s*'), '');
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        UrduAwareText(
                          '${index + 1}.',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.slateColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: UrduAwareText(
                            text,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontFamily: fontFamily,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.darkColor,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.slateColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: UrduAwareText(
              isUrdu ? 'بند کریں' : 'Close',
              style: TextStyle(
                  fontFamily: fontFamily, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showTermsDialog(
      BuildContext context, String terms, bool isUrdu, String? fontFamily) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.lightColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(PhosphorIcons.scroll(), color: AppTheme.themeColor, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: UrduAwareText(
                isUrdu ? 'شرائط و ضوابط' : 'Terms & Conditions',
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: AppTheme.darkColor,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: UrduAwareText(
            terms,
            style: TextStyle(fontFamily: fontFamily, fontSize: 13, height: 1.5),
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.themeColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: UrduAwareText(isUrdu ? 'بند کریں' : 'Close',
                style: TextStyle(
                    fontFamily: fontFamily, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _showLaborPaymentDialog(
    ContractModel contract,
    bool isUrdu, {
    ContractLaborPayment? paymentToEdit,
  }) async {
    final database = Provider.of<DatabaseService>(context, listen: false);
    final workerAccounts = database.accounts
        .where((account) => account.isActive && account.isWorkerAccount)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    Account? selectedWorker;
    for (final account in workerAccounts) {
      if (account.id == paymentToEdit?.workerId ||
          account.name.trim().toLowerCase() ==
              paymentToEdit?.workerName.trim().toLowerCase()) {
        selectedWorker = account;
        break;
      }
    }
    final draft = await showDialog<ContractLaborPaymentDraft>(
      context: context,
      builder: (_) => ContractLaborPaymentDialog(
        isUrdu: isUrdu,
        isEditing: paymentToEdit != null,
        workerAccounts: workerAccounts,
        initialWorker: selectedWorker,
        initialWorkerName: paymentToEdit?.workerName ?? '',
        initialAmount: paymentToEdit?.amount,
        initialNote: paymentToEdit?.note ?? '',
      ),
    );
    if (draft == null || !mounted) return;
    try {
      final service = Provider.of<ContractService>(context, listen: false);
      if (paymentToEdit == null) {
        await service.addLaborPayment(
          contractId: contract.id,
          workerId: draft.worker.id,
          amount: draft.amount,
          note: draft.note,
          databaseService: database,
        );
      } else {
        await service.editLaborPayment(
          contractId: contract.id,
          paymentId: paymentToEdit.id,
          workerId: draft.worker.id,
          amount: draft.amount,
          note: draft.note,
          databaseService: database,
        );
      }
      if (mounted) {
        AppToast.success(
          context,
          isUrdu ? 'مزدوری محفوظ ہو گئی' : 'Labor payment saved',
        );
      }
    } catch (error) {
      if (mounted) {
        AppToast.error(
          context,
          isUrdu ? 'مزدوری محفوظ نہیں ہو سکی' : 'Could not save labor payment',
          subtitle: error.toString(),
        );
      }
    }
  }

  Future<void> _showLaborPaymentActions(
    ContractModel contract,
    ContractLaborPayment payment,
    bool isUrdu,
  ) async {
    if (payment.workerPayrollPaymentId != null) {
      AppToast.info(
        context,
        isUrdu
            ? 'اس ادائیگی میں پے رول سے ترمیم کریں'
            : 'Edit this payment from worker payroll',
      );
      return;
    }
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: UrduAwareText(isUrdu ? 'ترمیم' : 'Edit'),
              onTap: () => Navigator.pop(sheetContext, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: UrduAwareText(isUrdu ? 'حذف کریں' : 'Delete'),
              onTap: () => Navigator.pop(sheetContext, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      await _showLaborPaymentDialog(
        contract,
        isUrdu,
        paymentToEdit: payment,
      );
    } else if (action == 'delete') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: UrduAwareText(isUrdu ? 'مزدوری حذف کریں؟' : 'Delete payment?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: UrduAwareText(isUrdu ? 'واپس' : 'Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: UrduAwareText(isUrdu ? 'حذف کریں' : 'Delete'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await Provider.of<ContractService>(context, listen: false)
            .deleteLaborPayment(
          contractId: contract.id,
          paymentId: payment.id,
          databaseService: Provider.of<DatabaseService>(context, listen: false),
        );
        if (mounted) {
          AppToast.success(
            context,
            isUrdu ? 'مزدوری حذف ہو گئی' : 'Labor payment deleted',
          );
        }
      } catch (error) {
        if (mounted) {
          AppToast.error(
            context,
            isUrdu ? 'مزدوری حذف نہیں ہو سکی' : 'Could not delete payment',
            subtitle: error.toString(),
          );
        }
      }
    }
  }

  void _showItemsDialog(BuildContext context, ContractModel contract,
      bool isUrdu, String? fontFamily) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.lightColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(PhosphorIcons.listBullets(),
                color: AppTheme.themeColor, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: UrduAwareText(
                isUrdu ? 'آئٹمز / ریٹ لسٹ' : 'Items / Rate List',
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: AppTheme.darkColor,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: MediaQuery.of(context).size.width * 0.85,
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.55),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  ...contract.items.map((item) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE5E7EB)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              UrduAwareText(
                                item.name,
                                style: TextStyle(
                                  fontFamily: fontFamily,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.darkColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  UrduAwareText(
                                    '${_fmtNum(item.quantity)} ${item.unit} × ${Formatters.formatAmountWithCurrency(item.rate)}',
                                    style: TextStyle(
                                      fontFamily: fontFamily,
                                      fontSize: 11,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                  const Spacer(),
                                  UrduAwareText(
                                    Formatters.formatAmountWithCurrency(
                                        item.amount),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: AppTheme.themeColor,
                                    ),
                                  ),
                                ],
                              ),
                              if (item.note.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: UrduAwareText(
                                    item.note,
                                    style: TextStyle(
                                      fontFamily: fontFamily,
                                      fontSize: 10.5,
                                      color: AppTheme.textSecondary,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      )),
                  Divider(color: AppTheme.themeColor.withValues(alpha: 0.3)),
                  Row(
                    children: [
                      UrduAwareText(
                        isUrdu ? 'کل:' : 'Total:',
                        style: TextStyle(
                          fontFamily: fontFamily,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: AppTheme.darkColor,
                        ),
                      ),
                      const Spacer(),
                      UrduAwareText(
                        Formatters.formatAmountWithCurrency(
                            contract.itemsTotal),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.themeColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.themeColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: UrduAwareText(isUrdu ? 'بند کریں' : 'Close',
                style: TextStyle(
                    fontFamily: fontFamily, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _showMilestonesSheet(
    BuildContext context,
    ContractModel contract,
    ContractService service,
    bool isUrdu,
    String? fontFamily,
  ) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.lightColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(PhosphorIcons.flag(), color: AppTheme.themeColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: UrduAwareText(
                          isUrdu ? 'کام کے مراحل' : 'Milestones',
                          style: TextStyle(
                            fontFamily: fontFamily,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: AppTheme.darkColor,
                          ),
                        ),
                      ),
                      UrduAwareText(
                        '${contract.milestonesCompleted}/${contract.milestones.length}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.themeColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.6,
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        children: contract.milestones.map((m) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: m.isCompleted
                                    ? AppTheme.incomeColor
                                        .withValues(alpha: 0.1)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: m.isCompleted
                                      ? AppTheme.incomeColor
                                          .withValues(alpha: 0.4)
                                      : const Color(0xFFE5E7EB),
                                ),
                              ),
                              child: Row(
                                children: [
                                  GestureDetector(
                                    onTap: () async {
                                      final updated =
                                          contract.milestones.map((x) {
                                        if (x.id == m.id) {
                                          return x.copyWith(
                                            isCompleted: !x.isCompleted,
                                            completedAt: !x.isCompleted
                                                ? DateTime.now()
                                                : null,
                                            clearCompletedAt: x.isCompleted,
                                          );
                                        }
                                        return x;
                                      }).toList();
                                      await service.updateContract(
                                        contract.copyWith(milestones: updated),
                                      );
                                      if (ctx.mounted) {
                                        Navigator.pop(ctx);
                                      }
                                    },
                                    child: Icon(
                                      m.isCompleted
                                          ? Icons.check_circle_rounded
                                          : Icons
                                              .radio_button_unchecked_rounded,
                                      size: 22,
                                      color: m.isCompleted
                                          ? AppTheme.incomeColor
                                          : AppTheme.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        UrduAwareText(
                                          m.title,
                                          style: TextStyle(
                                            fontFamily: fontFamily,
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.darkColor,
                                            decoration: m.isCompleted
                                                ? TextDecoration.lineThrough
                                                : null,
                                          ),
                                        ),
                                        if (m.amount > 0)
                                          Text(
                                            Formatters.formatAmountWithCurrency(
                                                m.amount),
                                            textDirection: TextDirection.ltr,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w900,
                                              color: AppTheme.themeColor,
                                            ),
                                          ),
                                        if (m.description.isNotEmpty)
                                          UrduAwareText(
                                            m.description,
                                            style: TextStyle(
                                              fontFamily: fontFamily,
                                              fontSize: 11,
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
                                        if (m.dueDate != null)
                                          UrduAwareText(
                                            Formatters.formatDate(m.dueDate!),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontFamily: fontFamily,
                                              color: m.isOverdue
                                                  ? AppTheme.expenseColor
                                                  : AppTheme.textSecondary,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _fmtNum(double v) => v.round().toString();

  Widget _dialogField({
    required TextEditingController controller,
    required String label,
    bool isNumber = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      inputFormatters:
          isNumber ? [FilteringTextInputFormatter.digitsOnly] : null,
      style: const TextStyle(color: AppTheme.darkColor, fontSize: 13.5),
      decoration: InputDecoration(
        labelText: label,
        labelStyle:
            const TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
        filled: true,
        fillColor: AppTheme.backgroundColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.themeColor, width: 1.5),
        ),
      ),
    );
  }

  void _showFinalizeAmountDialog(
    BuildContext context,
    ContractModel contract,
    ContractService contractService,
    bool isUrdu,
    String? fontFamily,
  ) {
    final amountController = TextEditingController(
      text: contract.totalAmount > 0
          ? contract.totalAmount.round().toString()
          : '',
    );
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.lightColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: UrduAwareText(
          isUrdu ? 'حتمی رقم طے کریں' : 'Finalize Contract Amount',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontFamily: fontFamily,
            color: AppTheme.darkColor,
            fontSize: 16,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (contract.totalPaid > 0) ...[
              UrduAwareText(
                isUrdu
                    ? 'اب تک وصول / ادا شدہ: ${Formatters.formatAmountWithCurrency(contract.totalPaid)}'
                    : 'Already paid: ${Formatters.formatAmountWithCurrency(contract.totalPaid)}',
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: fontFamily,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
            ],
            _dialogField(
              controller: amountController,
              label: isUrdu ? 'حتمی رقم (Rs)' : 'Final Amount (Rs)',
              isNumber: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: UrduAwareText(
              isUrdu ? 'منسوخ' : 'Cancel',
              style: TextStyle(
                fontFamily: fontFamily,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.themeColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              final amount =
                  Formatters.tryParseAmount(amountController.text.trim())
                          ?.roundToDouble() ??
                      0.0;
              if (amount <= 0) {
                AppToast.warning(
                  context,
                  isUrdu ? 'درست رقم درج کریں' : 'Enter a valid amount',
                );
                return;
              }
              if (amount < contract.totalPaid) {
                AppToast.warning(
                  context,
                  isUrdu
                      ? 'حتمی رقم ادا شدہ رقم سے کم نہیں ہو سکتی'
                      : 'Final amount cannot be less than paid amount',
                );
                return;
              }
              try {
                final databaseService =
                    Provider.of<DatabaseService>(context, listen: false);
                await contractService.updateContract(
                  contract.copyWith(
                    totalAmount: amount,
                    isOpenAmount: false,
                  ),
                  databaseService: databaseService,
                );
                // کلاؤڈ سنک ناکام ہو تو بھی رقم مقامی طور پر محفوظ ہے
                try {
                  await databaseService.syncWithFirebase();
                } catch (error) {
                  debugPrint('Sync after finalize failed: $error');
                }
              } catch (error) {
                if (!context.mounted) return;
                AppToast.error(
                  context,
                  isUrdu
                      ? 'رقم محفوظ نہیں ہو سکی'
                      : 'Could not finalize amount',
                  subtitle: error.toString(),
                );
                return;
              }
              if (!dialogContext.mounted || !context.mounted) return;
              Navigator.pop(dialogContext);
              AppToast.success(
                context,
                isUrdu ? 'حتمی رقم طے ہو گئی' : 'Contract amount finalized',
              );
            },
            child: UrduAwareText(
              isUrdu ? 'محفوظ کریں' : 'Save',
              style: TextStyle(
                fontFamily: fontFamily,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // BUILD — نیا کمانڈ سینٹر
  // ═══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;
    final contractService = Provider.of<ContractService>(context);
    final topPadding = MediaQuery.of(context).padding.top;

    final contract = contractService.contracts.firstWhere(
      (c) => c.id == widget.contractId,
      orElse: () => ContractModel(
        id: '',
        partyId: '',
        partyName: '',
        title: isUrdu ? 'ٹھیکہ نہیں ملا' : 'Contract not found',
        totalAmount: 0,
        startDate: DateTime.now(),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );

    if (contract.id.isEmpty) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        body: SafeArea(
          child: Center(
              child: UrduAwareText(isUrdu ? 'ٹھیکہ موجود نہیں' : 'Not found')),
        ),
      );
    }

    final dbService = Provider.of<DatabaseService>(context);
    final contractExpenseTransactions = dbService.transactions
        .where((transaction) =>
            transaction.contractId == contract.id &&
            transaction.type == 'expense' &&
            !transaction.id.startsWith('contract_charge_') &&
            !transaction.id.startsWith('contract_${contract.id}_') &&
            !transaction.id.startsWith('labor_${contract.id}_') &&
            !transaction.id.startsWith('worker_wage_') &&
            transaction.category != 'مزدوری')
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final contractExpenses = contractExpenseTransactions.fold<double>(
      0,
      (total, transaction) => total + transaction.amount,
    );
    final actualCosts = contract.totalLaborPaid + contractExpenses;
    final cashProfit =
        contract.isIncoming ? contract.totalPaid - actualCosts : null;

    Account? partyAccount;
    if (contract.partyId.isNotEmpty) {
      partyAccount = dbService.getAccount(contract.partyId);
    }
    if (partyAccount == null && contract.partyName.isNotEmpty) {
      for (final acc in dbService.accounts) {
        if (acc.name.trim().toLowerCase() ==
            contract.partyName.trim().toLowerCase()) {
          partyAccount = acc;
          break;
        }
      }
    }

    return Directionality(
      textDirection: languageService.textDirection,
      child: Scaffold(
        backgroundColor: AppTheme.headerCardBg,
        body: Column(
          children: [
            // 1. Top Edge-to-Edge Header
            Container(
              color: AppTheme.headerCardBg,
              padding: EdgeInsets.fromLTRB(8, topPadding + 4, 8, 12),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: IconButtonTheme(
                      data: AppBarIconButtonTheme.forHeader(onDark: true),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back_rounded),
                            onPressed: () => Navigator.pop(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: UrduAwareText(
                              contract.title,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                fontFamily: fontFamily,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (contract.documents.isNotEmpty)
                            IconButton(
                              tooltip:
                                  isUrdu ? 'معاہدے کی تصاویر' : 'Documents',
                              icon: const Icon(Icons.attach_file_rounded),
                              onPressed: () => Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ContractDocumentsScreen(
                                    contractTitle: contract.title,
                                    contractId: contract.id,
                                    documents: contract.documents,
                                    isUrdu: isUrdu,
                                  ),
                                ),
                              ),
                            ),
                          PopupMenuButton<String>(
                            icon: Icon(PhosphorIcons.dotsThreeVertical()),
                            color: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            onSelected: (value) {
                              if (value == 'edit') {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => AddEditContractScreen(
                                        contractToEdit: contract),
                                  ),
                                );
                              } else if (value == 'share') {
                                _shareContractPdf(contract, dbService, isUrdu);
                              } else if (value == 'status') {
                                _confirmStatusChange(
                                    contract, contractService, isUrdu);
                              } else if (value == 'finalize') {
                                _showFinalizeAmountDialog(context, contract,
                                    contractService, isUrdu, fontFamily);
                              } else if (value == 'categories') {
                                _manageContractExpenseCategories(
                                    context, dbService, isUrdu);
                              } else if (value == 'terms') {
                                showDialog(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    backgroundColor: AppTheme.lightColor,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(20)),
                                    title: UrduAwareText(isUrdu
                                        ? 'شرائط و ضوابط'
                                        : 'Terms & Conditions'),
                                    content: UrduAwareText(
                                        contract.terms.isNotEmpty
                                            ? contract.terms
                                            : (isUrdu
                                                ? 'کوئی شرط درج نہیں'
                                                : 'No terms specified')),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx),
                                        child: UrduAwareText(
                                            isUrdu ? 'بند کریں' : 'Close'),
                                      ),
                                    ],
                                  ),
                                );
                              }
                            },
                            itemBuilder: (context) => [
                              PopupMenuItem(
                                value: 'edit',
                                child: UrduAwareText(
                                    isUrdu ? 'ترمیم کریں' : 'Edit'),
                              ),
                              PopupMenuItem(
                                value: 'share',
                                child: UrduAwareText(
                                    isUrdu ? 'PDF شیئر کریں' : 'Share PDF'),
                              ),
                              PopupMenuItem(
                                value: 'status',
                                child: UrduAwareText(contract.status ==
                                        'completed'
                                    ? (isUrdu ? 'دوبارہ جاری کریں' : 'Reopen')
                                    : (isUrdu ? 'مکمل کریں' : 'Mark Complete')),
                              ),
                              PopupMenuItem(
                                value: 'finalize',
                                child: UrduAwareText(isUrdu
                                    ? 'حتمی رقم طے کریں'
                                    : 'Finalize Amount'),
                              ),
                              PopupMenuItem(
                                value: 'categories',
                                child: UrduAwareText(isUrdu
                                    ? 'خرچ کے زمرے'
                                    : 'Expense Categories'),
                              ),
                              PopupMenuItem(
                                value: 'terms',
                                child: UrduAwareText(
                                    isUrdu ? 'شرائط دیکھیں' : 'View Terms'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  _buildDNAHeader(
                    contract,
                    partyAccount,
                    isUrdu,
                    fontFamily,
                    cashProfit,
                  ),
                ],
              ),
            ),

            // 2. Bottom Content Body with Rounded Top Corners overlapping header
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  color: AppTheme.backgroundColor,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 0, vertical: 8),
                    child: Column(
                      children: [
                        _buildSiteInfoCard(contract, isUrdu, fontFamily),
                        _buildWaterfallCard(contract, contractExpenses,
                            cashProfit, isUrdu, fontFamily),
                        _buildQuickActions(contract, isUrdu, fontFamily),
                        _buildTabBar(contract, isUrdu, fontFamily,
                            contractExpenseTransactions.length),
                        _buildCurrentTabContent(
                          contract,
                          contractExpenseTransactions,
                          isUrdu,
                          fontFamily,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // APP BAR
  // ═══════════════════════════════════════════════════════════
  PreferredSizeWidget _buildAppBar(
    ContractModel contract,
    bool isUrdu,
    String? fontFamily,
    ContractService contractService,
    DatabaseService dbService,
    Account? partyAccount,
  ) {
    return AppBar(
      backgroundColor: AppTheme.headerCardBg,
      foregroundColor: Colors.white,
      title: UrduAwareText(
        contract.title,
        style: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.bold,
          fontSize: 18,
          color: Colors.white,
        ),
      ),
      actions: [
        if (contract.documents.isNotEmpty)
          IconButton(
            tooltip: isUrdu ? 'معاہدے کی تصاویر' : 'Documents',
            icon: const Icon(Icons.attach_file_rounded, color: Colors.white),
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => ContractDocumentsScreen(
                  contractTitle: contract.title,
                  contractId: contract.id,
                  documents: contract.documents,
                  isUrdu: isUrdu,
                ),
              ),
            ),
          ),
        PopupMenuButton<String>(
          icon: Icon(PhosphorIcons.dotsThreeVertical(), color: Colors.white),
          color: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onSelected: (value) {
            if (value == 'edit') {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      AddEditContractScreen(contractToEdit: contract),
                ),
              );
            } else if (value == 'share') {
              _shareContractPdf(contract, dbService, isUrdu);
            } else if (value == 'status') {
              _confirmStatusChange(contract, contractService, isUrdu);
            } else if (value == 'finalize') {
              _showFinalizeAmountDialog(
                  context, contract, contractService, isUrdu, fontFamily);
            } else if (value == 'categories') {
              _manageContractExpenseCategories(context, dbService, isUrdu);
            } else if (value == 'terms') {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  backgroundColor: AppTheme.lightColor,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20)),
                  title: UrduAwareText(
                      isUrdu ? 'شرائط و ضوابط' : 'Terms & Conditions'),
                  content: SingleChildScrollView(
                    child: UrduAwareText(
                      contract.terms,
                      style: TextStyle(fontFamily: fontFamily, fontSize: 13),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: UrduAwareText(isUrdu ? 'بند کریں' : 'Close'),
                    ),
                  ],
                ),
              );
            } else if (value == 'delete') {
              _confirmDeleteContract(
                  contract, isUrdu, contractService, dbService);
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'edit',
              child: Row(
                children: [
                  Icon(PhosphorIcons.pencilSimple(),
                      size: 18, color: AppTheme.themeColor),
                  const SizedBox(width: 10),
                  UrduAwareText(
                    isUrdu ? 'ترمیم کریں' : 'Edit',
                    style: TextStyle(
                        fontFamily: fontFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.darkColor),
                  ),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'share',
              child: Row(
                children: [
                  Icon(PhosphorIcons.shareNetwork(),
                      size: 18, color: AppTheme.themeColor),
                  const SizedBox(width: 10),
                  UrduAwareText(
                    isUrdu ? 'PDF شیئر کریں' : 'Share PDF',
                    style: TextStyle(
                        fontFamily: fontFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.darkColor),
                  ),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'status',
              child: Row(
                children: [
                  Icon(
                      contract.status == 'active'
                          ? PhosphorIcons.checkCircle()
                          : PhosphorIcons.clock(),
                      size: 18,
                      color: AppTheme.themeColor),
                  const SizedBox(width: 10),
                  UrduAwareText(
                    contract.status == 'active'
                        ? (isUrdu ? 'مکمل نشان زد کریں' : 'Mark Done')
                        : (isUrdu ? 'دوبارہ جاری کریں' : 'Mark Active'),
                    style: TextStyle(
                        fontFamily: fontFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.darkColor),
                  ),
                ],
              ),
            ),
            if (contract.isOpenAmount)
              PopupMenuItem(
                value: 'finalize',
                child: Row(
                  children: [
                    Icon(PhosphorIcons.checkCircle(),
                        size: 18, color: AppTheme.incomeColor),
                    const SizedBox(width: 10),
                    UrduAwareText(
                      isUrdu ? 'حتمی رقم طے کریں' : 'Finalize Amount',
                      style: TextStyle(
                          fontFamily: fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor),
                    ),
                  ],
                ),
              ),
            PopupMenuItem(
              value: 'categories',
              child: Row(
                children: [
                  Icon(PhosphorIcons.gear(),
                      size: 18, color: AppTheme.themeColor),
                  const SizedBox(width: 10),
                  UrduAwareText(
                    isUrdu ? 'خرچ کے زمرے' : 'Expense Categories',
                    style: TextStyle(
                        fontFamily: fontFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.darkColor),
                  ),
                ],
              ),
            ),
            if (contract.terms.isNotEmpty)
              PopupMenuItem(
                value: 'terms',
                child: Row(
                  children: [
                    Icon(PhosphorIcons.scroll(),
                        size: 18, color: AppTheme.themeColor),
                    const SizedBox(width: 10),
                    UrduAwareText(
                      isUrdu ? 'شرائط و ضوابط' : 'Terms',
                      style: TextStyle(
                          fontFamily: fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor),
                    ),
                  ],
                ),
              ),
            PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(PhosphorIcons.trash(),
                      size: 18, color: AppTheme.expenseColor),
                  const SizedBox(width: 10),
                  UrduAwareText(
                    isUrdu ? 'حذف کریں' : 'Delete',
                    style: TextStyle(
                        fontFamily: fontFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.expenseColor),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _confirmDeleteContract(ContractModel contract, bool isUrdu,
      ContractService contractService, DatabaseService dbService) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: UrduAwareText(
          isUrdu ? 'ٹھیکہ حذف کریں؟' : 'Delete contract?',
          style: const TextStyle(color: AppTheme.darkColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: UrduAwareText(isUrdu ? 'نہیں' : 'No',
                style: const TextStyle(color: AppTheme.textSecondary)),
          ),
          TextButton(
            onPressed: () async {
              try {
                await contractService.deleteContract(
                  contract.id,
                  databaseService: dbService,
                );
              } catch (error) {
                if (!context.mounted) return;
                AppToast.error(
                  context,
                  isUrdu
                      ? 'ٹھیکہ حذف نہیں ہو سکا'
                      : 'Could not delete contract',
                  subtitle: error.toString(),
                );
                return;
              }
              String? syncError;
              try {
                await dbService.syncWithFirebase();
              } catch (error) {
                syncError = error.toString();
              }
              String? documentCleanupError;
              final documentService = ContractDocumentService();
              for (final document in contract.documents) {
                try {
                  await documentService.deleteDocument(document);
                } catch (error) {
                  documentCleanupError ??= error.toString();
                }
              }
              if (!context.mounted || !ctx.mounted) return;
              Navigator.pop(ctx);
              Navigator.pop(context);
              if (syncError != null) {
                AppToast.warning(
                  context,
                  isUrdu
                      ? 'ٹھیکہ آلہ سے حذف ہوا؛ کلاؤڈ سنک ناکام رہی'
                      : 'Deleted locally; cloud sync failed',
                  subtitle: syncError,
                );
              } else if (documentCleanupError == null) {
                AppToast.success(
                  context,
                  isUrdu ? 'ٹھیکہ حذف کر دیا گیا' : 'Contract deleted',
                );
              } else {
                AppToast.warning(
                  context,
                  isUrdu
                      ? 'ٹھیکہ حذف ہو گیا مگر کچھ تصاویر حذف نہیں ہو سکیں'
                      : 'Deleted, but some cloud images remain',
                  subtitle: documentCleanupError,
                );
              }
            },
            child: UrduAwareText(isUrdu ? 'ہاں' : 'Yes',
                style: const TextStyle(color: AppTheme.expenseColor)),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // DNA ہیڈر — 3 رنگ + موسم
  // ═══════════════════════════════════════════════════════════
  Widget _buildDNAHeader(
    ContractModel contract,
    Account? partyAccount,
    bool isUrdu,
    String? fontFamily,
    double? cashProfit,
  ) {
    final moneyPct = contract.totalAmount > 0
        ? (contract.totalPaid / contract.totalAmount).clamp(0.0, 1.0)
        : 0.0;
    final milestonePct = contract.milestones.isEmpty
        ? 0.0
        : contract.milestonesCompleted / contract.milestones.length;
    final timePct = _timeProgress(contract);
    final weather =
        _computeWeather(contract, timePct, milestonePct, cashProfit);
    final paymentLabel = contract.isIncoming
        ? (isUrdu ? 'وصول شدہ' : 'Received')
        : (isUrdu ? 'ادا شدہ' : 'Paid');
    final paymentColor =
        contract.isIncoming ? AppTheme.incomeColor : AppTheme.expenseColor;
    final paymentProgressText =
        !contract.isOpenAmount && contract.totalAmount > 0
            ? '${(moneyPct * 100).round()}%'
            : (isUrdu ? 'کھلا کام' : 'Open work');
    final milestoneProgressText =
        contract.milestones.isEmpty ? '-' : '${(milestonePct * 100).round()}%';
    final timeProgressText =
        contract.dueDate == null ? '-' : '${(timePct * 100).round()}%';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        children: [
          // ٹاپ قطار — پارٹی + موسم + اسٹیٹس
          Row(
            children: [
              Expanded(
                child: ProfileInfoWidget(
                  name: contract.partyName.isNotEmpty
                      ? contract.partyName
                      : (isUrdu ? 'کوئی پارٹی نہیں' : 'No party'),
                  phone: partyAccount?.phone ?? '',
                  profileImage: partyAccount?.profileImage,
                  category: partyAccount?.profession?.trim().isNotEmpty == true
                      ? partyAccount!.profession!.trim()
                      : partyAccount?.category ??
                          (contract.isIncoming
                              ? (isUrdu ? 'کلائنٹ' : 'Client')
                              : (isUrdu ? 'ٹھیکیدار' : 'Contractor')),
                  isCategoryInline: true,
                  textColor: Colors.white,
                  subtitleColor: Colors.white70,
                  categoryColor: Colors.white,
                  customSize: 38,
                  borderRadius: 10,
                ),
              ),
              const SizedBox(width: 6),
              _weatherBadge(weather, isUrdu, fontFamily),
            ],
          ),
          const SizedBox(height: 14),

          // DNA رِنگ + لیجنڈ
          Row(
            children: [
              SizedBox(
                width: 130,
                height: 130,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // بیرونی: رقم
                    _ringWidget(moneyPct, paymentColor, 130, 8),
                    // درمیانی: مراحل
                    _ringWidget(milestonePct, AppTheme.verifiedGold, 96, 7),
                    // اندرونی: وقت
                    _ringWidget(timePct, AppTheme.purpleColor, 62, 6),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: UrduAwareText(
                        contract.includesMaterial
                            ? (isUrdu ? 'سامان سمیت' : 'With material')
                            : (isUrdu ? 'صرف مزدوری' : 'Labour only'),
                        style: TextStyle(
                          fontSize: 10,
                          fontFamily: fontFamily,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _legendItem(
                      paymentColor,
                      paymentLabel,
                      paymentProgressText,
                      fontFamily,
                    ),
                    const SizedBox(height: 4),
                    _legendItem(
                      AppTheme.verifiedGold,
                      isUrdu ? 'مراحل' : 'Milestones',
                      milestoneProgressText,
                      fontFamily,
                    ),
                    const SizedBox(height: 4),
                    _legendItem(
                      AppTheme.purpleColor,
                      isUrdu ? 'وقت' : 'Time',
                      timeProgressText,
                      fontFamily,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ringWidget(
      double progress, Color color, double size, double strokeWidth) {
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        value: progress.clamp(0.0, 1.0),
        strokeWidth: strokeWidth,
        backgroundColor: Colors.white.withValues(alpha: 0.1),
        valueColor: AlwaysStoppedAnimation<Color>(color),
        strokeCap: StrokeCap.round,
      ),
    );
  }

  Widget _weatherBadge(String weather, bool isUrdu, String? fontFamily) {
    final Map<String, List<String>> map = {
      'sunny': ['☀️', isUrdu ? 'اچھا' : 'Good'],
      'cloudy': ['⛅', isUrdu ? 'سست' : 'Slow'],
      'rain': ['🌧️', isUrdu ? 'تاخیر' : 'Late'],
      'storm': ['⛈️', isUrdu ? 'خطرہ' : 'Risk'],
    };
    final entry = map[weather] ?? map['sunny']!;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(entry[0], style: const TextStyle(fontSize: 14)),
          UrduAwareText(
            entry[1],
            style: const TextStyle(
              fontSize: 8,
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ─── جگہ اور سامان ──────────────────────────────
  Widget _buildSiteInfoCard(
      ContractModel contract, bool isUrdu, String? fontFamily) {
    if (contract.siteAddress.trim().isEmpty) return const SizedBox.shrink();
    final style = TextStyle(
      fontFamily: fontFamily,
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      color: AppTheme.darkColor,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Icon(PhosphorIcons.mapPin(), size: 18, color: AppTheme.themeColor),
          const SizedBox(width: 8),
          Expanded(child: UrduAwareText(contract.siteAddress, style: style)),
        ],
      ),
    );
  }

  // ─── شرائط و ضوابط کارڈ ──────────────────────────────
  Widget _buildTermsCard(
      ContractModel contract, bool isUrdu, String? fontFamily) {
    if (contract.terms.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E7EB)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(PhosphorIcons.scroll(),
                    size: 18, color: AppTheme.themeColor),
                const SizedBox(width: 8),
                UrduAwareText(
                  isUrdu ? 'شرائط و ضوابط' : 'Terms & Conditions',
                  style: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            UrduAwareText(
              contract.terms,
              style: TextStyle(
                fontFamily: fontFamily,
                fontSize: 12.5,
                color: AppTheme.darkColor,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendItem(
      Color color, String label, String value, String? fontFamily) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6)
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: UrduAwareText(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                color: Colors.white70,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          UrduAwareText(
            value,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // پیشن گوئی کارڈ
  // ═══════════════════════════════════════════════════════════
  Widget _buildForecastCard(
      ContractModel contract, bool isUrdu, String? fontFamily) {
    if (contract.dueDate == null) return const SizedBox.shrink();

    final forecast = _computeForecast(contract);
    if (forecast == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: forecast['onTime'] as bool
              ? AppTheme.incomeColor.withValues(alpha: 0.3)
              : AppTheme.expenseColor.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: forecast['onTime'] as bool
                  ? AppTheme.incomeColor.withValues(alpha: 0.12)
                  : AppTheme.expenseColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              PhosphorIcons.target(),
              size: 20,
              color: forecast['onTime'] as bool
                  ? AppTheme.incomeColor
                  : AppTheme.expenseColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UrduAwareText(
                  isUrdu
                      ? 'اس رفتار سے — کب مکمل ہوگا؟'
                      : 'At this pace — when will it finish?',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontFamily: fontFamily,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                UrduAwareText(
                  isUrdu
                      ? '${forecast['days']} دن میں مکمل'
                      : 'Complete in ${forecast['days']} days',
                  style: TextStyle(
                    fontSize: 13,
                    fontFamily: fontFamily,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.darkColor,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: forecast['onTime'] as bool
                  ? AppTheme.incomeColor.withValues(alpha: 0.15)
                  : AppTheme.expenseColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: UrduAwareText(
              forecast['onTime'] as bool
                  ? (isUrdu ? 'وقت پر' : 'On time')
                  : (isUrdu ? 'تاخیر' : 'Late'),
              style: TextStyle(
                fontSize: 11,
                fontFamily: fontFamily,
                fontWeight: FontWeight.w800,
                color: forecast['onTime'] as bool
                    ? AppTheme.incomeColor
                    : AppTheme.expenseColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // رقم کا آبشار
  // ═══════════════════════════════════════════════════════════
  Widget _buildWaterfallCard(
    ContractModel contract,
    double expenses,
    double? cashProfit,
    bool isUrdu,
    String? fontFamily,
  ) {
    final total = contract.totalAmount;
    final paid = contract.totalPaid;
    final labor = contract.totalLaborPaid;
    final hasFinancialActivity = paid > 0 || labor > 0 || expenses > 0;
    final hasFixedTotal = !contract.isOpenAmount && total > 0;
    if (!hasFixedTotal && !hasFinancialActivity) {
      return const SizedBox.shrink();
    }

    final activityMax = [paid, labor, expenses]
        .reduce((first, second) => first > second ? first : second);
    final maxVal = hasFixedTotal ? total : activityMax;
    final paymentLabel = contract.isIncoming
        ? (isUrdu ? 'وصول شدہ' : 'Received')
        : (isUrdu ? 'ادا شدہ' : 'Paid');
    final balanceLabel = contract.isIncoming
        ? (isUrdu ? 'باقی وصولی' : 'To receive')
        : (isUrdu ? 'باقی ادائیگی' : 'To pay');
    final paymentColor =
        contract.isIncoming ? AppTheme.incomeColor : AppTheme.expenseColor;

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('money_flow_toggle'),
              onTap: () => setState(
                () => _isMoneyFlowExpanded = !_isMoneyFlowExpanded,
              ),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppTheme.themeColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        PhosphorIcons.wallet(),
                        size: 14,
                        color: AppTheme.themeColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: UrduAwareText(
                        isUrdu
                            ? 'رقم کا بہاؤ اور کام کے مراحل'
                            : 'Money Flow & Milestones',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontFamily: fontFamily,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.darkColor,
                        ),
                      ),
                    ),
                    Icon(
                      _isMoneyFlowExpanded
                          ? PhosphorIcons.caretUp()
                          : PhosphorIcons.caretDown(),
                      size: 18,
                      color: AppTheme.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _isMoneyFlowExpanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),
                      if (hasFixedTotal) ...[
                        _wfRow(
                          label: isUrdu ? 'کل ٹھیکہ' : 'Contract total',
                          value: total,
                          maxVal: maxVal,
                          color: AppTheme.slateColor,
                          fontFamily: fontFamily,
                        ),
                        const SizedBox(height: 8),
                      ],
                      _wfRow(
                        label: paymentLabel,
                        value: paid,
                        maxVal: maxVal,
                        color: paymentColor,
                        fontFamily: fontFamily,
                      ),
                      const SizedBox(height: 8),
                      if (hasFixedTotal) ...[
                        _wfRow(
                          label: balanceLabel,
                          value: contract.remainingBalance,
                          maxVal: maxVal,
                          color: AppTheme.verifiedGold,
                          fontFamily: fontFamily,
                        ),
                        const SizedBox(height: 8),
                      ],
                      _wfRow(
                        label: isUrdu ? 'مزدوری' : 'Labor',
                        value: labor,
                        maxVal: maxVal,
                        color: AppTheme.purpleColor,
                        fontFamily: fontFamily,
                      ),
                      const SizedBox(height: 8),
                      _wfRow(
                        label: isUrdu ? 'خرچ' : 'Expenses',
                        value: expenses,
                        maxVal: maxVal,
                        color: AppTheme.expenseColor,
                        fontFamily: fontFamily,
                      ),
                      if (cashProfit != null) ...[
                        const SizedBox(height: 8),
                        Divider(
                          height: 1,
                          color: AppTheme.themeColor.withValues(alpha: 0.2),
                        ),
                        const SizedBox(height: 8),
                        _wfRow(
                          label: isUrdu ? 'اب تک کا منافع' : 'Profit so far',
                          value: cashProfit,
                          maxVal: maxVal,
                          color: cashProfit >= 0
                              ? AppTheme.incomeColor
                              : AppTheme.expenseColor,
                          fontFamily: fontFamily,
                          isBold: true,
                        ),
                      ],
                      if (contract.milestones.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Divider(
                          height: 1,
                          color: AppTheme.themeColor.withValues(alpha: 0.15),
                        ),
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: () => _showMilestonesSheet(
                            context,
                            contract,
                            Provider.of<ContractService>(context,
                                listen: false),
                            isUrdu,
                            fontFamily,
                          ),
                          child: Row(
                            children: [
                              Icon(PhosphorIcons.flag(PhosphorIconsStyle.bold),
                                  size: 14, color: AppTheme.themeColor),
                              const SizedBox(width: 6),
                              Expanded(
                                child: UrduAwareText(
                                  isUrdu ? 'کام کے مراحل' : 'Work Milestones',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontFamily: fontFamily,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.darkColor,
                                  ),
                                ),
                              ),
                              UrduAwareText(
                                '${contract.milestonesCompleted}/${contract.milestones.length}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontFamily: fontFamily,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.themeColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...contract.milestones.map((m) {
                          final isDone = m.isCompleted;
                          return GestureDetector(
                            onTap: () => _showMilestonesSheet(
                              context,
                              contract,
                              Provider.of<ContractService>(context,
                                  listen: false),
                              isUrdu,
                              fontFamily,
                            ),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: isDone
                                    ? AppTheme.incomeColor
                                        .withValues(alpha: 0.06)
                                    : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isDone
                                      ? AppTheme.incomeColor
                                          .withValues(alpha: 0.25)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isDone
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    size: 16,
                                    color: isDone
                                        ? AppTheme.incomeColor
                                        : AppTheme.textSecondary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        UrduAwareText(
                                          m.title,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontFamily: fontFamily,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.darkColor,
                                            decoration: isDone
                                                ? TextDecoration.lineThrough
                                                : null,
                                          ),
                                        ),
                                        if (m.dueDate != null)
                                          UrduAwareText(
                                            Formatters.formatDate(m.dueDate!),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontFamily: fontFamily,
                                              color: m.isOverdue
                                                  ? AppTheme.expenseColor
                                                  : AppTheme.textSecondary,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (m.amount > 0)
                                    UrduAwareText(
                                      Formatters.formatAmountWithCurrency(
                                          m.amount),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontFamily: fontFamily,
                                        fontWeight: FontWeight.w800,
                                        color: isDone
                                            ? AppTheme.incomeColor
                                            : AppTheme.darkColor,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _wfRow({
    required String label,
    required double value,
    required double maxVal,
    required Color color,
    required String? fontFamily,
    bool showAmount = true,
    bool isBold = false,
  }) {
    final pct = maxVal > 0 ? (value.abs() / maxVal).clamp(0.0, 1.0) : 0.0;
    return Row(
      children: [
        SizedBox(
          width: 70,
          child: UrduAwareText(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontFamily: fontFamily,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 20,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 78,
          child: UrduAwareText(
            showAmount ? Formatters.formatCompact(value) : '',
            textAlign: TextAlign.left,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: isBold ? color : AppTheme.darkColor,
            ),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // فوری کام
  // ═══════════════════════════════════════════════════════════
  Widget _buildQuickActions(
      ContractModel contract, bool isUrdu, String? fontFamily) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: _quickActionBtn(
              icon: PhosphorIcons.wallet(),
              label: isUrdu ? 'قسط' : 'Payment',
              color: AppTheme.incomeColor,
              onTap: () => _showAddPaymentDialog(context, contract, isUrdu),
            ),
          ),
          if (contract.isIncoming) ...[
            const SizedBox(width: 8),
            Expanded(
              child: _quickActionBtn(
                icon: PhosphorIcons.users(),
                label: isUrdu ? 'مزدوری' : 'Labor',
                color: AppTheme.purpleColor,
                onTap: () => _openLaborTransactionScreen(contract),
              ),
            ),
          ],
          const SizedBox(width: 8),
          Expanded(
            child: _quickActionBtn(
              icon: PhosphorIcons.receipt(),
              label: isUrdu ? 'خرچ' : 'Expense',
              color: AppTheme.expenseColor,
              onTap: () => _openContractExpenseScreen(contract),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _quickActionBtn(
              icon: PhosphorIcons.scroll(),
              label: isUrdu ? 'شرائط' : 'Terms',
              color: AppTheme.themeColor,
              onTap: () {
                _showTermsDialog(
                  context,
                  contract.terms.trim().isNotEmpty
                      ? contract.terms
                      : (isUrdu
                          ? 'کوئی شرائط موجود نہیں'
                          : 'No terms available.'),
                  isUrdu,
                  fontFamily,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickActionBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE5E7EB)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(height: 5),
              UrduAwareText(
                label,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.darkColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // ٹیب بار
  // ═══════════════════════════════════════════════════════════
  Widget _buildTabBar(ContractModel contract, bool isUrdu, String? fontFamily,
      int expensesCount) {
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _tabButton(
              label: isUrdu ? 'قسطیں' : 'Payments',
              count: contract.payments.length,
              index: 0,
              icon: PhosphorIcons.arrowDownLeft(),
              color: AppTheme.slateColor,
              fontFamily: fontFamily,
            ),
          ),
          if (contract.isIncoming) ...[
            const SizedBox(width: 4),
            Expanded(
              child: _tabButton(
                label: isUrdu ? 'مزدوری' : 'Labor',
                count: contract.laborPayments.length,
                index: 1,
                icon: PhosphorIcons.users(),
                color: AppTheme.purpleColor,
                fontFamily: fontFamily,
              ),
            ),
          ],
          const SizedBox(width: 4),
          Expanded(
            child: _tabButton(
              label: isUrdu ? 'خرچ' : 'Expenses',
              count: expensesCount,
              index: 2,
              icon: PhosphorIcons.receipt(),
              color: AppTheme.expenseColor,
              fontFamily: fontFamily,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabButton({
    required String label,
    required int count,
    required int index,
    required IconData icon,
    required Color color,
    required String? fontFamily,
  }) {
    final isActive = _currentTab == index;
    return GestureDetector(
      onTap: () => setState(() => _currentTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: isActive ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 12,
                color: isActive ? Colors.white : AppTheme.textSecondary),
            const SizedBox(width: 4),
            Flexible(
              child: UrduAwareText(
                label,
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: isActive ? Colors.white : AppTheme.darkColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isActive
                    ? Colors.white.withValues(alpha: 0.3)
                    : color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: UrduAwareText(
                '$count',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: isActive ? Colors.white : color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // موجودہ ٹیب کا مواد
  // ═══════════════════════════════════════════════════════════
  Widget _buildCurrentTabContent(
    ContractModel contract,
    List<Transaction> expenses,
    bool isUrdu,
    String? fontFamily,
  ) {
    if (_currentTab == 0) {
      return _buildClientPaymentsList(contract, isUrdu, fontFamily);
    } else if (_currentTab == 1 && contract.isIncoming) {
      return _buildLaborPaymentsList(contract, isUrdu, fontFamily);
    } else {
      return _buildContractExpensesList(contract, expenses, isUrdu, fontFamily);
    }
  }

  // ═══════════════════════════════════════════════════════════
  // حساب کتاب
  // ═══════════════════════════════════════════════════════════
  double _timeProgress(ContractModel contract) {
    if (contract.dueDate == null) return 0;
    final start = contract.startDate;
    final end = contract.dueDate!;
    final total = end.difference(start).inMilliseconds;
    if (total <= 0) return 1.0;
    final elapsed = DateTime.now().difference(start).inMilliseconds;
    return (elapsed / total).clamp(0.0, 1.0);
  }

  String _computeWeather(
    ContractModel contract,
    double timePct,
    double milestonePct,
    double? cashProfit,
  ) {
    if (contract.status == 'completed') return 'sunny';
    if (contract.isIncoming &&
        contract.isOverdue &&
        cashProfit != null &&
        cashProfit < 0) {
      return 'storm';
    }
    if (contract.isOverdue || (timePct > 0.9 && milestonePct < 0.5))
      return 'rain';
    if (timePct > 0.7 && milestonePct < 0.3) return 'cloudy';
    return 'sunny';
  }

  Map<String, dynamic>? _computeForecast(ContractModel contract) {
    if (contract.dueDate == null) return null;
    if (contract.milestones.isEmpty) return null;

    final start = contract.startDate;
    final elapsed = DateTime.now().difference(start).inDays;
    if (elapsed <= 0 || contract.milestonesCompleted == 0) {
      // ڈیٹا کافی نہیں
      return null;
    }

    final rate = contract.milestonesCompleted / elapsed;
    final remaining = contract.milestones.length - contract.milestonesCompleted;
    if (rate <= 0) return null;

    final remainingDays = (remaining / rate).round();
    final predictedCompletion =
        DateTime.now().add(Duration(days: remainingDays));
    final onTime = !predictedCompletion.isAfter(contract.dueDate!);

    return {
      'days': remainingDays,
      'onTime': onTime,
    };
  }

  // ═══════════════════════════════════════════════════════════
  // موجودہ لسٹ بلڈرز — برقرار
  // ═══════════════════════════════════════════════════════════
  Future<void> _openContractExpenseScreen(ContractModel contract,
      {Transaction? transactionToEdit}) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => AddProjectTransactionScreen(
          contract: contract,
          transactionToEdit: transactionToEdit,
        ),
      ),
    );
  }

  Future<void> _openLaborTransactionScreen(ContractModel contract) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => AddTransactionScreen(
          mode: AddTransactionMode.workerWagePayment,
          initialContractId: contract.id,
        ),
      ),
    );
  }

  Widget _buildContractExpensesList(
    ContractModel contract,
    List<Transaction> expenses,
    bool isUrdu,
    String? fontFamily,
  ) {
    if (expenses.isEmpty) {
      return _emptyState(
        icon: PhosphorIcons.receipt(),
        text: isUrdu
            ? 'ابھی تک کوئی خرچ درج نہیں کیا گیا'
            : 'No expenses recorded yet',
        fontFamily: fontFamily,
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 4),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: expenses.length,
        itemBuilder: (context, index) {
          final expense = expenses[index];
          final category = expense.category.startsWith('EXP:')
              ? expense.category.substring(4)
              : expense.category;
          final description = expense.description;

          final primaryTitle = description.isNotEmpty ? description : category;
          final secondaryInfo =
              description.isNotEmpty && category.isNotEmpty ? category : '';

          return Column(
            children: [
              Material(
                color: Colors.transparent,
                child: ListTile(
                  dense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  minVerticalPadding: 0,
                  onLongPress: () => _showExpenseOptions(
                      context, contract, expense, isUrdu, fontFamily),
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppTheme.expenseColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(PhosphorIcons.receipt(),
                        size: 18, color: AppTheme.expenseColor),
                  ),
                  title: UrduAwareText(
                    primaryTitle,
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: AppTheme.darkColor,
                    ),
                  ),
                  subtitle: secondaryInfo.isNotEmpty
                      ? UrduAwareText(
                          secondaryInfo,
                          style: TextStyle(
                            color: AppTheme.purpleColor,
                            fontSize: 11,
                            fontFamily: fontFamily,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : null,
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      UrduAwareText(
                        Formatters.formatAmountWithCurrency(expense.amount),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                          color: AppTheme.expenseColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      UrduAwareText(
                        Formatters.formatDate(expense.date),
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (index != expenses.length - 1)
                const Divider(
                    height: 1, indent: 12, endIndent: 12, thickness: 0.5),
            ],
          );
        },
      ),
    );
  }

  void _showExpenseOptions(
    BuildContext context,
    ContractModel contract,
    Transaction expense,
    bool isUrdu,
    String? fontFamily,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.lightColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Icon(PhosphorIcons.pencilSimple(),
                    color: AppTheme.themeColor),
                title: UrduAwareText(
                  isUrdu ? 'ترمیم کریں' : 'Edit',
                  style: TextStyle(
                      fontFamily: fontFamily, fontWeight: FontWeight.bold),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openContractExpenseScreen(contract,
                      transactionToEdit: expense);
                },
              ),
              ListTile(
                leading:
                    Icon(PhosphorIcons.trash(), color: AppTheme.expenseColor),
                title: UrduAwareText(
                  isUrdu ? 'حذف کریں' : 'Delete',
                  style: TextStyle(
                      fontFamily: fontFamily,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.expenseColor),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _confirmDeleteContractExpense(expense, isUrdu);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPaymentOptions(
    BuildContext context,
    ContractModel contract,
    ContractPayment p,
    bool isUrdu,
    String? fontFamily,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.lightColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Icon(PhosphorIcons.pencilSimple(),
                    color: AppTheme.themeColor),
                title: UrduAwareText(
                  isUrdu ? 'ترمیم کریں' : 'Edit',
                  style: TextStyle(
                      fontFamily: fontFamily, fontWeight: FontWeight.bold),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showAddPaymentDialog(context, contract, isUrdu,
                      paymentToEdit: p);
                },
              ),
              ListTile(
                leading:
                    Icon(PhosphorIcons.trash(), color: AppTheme.expenseColor),
                title: UrduAwareText(
                  isUrdu ? 'حذف کریں' : 'Delete',
                  style: TextStyle(
                      fontFamily: fontFamily,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.expenseColor),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _confirmDeleteClientPayment(context, contract, p, isUrdu);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteContractExpense(
      Transaction expense, bool isUrdu) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: UrduAwareText(isUrdu ? 'خرچ حذف کریں؟' : 'Delete expense?'),
        content: UrduAwareText(
          isUrdu
              ? 'یہ خرچ اور اس کی رقم ٹھیکے کے حساب سے ہٹا دی جائے گی۔'
              : 'This expense will be removed from the contract totals.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: UrduAwareText(isUrdu ? 'حذف کریں' : 'Delete',
                style: const TextStyle(color: AppTheme.expenseColor)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final database = Provider.of<DatabaseService>(context, listen: false);
      final supplierCredit =
          database.getTransaction('${expense.id}_supplier_credit');
      if (supplierCredit != null) {
        await database.deleteTransaction(supplierCredit.id);
      }
      await database.deleteTransaction(expense.id);
      if (!mounted) return;
      AppToast.success(
          context, isUrdu ? 'خرچ حذف کر دیا گیا' : 'Expense deleted');
    } catch (error) {
      if (!mounted) return;
      AppToast.error(
        context,
        isUrdu ? 'خرچ حذف نہیں ہو سکا' : 'Could not delete expense',
        subtitle: error.toString(),
      );
    }
  }

  Widget _buildClientPaymentsList(
      ContractModel contract, bool isUrdu, String? fontFamily) {
    if (contract.payments.isEmpty) {
      return _emptyState(
        icon: PhosphorIcons.receipt(),
        text: contract.isIncoming
            ? (isUrdu
                ? 'ابھی تک کوئی وصولی درج نہیں کی گئی'
                : 'No receipts recorded yet')
            : (isUrdu
                ? 'ابھی تک کوئی ادائیگی درج نہیں کی گئی'
                : 'No payments recorded yet'),
        fontFamily: fontFamily,
      );
    }

    final payments = [...contract.payments]
      ..sort((a, b) => b.date.compareTo(a.date));
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 4),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: payments.length,
        itemBuilder: (context, i) {
          final p = payments[i];
          return _buildClientPaymentItem(
            context,
            contract,
            p,
            isUrdu,
            fontFamily,
            isLast: i == payments.length - 1,
          );
        },
      ),
    );
  }

  Widget _buildClientPaymentItem(
    BuildContext context,
    ContractModel contract,
    ContractPayment p,
    bool isUrdu,
    String? fontFamily, {
    bool isLast = false,
  }) {
    final hasCustomNote = p.note.isNotEmpty && p.note != 'Contract Installment';
    final primaryTitle = hasCustomNote
        ? p.note
        : (contract.isIncoming
            ? (isUrdu ? 'وصولی' : 'Receipt')
            : (isUrdu ? 'ادائیگی' : 'Payment'));

    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: ListTile(
            dense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            minVerticalPadding: 0,
            onLongPress: () =>
                _showPaymentOptions(context, contract, p, isUrdu, fontFamily),
            leading: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: (contract.isIncoming
                        ? AppTheme.incomeColor
                        : AppTheme.themeColor)
                    .withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                contract.isIncoming
                    ? PhosphorIcons.arrowDownLeft()
                    : PhosphorIcons.arrowUpRight(),
                size: 18,
                color: contract.isIncoming
                    ? AppTheme.incomeColor
                    : AppTheme.themeColor,
              ),
            ),
            title: UrduAwareText(
              primaryTitle,
              style: TextStyle(
                fontFamily: fontFamily,
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: AppTheme.darkColor,
              ),
            ),
            subtitle: contract.partyName.isNotEmpty
                ? UrduAwareText(
                    contract.partyName,
                    style: TextStyle(
                      color: AppTheme.themeColor,
                      fontSize: 11,
                      fontFamily: fontFamily,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : null,
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                UrduAwareText(
                  Formatters.formatAmountWithCurrency(p.amount),
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                    color: contract.isIncoming
                        ? AppTheme.incomeColor
                        : AppTheme.darkColor,
                  ),
                ),
                const SizedBox(height: 2),
                UrduAwareText(
                  Formatters.formatDate(p.date),
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!isLast)
          const Divider(height: 1, indent: 12, endIndent: 12, thickness: 0.5),
      ],
    );
  }

  void _confirmDeleteClientPayment(
    BuildContext context,
    ContractModel contract,
    ContractPayment payment,
    bool isUrdu,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: UrduAwareText(isUrdu ? 'قسط حذف کریں؟' : 'Delete installment?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: UrduAwareText(isUrdu ? 'نہیں' : 'Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final contractService =
                  Provider.of<ContractService>(context, listen: false);
              final databaseService =
                  Provider.of<DatabaseService>(context, listen: false);
              try {
                await contractService.deleteClientPayment(
                  contractId: contract.id,
                  paymentId: payment.id,
                  databaseService: databaseService,
                );
              } catch (error) {
                if (!context.mounted) return;
                AppToast.error(
                  context,
                  isUrdu
                      ? 'قسط حذف نہیں ہو سکی'
                      : 'Could not delete installment',
                  subtitle: error.toString(),
                );
                return;
              }
              if (!dialogContext.mounted || !context.mounted) return;
              Navigator.pop(dialogContext);
              AppToast.success(context,
                  isUrdu ? 'قسط حذف کر دی گئی' : 'Installment deleted');
            },
            child: UrduAwareText(isUrdu ? 'ہاں' : 'Delete',
                style: const TextStyle(color: AppTheme.expenseColor)),
          ),
        ],
      ),
    );
  }

  Widget _buildLaborPaymentsList(
      ContractModel contract, bool isUrdu, String? fontFamily) {
    if (contract.laborPayments.isEmpty) {
      return _emptyState(
        icon: PhosphorIcons.users(),
        text: isUrdu
            ? 'مزدوروں کو ابھی تک کوئی ادائیگی نہیں کی گئی'
            : 'No labor wages paid yet',
        fontFamily: fontFamily,
      );
    }

    final payments = [...contract.laborPayments]
      ..sort((a, b) => b.date.compareTo(a.date));
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 4),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: payments.length,
        itemBuilder: (context, i) {
          final p = payments[i];
          return _buildLaborPaymentItem(
            context,
            contract,
            p,
            isUrdu,
            fontFamily,
            isLast: i == payments.length - 1,
          );
        },
      ),
    );
  }

  Widget _buildLaborPaymentItem(
    BuildContext context,
    ContractModel contract,
    ContractLaborPayment p,
    bool isUrdu,
    String? fontFamily, {
    bool isLast = false,
  }) {
    final dbService = Provider.of<DatabaseService>(context, listen: false);
    final workerAccount =
        p.workerId != null ? dbService.getAccount(p.workerId!) : null;

    return Column(
      children: [
        ListTile(
          onLongPress: () => _showLaborPaymentActions(contract, p, isUrdu),
          dense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          minVerticalPadding: 0,
          leading: SizedBox(
            width: 36,
            height: 36,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: ProfileInfoWidget(
                name: p.workerName,
                phone: workerAccount?.phone ?? '',
                profileImage: workerAccount?.profileImage,
                category: workerAccount?.profession?.trim().isNotEmpty == true
                    ? workerAccount!.profession!.trim()
                    : workerAccount?.category,
                isCategoryInline: true,
                categoryColor: Colors.white,
                customSize: 36,
                borderRadius: 8,
                showText: false,
              ),
            ),
          ),
          title: UrduAwareText(
            p.workerName,
            style: TextStyle(
              fontFamily: fontFamily,
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: AppTheme.darkColor,
            ),
          ),
          subtitle: p.note.isNotEmpty
              ? UrduAwareText(
                  p.note,
                  style: TextStyle(
                    color: AppTheme.purpleColor,
                    fontSize: 11,
                    fontFamily: fontFamily,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : null,
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              UrduAwareText(
                Formatters.formatAmountWithCurrency(p.amount),
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 13.5,
                  color: AppTheme.expenseColor,
                ),
              ),
              const SizedBox(height: 2),
              UrduAwareText(
                Formatters.formatDate(p.date),
                style: const TextStyle(
                  fontSize: 10.5,
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        if (!isLast)
          const Divider(height: 1, indent: 12, endIndent: 12, thickness: 0.5),
      ],
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String text,
    String? fontFamily,
  }) {
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppTheme.themeColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(icon, size: 28, color: AppTheme.themeColor),
          ),
          const SizedBox(height: 12),
          UrduAwareText(
            text,
            style: TextStyle(
              fontFamily: fontFamily,
              fontSize: 13,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
