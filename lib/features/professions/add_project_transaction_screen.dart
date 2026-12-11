// lib/features/professions/add_project_transaction_screen.dart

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
import 'package:account_app/core/models/transaction_model.dart' as model;
import 'package:account_app/core/models/transaction_item_model.dart' as model;
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/models/contract_model.dart';
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/utils/account_balance_utils.dart';
import 'package:account_app/core/config/professions_config.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/image_selector_field.dart';
import 'package:account_app/core/widgets/app_button.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/features/quick_bill/widgets/customer_picker_sheet.dart';
import 'package:account_app/core/widgets/party_card.dart';

const String _contractExpenseCategoryParentId = 'contract_expenses';
const String _defaultPartyAccountId = 'default_account';

class AddProjectTransactionScreen extends StatefulWidget {
  final Profession? profession;
  final ContractModel? contract;
  final model.Transaction? transactionToEdit;
  final String? initialCategory;
  final String? initialType;
  final bool itemsOnlyInline;
  final VoidCallback? onInlineSaved;

  const AddProjectTransactionScreen({
    super.key,
    this.profession,
    this.contract,
    this.transactionToEdit,
    this.initialCategory,
    this.initialType,
    this.itemsOnlyInline = false,
    this.onInlineSaved,
  }) : assert(profession != null || contract != null);

  @override
  State<AddProjectTransactionScreen> createState() =>
      _AddProjectTransactionScreenState();
}

class _ItemEntry {
  final String id = DateTime.now().microsecondsSinceEpoch.toString();
  final TextEditingController descriptionController = TextEditingController();
  final TextEditingController quantityController =
      TextEditingController(text: '');
  final TextEditingController subQuantityController =
      TextEditingController(text: '');
  final TextEditingController rateController = TextEditingController();
  final TextEditingController totalController = TextEditingController();
  final FocusNode descriptionFocusNode = FocusNode();
  String? unit = 'عدد';

  void dispose() {
    descriptionController.dispose();
    quantityController.dispose();
    subQuantityController.dispose();
    rateController.dispose();
    totalController.dispose();
    descriptionFocusNode.dispose();
  }
}

class _AddProjectTransactionScreenState
    extends State<AddProjectTransactionScreen> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _referenceNumberController =
      TextEditingController();
  final TextEditingController _dateInputController = TextEditingController();
  final List<_ItemEntry> _itemEntries = [];
  String? _selectedCategory;
  String? _selectedType;
  DateTime _selectedDate = DateTime.now();
  List<String> _allItemNames = [];
  bool _isLoading = false;
  String? _activeActionType;
  List<File> _billImages = [];
  String _selectedPartyAccountId = _defaultPartyAccountId;

  Account? _selectedSupplier;
  bool _didResolveSupplier = false;

  // ✨ نیا: عام یونٹس
  static const List<String> _commonUnits = [
    'عدد',
    'کلو',
    'گرام',
    'لیٹر',
    'گز',
    'فٹ',
    'اسکوائر فٹ',
    'رننگ فٹ',
    'میٹر',
    'من',
    'درجن',
    'بوری',
    'ٹن',
    'سیٹ',
    'پیکٹ',
    'جوڑی',
    'طن',
  ];

  @override
  void initState() {
    super.initState();

    if (widget.transactionToEdit != null) {
      final t = widget.transactionToEdit!;
      _selectedPartyAccountId = t.accountId;
      _amountController.text = t.amount.toStringAsFixed(0);
      _selectedDate = t.date;

      // نوٹ: زمرہ سے قسم (آمدنی/خرچ) کا تعین کریں
      if (t.category.startsWith('INC:')) {
        _selectedType = 'income';
        _selectedCategory = t.category.substring(4);
      } else if (t.category.startsWith('EXP:')) {
        _selectedType = 'expense';
        _selectedCategory = t.category.substring(4);
      } else if (t.category == 'income') {
        _selectedType = 'income';
        _selectedCategory = null;
      } else if (t.category == 'expense') {
        _selectedType = 'expense';
        _selectedCategory = null;
      } else if (t.category != 'دیگر') {
        _selectedCategory = t.category;
        _selectedType = null;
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
          entry.rateController.text = item.rate.toStringAsFixed(0);
          entry.totalController.text = item.total.toStringAsFixed(0);
          entry.unit = item.unit ?? 'عدد';
          _itemEntries.add(entry);
          _setupEntryListeners(entry);
        }
      } else {
        final entry = _ItemEntry();
        entry.descriptionController.text = t.description;
        entry.quantityController.text = t.quantity.toString();
        entry.rateController.text = t.amount.toStringAsFixed(0);
        entry.totalController.text = t.amount.toStringAsFixed(0);
        entry.unit = 'عدد';
        _itemEntries.add(entry);
        _setupEntryListeners(entry);
      }
    } else {
      _selectedCategory = widget.initialCategory;
      _selectedType = widget.initialType;
      _addNewItem();
    }

    _dateInputController.text = DateFormat('dd/MM/yy').format(_selectedDate);
    _setupDateListener();
    _loadItemNames();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didResolveSupplier) return;
    _didResolveSupplier = true;
    final transaction = widget.transactionToEdit;
    if (transaction == null) return;
    final database = Provider.of<DatabaseService>(context, listen: false);
    final supplierTransaction =
        database.getTransaction('${transaction.id}_supplier_credit');
    if (supplierTransaction != null) {
      _selectedSupplier = database.getAccount(supplierTransaction.accountId);
    }
  }

  void _setupDateListener() {
    _dateInputController.addListener(() {
      String text = _dateInputController.text;
      if (text.length == 2 && !text.contains('/')) {
        _dateInputController.text = '$text/';
        _dateInputController.selection = TextSelection.fromPosition(
            TextPosition(offset: _dateInputController.text.length));
      } else if (text.length == 5 && text.split('/').length == 2) {
        _dateInputController.text = '$text/';
        _dateInputController.selection = TextSelection.fromPosition(
            TextPosition(offset: _dateInputController.text.length));
      }
      if (text.length == 8) {
        try {
          List<String> parts = text.split('/');
          int day = int.parse(parts[0]);
          int month = int.parse(parts[1]);
          int yearPart = int.parse(parts[2]);
          int fullYear = yearPart < 50 ? 2000 + yearPart : 1900 + yearPart;
          DateTime newDate = DateTime(fullYear, month, day);
          if (newDate.day == day && newDate.month == month) {
            _selectedDate = newDate;
          }
        } catch (_) {}
      }
    });
  }

  void _addNewItem() {
    final entry = _ItemEntry();
    setState(() => _itemEntries.add(entry));
    _setupEntryListeners(entry);
  }

  void _removeItem(int index) {
    if (_itemEntries.length > 1) {
      final entry = _itemEntries[index];
      entry.dispose();
      setState(() => _itemEntries.removeAt(index));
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
    entry.rateController.addListener(calculateFromRate);
    entry.descriptionController.addListener(() => setState(() {}));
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
        setState(() => _amountController.text = formattedGrandTotal);
      }
    } finally {
      _isSyncingGrandTotal = false;
    }
  }

  void _loadItemNames() {
    final databaseService =
        Provider.of<DatabaseService>(context, listen: false);
    Set<String> names = {};
    for (var tx in databaseService.getAllTransactions()) {
      if (tx.items.isNotEmpty) {
        for (var it in tx.items) {
          if (it.description.isNotEmpty) {
            names.add(it.description);
          }
        }
      } else if (tx.description.isNotEmpty && tx.description != 'دیگر') {
        names.add(tx.description);
      }
    }
    setState(() => _allItemNames = names.toList());
  }

  // ═══════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';
    final fontWeight = isUrdu ? FontWeight.bold : FontWeight.normal;

    if (widget.itemsOnlyInline) {
      return _buildItemsOnlyInline(isUrdu, fontFamily, fontWeight);
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: ScreenAppBar(
        title: widget.contract != null
            ? (isUrdu ? 'ٹھیکہ خرچ' : 'Contract Expense')
            : (isUrdu ? 'پروجیکٹ لین دین' : 'Project Transaction'),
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
          child: Row(
            children: [
              if (widget.contract == null) ...[
                Expanded(
                  child: AppButton(
                    text: isUrdu ? 'آمدن' : 'Income',
                    isLoading: _isLoading && _activeActionType == 'income',
                    loadingText: (_isLoading && _activeActionType == 'income')
                        ? (isUrdu ? 'محفوظ ہو رہا ہے...' : 'Saving...')
                        : null,
                    icon: PhosphorIcons.arrowDownLeft(PhosphorIconsStyle.bold),
                    color: AppTheme.incomeColor,
                    size: AppButtonSize.large,
                    onPressed:
                        _isLoading ? null : () => _saveTransaction('income'),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: AppButton(
                  text: widget.contract != null
                      ? (isUrdu ? 'خرچ محفوظ کریں' : 'Save Expense')
                      : (isUrdu ? 'خرچ' : 'Expense'),
                  isLoading: _isLoading && _activeActionType == 'expense',
                  loadingText: (_isLoading && _activeActionType == 'expense')
                      ? (isUrdu ? 'محفوظ ہو رہا ہے...' : 'Saving...')
                      : null,
                  icon: PhosphorIcons.arrowUpRight(PhosphorIconsStyle.bold),
                  color: AppTheme.expenseColor,
                  size: AppButtonSize.large,
                  onPressed:
                      _isLoading ? null : () => _saveTransaction('expense'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
        child: Column(
          children: [
            // 1. Basic Info
            _buildSectionCard(
              children: [
                _buildSectionHeader(
                    isUrdu ? 'بنیادی معلومات' : 'Basic Information',
                    fontFamily,
                    isUrdu,
                    topPadding: 0),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _buildTextField(
                        controller: _referenceNumberController,
                        label: isUrdu ? 'بل نمبر' : 'Bill Number',
                        isNumber: true,
                        icon: PhosphorIcons.hash(),
                        fontFamily: '',
                        fontWeight: fontWeight,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                        child: _buildEditableDateSelector(
                            isUrdu, fontFamily, fontWeight)),
                  ],
                ),
                const SizedBox(height: 6),
                if (widget.contract == null) ...[
                  _buildPartySelectionArea(isUrdu, fontFamily),
                  const SizedBox(height: 8),
                ],
                _buildCategorySelector(isUrdu, fontFamily, fontWeight),
              ],
            ),
            const SizedBox(height: 4),

            _buildItemsTotalCard(isUrdu, fontFamily, fontWeight),
            const SizedBox(height: 4),

            // 3. Attachments
            _buildSectionCard(
              children: [
                _buildSectionHeader(
                    isUrdu ? 'منسلکات' : 'Attachments', fontFamily, isUrdu,
                    topPadding: 0),
                ImageSelectorField(
                  selectedFiles: _billImages,
                  onFilesChanged: (newList) =>
                      setState(() => _billImages = newList),
                  maxTotal: 5, // ✨ 1 → 5
                  isVertical: true,
                  isFullWidth: true,
                  aspectRatio: 1.8,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemsOnlyInline(
    bool isUrdu,
    String fontFamily,
    FontWeight fontWeight,
  ) {
    final type = widget.initialType ?? 'expense';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildItemsTotalCard(isUrdu, fontFamily, fontWeight),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Row(
            children: [
              TextButton(
                onPressed: _isLoading ? null : widget.onInlineSaved,
                child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  text: type == 'income'
                      ? (isUrdu ? 'آمدن محفوظ کریں' : 'Save income')
                      : (isUrdu ? 'خرچ محفوظ کریں' : 'Save expense'),
                  isLoading: _isLoading,
                  loadingText: isUrdu ? 'محفوظ ہو رہا ہے...' : 'Saving...',
                  icon: type == 'income'
                      ? PhosphorIcons.arrowDownLeft(PhosphorIconsStyle.bold)
                      : PhosphorIcons.arrowUpRight(PhosphorIconsStyle.bold),
                  color: type == 'income'
                      ? AppTheme.incomeColor
                      : AppTheme.expenseColor,
                  size: AppButtonSize.large,
                  onPressed: _isLoading ? null : () => _saveTransaction(type),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSupplierSelector(bool isUrdu, String fontFamily) {
    final database = Provider.of<DatabaseService>(context, listen: false);
    final suppliers = database.accounts
        .where((account) =>
            AccountBalanceUtils.isSupplierCategory(account.category))
        .toList()
      ..sort((first, second) =>
          first.name.toLowerCase().compareTo(second.name.toLowerCase()));
    if (_selectedSupplier != null &&
        suppliers.every((account) => account.id != _selectedSupplier!.id)) {
      suppliers.add(_selectedSupplier!);
    }
    return DropdownButtonFormField<String>(
      value: suppliers.any((account) => account.id == _selectedSupplier?.id)
          ? _selectedSupplier!.id
          : null,
      decoration: InputDecoration(
        labelText: isUrdu ? 'سپلائر منتخب کریں *' : 'Select supplier *',
        prefixIcon: const Icon(Icons.storefront_outlined),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      items: suppliers
          .map(
            (account) => DropdownMenuItem(
              value: account.id,
              child: Text(
                account.name,
                style: TextStyle(fontFamily: fontFamily),
              ),
            ),
          )
          .toList(),
      onChanged: (id) {
        setState(() {
          _selectedSupplier = id == null
              ? null
              : suppliers.firstWhere((account) => account.id == id);
        });
      },
    );
  }

  Widget _buildPartySelectionArea(bool isUrdu, String? fontFamily) {
    final database = Provider.of<DatabaseService>(context, listen: false);
    final selectedParty = _selectedPartyAccountId == _defaultPartyAccountId
        ? null
        : database.getAccount(_selectedPartyAccountId);

    if (selectedParty != null) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: AppTheme.themeColor.withValues(alpha: 0.4), width: 1.2),
        ),
        child: Column(
          children: [
            PartyCard(
              key: ValueKey('project_party_${selectedParty.id}'),
              party: selectedParty,
              showActions: false,
              showCard: false,
              onView: () {},
              onMessage: () {},
            ),
            const Divider(height: 1, color: Color(0xFFE5E7EB)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final result = await showCustomerPickerSheet(context);
                      if (!mounted || result?.account == null) return;
                      setState(() => _selectedPartyAccountId = result!.account!.id);
                    },
                    icon: const Icon(Icons.swap_horiz_rounded,
                        size: 16, color: AppTheme.themeColor),
                    label: UrduAwareText(
                      isUrdu ? 'پارٹی تبدیل کریں' : 'Change Party',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.themeColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: AppTheme.expenseColor),
                    onPressed: () {
                      setState(() {
                        _selectedPartyAccountId = _defaultPartyAccountId;
                      });
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return InkWell(
      onTap: () async {
        final result = await showCustomerPickerSheet(context);
        if (!mounted || result?.account == null) return;
        setState(() => _selectedPartyAccountId = result!.account!.id);
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: AppTheme.themeColor.withValues(alpha: 0.35), width: 1.2),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.themeColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(PhosphorIcons.userPlus(),
                  color: AppTheme.themeColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UrduAwareText(
                    isUrdu
                        ? 'پارٹی / کلائنٹ منتخب کریں (اختیاری)'
                        : 'Select Party / Client (Optional)',
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                    ),
                  ),
                  UrduAwareText(
                    isUrdu ? 'کھاتے سے منتخب کریں' : 'Choose from accounts',
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppTheme.themeColor),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // Category Selector (Income & Expense Separated with Season Colors)
  // ═══════════════════════════════════════════════════════════
  Color _getIncomeCategoryColor(int index) {
    final incomeShades = const [
      Color(0xFF059669), // Emerald 600
      Color(0xFF10B981), // Emerald 500
      Color(0xFF047857), // Emerald 700
      Color(0xFF16A34A), // Green 600
      Color(0xFF0D9488), // Teal 600
      Color(0xFF15803D), // Green 700
      Color(0xFF065F46), // Emerald 800
      Color(0xFF14B8A6), // Teal 500
    ];
    return incomeShades[index % incomeShades.length];
  }

  Color _getExpenseCategoryColor(int index) {
    final expenseShades = const [
      Color(0xFFDC2626), // Red 600
      Color(0xFFEF4444), // Red 500
      Color(0xFFB91C1C), // Red 700
      Color(0xFFE11D48), // Rose 600
      Color(0xFFEA580C), // Orange-Red 600
      Color(0xFFBE123C), // Rose 700
      Color(0xFF991B1B), // Red 800
      Color(0xFFF43F5E), // Rose 500
    ];
    return expenseShades[index % expenseShades.length];
  }

  Widget _buildCategorySelector(
      bool isUrdu, String fontFamily, FontWeight fontWeight) {
    if (widget.contract != null) {
      final db = Provider.of<DatabaseService>(context, listen: false);
      final categories = db
          .getCategories()
          .where((category) =>
              category.parentId == _contractExpenseCategoryParentId &&
              category.isExpense &&
              category.isActive)
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UrduAwareText(
            isUrdu ? 'ٹھیکہ خرچ کا زمرہ' : 'Contract expense category',
            style: TextStyle(
              fontSize: 13,
              fontWeight: fontWeight,
              fontFamily: fontFamily,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 6),
          if (categories.isEmpty)
            UrduAwareText(
              isUrdu
                  ? 'خرچ درج کرنے سے پہلے زمرے منظم کریں'
                  : 'Manage categories before recording an expense',
              style: TextStyle(
                fontSize: 12,
                fontFamily: fontFamily,
                color: Colors.grey.shade600,
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: categories.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final category = entry.value;
                  final selected = _selectedCategory == category.name;
                  final color = _getExpenseCategoryColor(idx);
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () =>
                          setState(() => _selectedCategory = category.name),
                      borderRadius: BorderRadius.circular(16),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: selected ? color : color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: color,
                            width: selected ? 1.8 : 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (selected) ...[
                              const Icon(Icons.check_circle,
                                  size: 13, color: Colors.white),
                              const SizedBox(width: 4),
                            ],
                            UrduAwareText(
                              category.name,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: selected ? Colors.white : color,
                                fontFamily: fontFamily,
                                fontWeight:
                                    selected ? FontWeight.bold : FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      );
    }

    final db = Provider.of<DatabaseService>(context, listen: false);
    final profession = widget.profession;
    final masterId = profession?.parentId ?? profession?.id;
    final masterProf = masterId != null ? db.getProfession(masterId) : null;
    final rawCategories =
        masterProf?.categories ?? profession?.categories ?? [];

    List<String> rawCats = rawCategories;
    if (rawCats.isEmpty) {
      final activeProf = masterProf ?? profession;
      rawCats = ProfessionsConfig.defaultCategories(
        activeProf != null
            ? ProfessionsConfig.categoryTypeFor(activeProf)
            : ProfessionCategory.general,
        isUrdu: isUrdu,
      );
    }

    final List<String> incomeCategories = [];
    final List<String> expenseCategories = [];

    for (final raw in rawCats) {
      bool isInc = raw.startsWith('INC:');
      bool isExp = raw.startsWith('EXP:');
      var clean = raw;
      if (isInc) clean = clean.substring(4);
      if (isExp) clean = clean.substring(4);
      clean = clean.trim();
      if (clean.isEmpty) continue;

      if (isInc) {
        if (!incomeCategories.contains(clean)) incomeCategories.add(clean);
      } else if (isExp) {
        if (!expenseCategories.contains(clean)) expenseCategories.add(clean);
      } else {
        final lower = clean.toLowerCase();
        if (lower.contains('آمدنی') ||
            lower.contains('فروخت') ||
            lower.contains('income') ||
            lower.contains('sales') ||
            lower.contains('revenue')) {
          if (!incomeCategories.contains(clean)) incomeCategories.add(clean);
        } else {
          if (!expenseCategories.contains(clean)) expenseCategories.add(clean);
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UrduAwareText(
          isUrdu ? 'زمرہ منتخب کریں' : 'Select Category',
          style: TextStyle(
            fontSize: 13,
            fontWeight: fontWeight,
            fontFamily: fontFamily,
            color: Colors.grey.shade600,
          ),
        ),
        const SizedBox(height: 8),

        // 1. آمدنی کے زمرے (Income Categories)
        if (incomeCategories.isNotEmpty) ...[
          Row(
            children: [
              Icon(PhosphorIcons.arrowDownLeft(),
                  size: 13, color: AppTheme.incomeColor),
              const SizedBox(width: 4),
              UrduAwareText(
                isUrdu ? 'آمدنی کے زمرے' : 'Income Categories',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.incomeColor,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: incomeCategories.asMap().entries.map((mapEntry) {
                final idx = mapEntry.key;
                final cat = mapEntry.value;
                final isSelected =
                    _selectedCategory == cat && _selectedType == 'income';
                final color = _getIncomeCategoryColor(idx);

                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _selectedCategory = cat;
                        _selectedType = 'income';
                      });
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isSelected ? color : color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: color,
                          width: isSelected ? 1.8 : 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isSelected) ...[
                            const Icon(Icons.check_circle,
                                size: 13, color: Colors.white),
                            const SizedBox(width: 4),
                          ],
                          UrduAwareText(
                            cat,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isSelected ? Colors.white : color,
                              fontFamily: fontFamily,
                              fontWeight:
                                  isSelected ? FontWeight.bold : FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],

        if (incomeCategories.isNotEmpty && expenseCategories.isNotEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: Color(0xFFE2E8F0)),
          ),

        // 2. اخراجات کے زمرے (Expense Categories)
        if (expenseCategories.isNotEmpty) ...[
          Row(
            children: [
              Icon(PhosphorIcons.arrowUpRight(),
                  size: 13, color: AppTheme.expenseColor),
              const SizedBox(width: 4),
              UrduAwareText(
                isUrdu ? 'اخراجات کے زمرے' : 'Expense Categories',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.expenseColor,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: expenseCategories.asMap().entries.map((mapEntry) {
                final idx = mapEntry.key;
                final cat = mapEntry.value;
                final isSelected =
                    _selectedCategory == cat && _selectedType != 'income';
                final color = _getExpenseCategoryColor(idx);

                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _selectedCategory = cat;
                        _selectedType = 'expense';
                      });
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isSelected ? color : color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: color,
                          width: isSelected ? 1.8 : 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isSelected) ...[
                            const Icon(Icons.check_circle,
                                size: 13, color: Colors.white),
                            const SizedBox(width: 4),
                          ],
                          UrduAwareText(
                            cat,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isSelected ? Colors.white : color,
                              fontFamily: fontFamily,
                              fontWeight:
                                  isSelected ? FontWeight.bold : FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }


  // ═══════════════════════════════════════════════════════════
  // ✨ Item Row with Unit Dropdown
  // ═══════════════════════════════════════════════════════════
  Widget _buildItemRow(
      int index, bool isUrdu, String fontFamily, FontWeight fontWeight) {
    final entry = _itemEntries[index];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 0),
      decoration: const BoxDecoration(
        color: Colors.transparent,
      ),
      child: Column(
        children: [
          // Row 1: تفصیل + یونٹ + تعداد
          Row(
            children: [
              Expanded(
                flex: 4,
                child: RawAutocomplete<String>(
                  focusNode: entry.descriptionFocusNode,
                  textEditingController: entry.descriptionController,
                  optionsBuilder: (textValue) => textValue.text.isEmpty
                      ? const Iterable<String>.empty()
                      : _allItemNames.where((opt) => opt
                          .toLowerCase()
                          .contains(textValue.text.toLowerCase())),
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
                  fieldViewBuilder: (context, controller, focusNode, _) =>
                      TextFormField(
                    controller: controller,
                    focusNode: focusNode,
                    style: TextStyle(
                        color: AppTheme.darkColor,
                        fontFamily: fontFamily,
                        fontWeight: fontWeight,
                        fontSize: 15),
                    decoration: _inputDecoration(
                        isUrdu ? 'تفصیل' : 'Description', null, fontFamily),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // ✨ یونٹ ڈراپ ڈاؤن (کشادہ اور آٹو سکیلنگ کے ساتھ)
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<String>(
                  value: entry.unit ?? 'عدد',
                  icon: const SizedBox.shrink(),
                  isExpanded: true,
                  isDense: true,
                  style: TextStyle(
                    fontSize: 12,
                    fontFamily: fontFamily,
                    color: AppTheme.darkColor,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                    fillColor: Colors.white,
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey[300]!),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey[300]!),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                          color: AppTheme.themeColor, width: 1.5),
                    ),
                  ),
                  selectedItemBuilder: (context) {
                    return _commonUnits.map((u) {
                      return Align(
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: UrduAwareText(
                            u,
                            style: TextStyle(
                              fontSize: 12,
                              fontFamily: fontFamily,
                              color: AppTheme.darkColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    }).toList();
                  },
                  items: _commonUnits
                      .map((u) => DropdownMenuItem(
                            value: u,
                            child: UrduAwareText(
                              u,
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: fontFamily,
                                color: AppTheme.darkColor,
                              ),
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => entry.unit = v);
                    }
                  },
                ),
              ),
              const SizedBox(width: 6),

              // تعداد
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
          // Row 2: پلس + ریٹ + کل + مائنس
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
                  isNumber: true,
                  isCurrency: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: _buildSmallTextField(
                  controller: entry.totalController,
                  label: isUrdu ? 'کل' : 'Total',
                  fontFamily: fontFamily,
                  fontWeight: FontWeight.bold,
                  isNumber: true,
                  readOnly: true,
                ),
              ),
              if (_itemEntries.length > 1)
                IconButton(
                  icon: Icon(PhosphorIcons.minusCircle(PhosphorIconsStyle.fill),
                      color: AppTheme.expenseColor),
                  onPressed: () => _removeItem(index),
                ),
            ],
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(
      String label, IconData? icon, String fontFamily) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
          fontFamily: fontFamily, color: Colors.grey.shade600, fontSize: 13),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      fillColor: Colors.white,
      filled: true,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[300]!)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[300]!)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.themeColor, width: 1.5)),
      prefixIcon: icon != null
          ? Icon(icon, color: AppTheme.themeColor, size: 20)
          : null,
    );
  }

  Widget _buildSmallTextField({
    required TextEditingController controller,
    required String label,
    required String fontFamily,
    required FontWeight fontWeight,
    bool isNumber = false,
    bool isCurrency = false,
    bool readOnly = false,
  }) {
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
          color: readOnly ? Colors.grey : AppTheme.darkColor,
          fontFamily: (isNumber || isCurrency) ? '' : fontFamily,
          fontSize: 15,
          fontWeight: fontWeight),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
            fontFamily: fontFamily, color: Colors.grey.shade600, fontSize: 13),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        fillColor: Colors.white,
        filled: true,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey[300]!)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey[300]!)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                const BorderSide(color: AppTheme.themeColor, width: 1.5)),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    bool isNumber = false,
    bool isCurrency = false,
    IconData? icon,
    required String fontFamily,
    required FontWeight fontWeight,
    bool readOnly = false,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: (isNumber || isCurrency)
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: isCurrency
          ? [CurrencyInputFormatter()]
          : (isNumber
              ? [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))]
              : null),
      readOnly: readOnly,
      style: TextStyle(
          color: AppTheme.darkColor,
          fontFamily: (isNumber || isCurrency) ? '' : fontFamily,
          fontSize: 15,
          fontWeight: fontWeight),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
            fontFamily: fontFamily, color: Colors.grey.shade600, fontSize: 13),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        fillColor: Colors.white,
        filled: true,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey[300]!)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey[300]!)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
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
        fontWeight: FontWeight.bold);
  }

  Widget _buildSectionCard(
      {required List<Widget> children, EdgeInsets? padding}) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: padding ?? const EdgeInsets.all(8),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4))
          ]),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  Widget _buildItemsTotalCard(
    bool isUrdu,
    String fontFamily,
    FontWeight fontWeight,
  ) {
    return _buildSectionCard(
      children: [
        _buildSectionHeader(
          isUrdu ? 'ایٹمز اور کل رقم' : 'Items & Total Amount',
          fontFamily,
          isUrdu,
          topPadding: 0,
        ),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _itemEntries.length,
          separatorBuilder: (context, index) => const SizedBox(height: 8),
          itemBuilder: (context, index) =>
              _buildItemRow(index, isUrdu, fontFamily, fontWeight),
        ),
        const SizedBox(height: 8),
        _buildTextField(
          controller: _amountController,
          label: isUrdu ? 'کل رقم' : 'Grand Total',
          isNumber: true,
          isCurrency: true,
          fontFamily: fontFamily,
          fontWeight: FontWeight.bold,
          readOnly: _itemEntries.any((item) =>
              item.quantityController.text.trim().isNotEmpty ||
              item.subQuantityController.text.trim().isNotEmpty ||
              item.rateController.text.trim().isNotEmpty),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title, String fontFamily, bool isUrdu,
      {double topPadding = 24}) {
    return Padding(
        padding: EdgeInsets.only(top: topPadding, bottom: 4),
        child: UrduAwareText(title,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppTheme.themeColor,
                fontFamily: fontFamily)));
  }

  // ═══════════════════════════════════════════════════════════
  // SAVE
  // ═══════════════════════════════════════════════════════════
  Future<void> _saveTransaction(String type) async {
    final isUrdu = Provider.of<LanguageService>(context, listen: false).isUrdu;
    if (widget.contract == null && widget.profession?.isActive == false) {
      AppToast.error(
        context,
        isUrdu
            ? 'یہ سیزن بند/مکمل ہو چکا ہے، اس میں ٹرانزیکشن نہیں کی جا سکتی'
            : 'This season is closed/inactive, cannot add transactions',
      );
      return;
    }

    double grandTotal = Formatters.tryParseAmount(_amountController.text) ?? 0;
    if (grandTotal <= 0) {
      AppToast.error(context, isUrdu ? 'رقم درج کریں' : 'Please enter amount');
      return;
    }
    if (widget.contract != null && _selectedCategory == null) {
      AppToast.error(
        context,
        isUrdu ? 'خرچ کا زمرہ منتخب کریں' : 'Select an expense category',
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _activeActionType = type;
    });
    try {
      final db = Provider.of<DatabaseService>(context, listen: false);

      _selectedType = type;

      List<model.TransactionItem> items = [];
      String mainDesc = "";
      for (var entry in _itemEntries) {
        final desc = entry.descriptionController.text.trim();
        final total =
            Formatters.tryParseAmount(entry.totalController.text) ?? 0;
        if (total > 0 || desc.isNotEmpty) {
          items.add(model.TransactionItem(
            description: desc,
            quantity: _effectiveEntryQuantity(entry),
            rate: Formatters.tryParseAmount(entry.rateController.text) ?? total,
            total: total,
            unit: entry.unit,
          ));
          if (desc.isNotEmpty)
            mainDesc += (mainDesc.isEmpty ? "" : ", ") + desc;
        }
      }

      final accountId = widget.contract != null
          ? widget.transactionToEdit?.accountId ?? _defaultPartyAccountId
          : _selectedPartyAccountId;
      final previousTransaction = widget.transactionToEdit;
      final partyLedgerSide =
          widget.contract == null && accountId != _defaultPartyAccountId
              ? previousTransaction?.accountId == accountId
                  ? previousTransaction?.partyLedgerSide
                  : model.Transaction.partyLedgerPending
              : null;

      final transaction = model.Transaction(
        id: widget.transactionToEdit?.id ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        accountId: accountId,
        amount: grandTotal,
        pendingAmount: 0,
        type: type,
        category: widget.contract != null
            ? 'EXP:${_selectedCategory ?? 'دیگر'}'
            : '${type == 'income' ? 'INC:' : 'EXP:'}${_selectedCategory ?? 'دیگر'}',
        description: mainDesc.isEmpty ? 'دیگر' : mainDesc,
        date: _selectedDate,
        createdAt: widget.transactionToEdit?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
        billImage: _billImages.isNotEmpty
            ? _billImages.map((f) => f.path).join(',')
            : null,
        referenceNumber: _referenceNumberController.text.trim(),
        items: items,
        professionId: widget.profession?.id,
        professionName: widget.profession?.name,
        contractId: widget.contract?.id,
        contractName: widget.contract?.title,
        voiceNote: widget.transactionToEdit?.voiceNote,
        partyLedgerSide: partyLedgerSide,
      );

      if (widget.transactionToEdit != null) {
        await db.updateTransaction(transaction);
      } else {
        await db.addTransaction(transaction);
      }
      if (widget.contract != null) {
        await _syncSupplierCreditTransaction(
          db,
          transaction,
          mainDesc.isEmpty ? 'دیگر' : mainDesc,
          grandTotal,
        );
      }
      if (mounted) {
        if (widget.itemsOnlyInline) {
          widget.onInlineSaved?.call();
        } else {
          Navigator.pop(context);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AppToast.error(
          context,
          isUrdu ? 'خرچ محفوظ نہیں ہو سکا' : 'Could not save expense',
          subtitle: e.toString(),
        );
      }
    }
  }

  Future<void> _syncSupplierCreditTransaction(
    DatabaseService database,
    model.Transaction expense,
    String description,
    double amount,
  ) async {
    final supplierTransactionId = '${expense.id}_supplier_credit';
    final existing = database.getTransaction(supplierTransactionId);
    if (_selectedSupplier == null) {
      if (existing != null) {
        await database.deleteTransaction(supplierTransactionId);
      }
      return;
    }

    final supplierTransaction = model.Transaction(
      id: supplierTransactionId,
      accountId: _selectedSupplier!.id,
      amount: amount,
      type: 'income',
      category: 'contract_supplier_credit',
      description: '${widget.contract!.title}: $description',
      date: _selectedDate,
      receivedAmount: 0,
      pendingAmount: amount,
      paymentMethod: 'credit',
      isPending: true,
      createdAt: existing?.createdAt ?? expense.createdAt,
      updatedAt: DateTime.now(),
      referenceNumber:
          '${model.Transaction.contractSupplierCreditReferencePrefix}${expense.id}',
      contractId: widget.contract!.id,
      contractName: widget.contract!.title,
    );
    if (existing == null) {
      await database.addTransaction(supplierTransaction);
    } else {
      await database.updateTransaction(supplierTransaction);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceNumberController.dispose();
    _dateInputController.dispose();
    for (var entry in _itemEntries) {
      entry.dispose();
    }
    super.dispose();
  }
}
