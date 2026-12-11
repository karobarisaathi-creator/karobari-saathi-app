// lib/features/contracts/add_edit_contract_screen.dart

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:uuid/uuid.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/contract_document_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/widgets/app_button.dart';
import 'package:account_app/core/widgets/party_card.dart';
import 'package:account_app/core/widgets/image_gallery_viewer.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/core/models/contract_model.dart';
import 'package:account_app/core/models/contract_item_model.dart';
import 'package:account_app/core/models/contract_milestone_model.dart';
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/features/quick_bill/widgets/customer_picker_sheet.dart';

class _C {
  static const bg = AppTheme.backgroundColor;
}

/// ٹھیکے کی رقم طے کرنے کا طریقہ
enum _AmountMode { lumpSum, byRate, open }

class AddEditContractScreen extends StatefulWidget {
  final ContractModel? contractToEdit;

  /// پارٹی کے کھاتے سے کھولیں تو وہ پہلے سے منتخب ہو
  final Account? initialParty;

  const AddEditContractScreen(
      {super.key, this.contractToEdit, this.initialParty});

  @override
  State<AddEditContractScreen> createState() => _AddEditContractScreenState();
}

class _AddEditContractScreenState extends State<AddEditContractScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _partyNameController;
  late final TextEditingController _advanceController;
  late final TextEditingController _termsController;
  late final TextEditingController _addressController;
  bool _includesMaterial = false;

  final List<XFile> _pendingDocuments = [];
  late List<ContractDocument> _documents;
  final Map<String, String> _documentUrls = {};

  // نئی اسٹیٹ
  late List<ContractItem> _items;
  late List<ContractMilestone> _milestones;
  DateTime? _dueDate;

  Account? _selectedParty;
  DateTime _startDate = DateTime.now();
  _AmountMode _mode = _AmountMode.lumpSum;
  bool _partyLoaded = false;
  bool _isSaving = false;

  bool get _isOpenAmount => _mode == _AmountMode.open;

  double get _itemsTotal =>
      _items.fold<double>(0, (s, i) => s + i.amount).roundToDouble();

  double? _parseWhole(String text) =>
      Formatters.tryParseAmount(text.trim())?.roundToDouble();

  /// خلاصہ اور محفوظ کرنے کے لیے کل رقم
  double get _total => _mode == _AmountMode.byRate
      ? _itemsTotal
      : (_parseWhole(_amountController.text) ?? 0);

  @override
  void initState() {
    super.initState();
    final c = widget.contractToEdit;
    _documents = List.of(c?.documents ?? const []);
    _items = List.of(c?.items ?? const []);
    _milestones = List.of(c?.milestones ?? const []);
    _dueDate = c?.dueDate;

    _titleController = TextEditingController(text: c?.title ?? '');
    _amountController = TextEditingController(
      text: c != null && c.totalAmount > 0
          ? c.totalAmount.round().toString()
          : '',
    );
    _partyNameController = TextEditingController(text: c?.partyName ?? '');
    _advanceController = TextEditingController(
      text: c != null && c.advanceAmount > 0
          ? c.advanceAmount.round().toString()
          : '',
    );
    _termsController = TextEditingController(text: c?.terms ?? '');
    _addressController = TextEditingController(text: c?.siteAddress ?? '');
    _includesMaterial = c?.includesMaterial ?? false;
    _startDate = c?.startDate ?? DateTime.now();
    if (c?.isOpenAmount ?? false) {
      _mode = _AmountMode.open;
    } else if (_items.isNotEmpty) {
      _mode = _AmountMode.byRate;
    }

    _loadDocumentUrls();
  }

  Future<void> _loadDocumentUrls() async {
    final documentService = ContractDocumentService();
    for (final doc in _documents) {
      if (doc.storagePath.isEmpty) continue;
      if (!_documentUrls.containsKey(doc.id)) {
        try {
          final url = await documentService.getDownloadUrl(doc);
          if (mounted) {
            setState(() => _documentUrls[doc.id] = url);
          }
        } catch (e) {
          debugPrint('Error getting download URL: $e');
        }
      }
    }
  }

  List<String> _getAllImagePaths() {
    final list = <String>[];
    for (final doc in _documents) {
      final url = _documentUrls[doc.id];
      if (url != null && url.isNotEmpty) list.add(url);
      if ((url == null || url.isEmpty) && doc.localPath?.isNotEmpty == true) {
        list.add(doc.localPath!);
      }
    }
    for (final file in _pendingDocuments) {
      list.add(file.path);
    }
    return list;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // صرف ایک بار، ورنہ ہٹائی گئی پارٹی دوبارہ آ سکتی ہے
    if (_partyLoaded) return;
    _partyLoaded = true;

    if (widget.contractToEdit != null) {
      final db = Provider.of<DatabaseService>(context, listen: false);
      final pId = widget.contractToEdit!.partyId;
      for (final account in db.getAccounts()) {
        if (account.id == pId) _selectedParty = account;
      }
    } else if (widget.initialParty != null) {
      _selectedParty = widget.initialParty;
      _partyNameController.text = widget.initialParty!.name;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _partyNameController.dispose();
    _advanceController.dispose();
    _termsController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  // ─── آئٹم ڈائلاگ ─────────────────────────────────────────
  Future<void> _showItemDialog({ContractItem? item, int? index}) async {
    final isUrdu = Provider.of<LanguageService>(context, listen: false).isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;

    final nameCtrl = TextEditingController(text: item?.name ?? '');
    final unitCtrl = TextEditingController(text: item?.unit ?? 'عدد');
    final qtyCtrl = TextEditingController(
        text: item != null && item.quantity > 0
            ? item.quantity.round().toString()
            : '');
    final rateCtrl = TextEditingController(
        text:
            item != null && item.rate > 0 ? item.rate.round().toString() : '');
    final noteCtrl = TextEditingController(text: item?.note ?? '');

    final result = await showDialog<ContractItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final qty = double.tryParse(qtyCtrl.text) ?? 0;
          final rate = double.tryParse(rateCtrl.text) ?? 0;
          final amount = qty * rate;

          return AlertDialog(
            backgroundColor: AppTheme.lightColor,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: UrduAwareText(
              item == null
                  ? (isUrdu ? 'نیا آئٹم شامل کریں' : 'Add New Item')
                  : (isUrdu ? 'آئٹم میں ترمیم' : 'Edit Item'),
              style: TextStyle(
                fontFamily: fontFamily,
                fontWeight: FontWeight.w800,
                color: AppTheme.darkColor,
                fontSize: 16,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _dialogField(
                      nameCtrl, isUrdu ? 'آئٹم کا نام *' : 'Item Name *',
                      fontFamily: fontFamily),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: ContractItem.commonUnits.contains(unitCtrl.text)
                        ? unitCtrl.text
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: isUrdu ? 'یونٹ' : 'Unit',
                      labelStyle:
                          TextStyle(fontFamily: fontFamily, fontSize: 12.5),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                            color: AppTheme.themeColor, width: 1.5),
                      ),
                    ),
                    items: ContractItem.commonUnits
                        .map((u) => DropdownMenuItem(
                              value: u,
                              child: Text(u,
                                  style: TextStyle(fontFamily: fontFamily)),
                            ))
                        .toList(),
                    onChanged: (v) => unitCtrl.text = v ?? '',
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          onChanged: (_) => setDialogState(() {}),
                          decoration: InputDecoration(
                            labelText: isUrdu ? 'مقدار *' : 'Quantity *',
                            labelStyle: TextStyle(
                                fontFamily: fontFamily, fontSize: 12.5),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12)),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: Color(0xFFD1D5DB)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: rateCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          onChanged: (_) => setDialogState(() {}),
                          decoration: InputDecoration(
                            labelText: isUrdu ? 'فی ریٹ (Rs)' : 'Rate (Rs)',
                            labelStyle: TextStyle(
                                fontFamily: fontFamily, fontSize: 12.5),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12)),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: Color(0xFFD1D5DB)),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.themeColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: AppTheme.themeColor.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        UrduAwareText(
                          isUrdu ? 'کل رقم:' : 'Total:',
                          style: TextStyle(
                            fontFamily: fontFamily,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppTheme.darkColor,
                          ),
                        ),
                        const Spacer(),
                        UrduAwareText(
                          Formatters.formatAmountWithCurrency(amount),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.themeColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: isUrdu ? 'نوٹ (اختیاری)' : 'Note (optional)',
                      labelStyle:
                          TextStyle(fontFamily: fontFamily, fontSize: 12.5),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: UrduAwareText(
                  isUrdu ? 'منسوخ' : 'Cancel',
                  style: TextStyle(fontFamily: fontFamily),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.themeColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  final qty = double.tryParse(qtyCtrl.text) ?? 0;
                  final rate = double.tryParse(rateCtrl.text) ?? 0;
                  if (name.isEmpty || qty <= 0 || rate < 0) {
                    AppToast.warning(
                      context,
                      isUrdu
                          ? 'نام، مقدار اور ریٹ درست درج کریں'
                          : 'Enter valid name, quantity and rate',
                    );
                    return;
                  }
                  Navigator.pop(
                    ctx,
                    ContractItem(
                      id: item?.id ?? const Uuid().v4(),
                      name: name,
                      unit: unitCtrl.text.trim(),
                      quantity: qty,
                      rate: rate,
                      note: noteCtrl.text.trim(),
                    ),
                  );
                },
                child: UrduAwareText(
                  isUrdu ? 'محفوظ کریں' : 'Save',
                  style: TextStyle(
                      fontFamily: fontFamily, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (result == null || !mounted) return;
    setState(() {
      if (index == null) {
        _items.add(result);
      } else {
        _items[index] = result;
      }
    });
  }

  // ─── سنگ میل ڈائلاگ ─────────────────────────────────────
  Future<void> _showMilestoneDialog(
      {ContractMilestone? milestone, int? index}) async {
    final isUrdu = Provider.of<LanguageService>(context, listen: false).isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;

    final titleCtrl = TextEditingController(text: milestone?.title ?? '');
    final descCtrl = TextEditingController(text: milestone?.description ?? '');
    DateTime? due = milestone?.dueDate;
    final amountCtrl = TextEditingController(
        text: milestone != null && milestone.amount > 0
            ? milestone.amount.round().toString()
            : '');

    final result = await showDialog<ContractMilestone>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.lightColor,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: UrduAwareText(
            milestone == null
                ? (isUrdu ? 'نیا سنگ میل' : 'New Milestone')
                : (isUrdu ? 'سنگ میل میں ترمیم' : 'Edit Milestone'),
            style: TextStyle(
              fontFamily: fontFamily,
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: AppTheme.darkColor,
            ),
          ),
          content: SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _dialogField(titleCtrl, isUrdu ? 'عنوان *' : 'Title *',
                  fontFamily: fontFamily),
              const SizedBox(height: 10),
              _dialogField(
                  amountCtrl, isUrdu ? 'قسط کی رقم' : 'Installment Amount',
                  fontFamily: fontFamily, isNumber: true),
              const SizedBox(height: 10),
              _dialogField(descCtrl,
                  isUrdu ? 'تفصیل (اختیاری)' : 'Description (optional)',
                  fontFamily: fontFamily),
              const SizedBox(height: 10),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: due ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (picked != null) setDialogState(() => due = picked);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFD1D5DB)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(PhosphorIcons.calendar(),
                          size: 18, color: AppTheme.themeColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: UrduAwareText(
                          due == null
                              ? (isUrdu
                                  ? 'ہدف تاریخ منتخب کریں'
                                  : 'Pick target date')
                              : Formatters.formatDate(due!),
                          style: TextStyle(
                              fontFamily: fontFamily,
                              fontSize: 13,
                              color: due == null
                                  ? AppTheme.textSecondary
                                  : AppTheme.darkColor),
                        ),
                      ),
                      if (due != null)
                        GestureDetector(
                          onTap: () => setDialogState(() => due = null),
                          child: const Icon(Icons.close,
                              size: 16, color: AppTheme.textSecondary),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel',
                  style: TextStyle(fontFamily: fontFamily)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.themeColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                final title = titleCtrl.text.trim();
                if (title.isEmpty) {
                  AppToast.warning(
                      context, isUrdu ? 'عنوان درج کریں' : 'Enter title');
                  return;
                }
                Navigator.pop(
                  ctx,
                  ContractMilestone(
                    id: milestone?.id ?? const Uuid().v4(),
                    title: title,
                    description: descCtrl.text.trim(),
                    dueDate: due,
                    amount: _parseWhole(amountCtrl.text) ?? 0,
                    isCompleted: milestone?.isCompleted ?? false,
                    completedAt: milestone?.completedAt,
                  ),
                );
              },
              child: UrduAwareText(isUrdu ? 'محفوظ کریں' : 'Save',
                  style: TextStyle(
                      fontFamily: fontFamily, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );

    if (result == null || !mounted) return;
    setState(() {
      if (index == null) {
        _milestones.add(result);
      } else {
        _milestones[index] = result;
      }
    });
  }

  // ─── تیار قسطیں ─────────────────────────────────────────
  Future<void> _applyReadyInstallments(int count) async {
    final isUrdu = Provider.of<LanguageService>(context, listen: false).isUrdu;
    final advance = _parseWhole(_advanceController.text) ?? 0;
    final remaining = (_total - advance).round();

    if (remaining < count) {
      AppToast.warning(
          context,
          isUrdu
              ? 'پہلے کل رقم درج کریں جو ایڈوانس سے زیادہ ہو'
              : 'Enter a total greater than the advance first');
      return;
    }
    if (_milestones.any((m) => m.isCompleted)) {
      AppToast.warning(
          context,
          isUrdu
              ? 'مکمل شدہ مرحلہ موجود ہے، فہرست تبدیل نہیں ہو سکتی'
              : 'Completed milestones exist; list cannot be replaced');
      return;
    }
    if (_milestones.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: UrduAwareText(
              isUrdu ? 'موجودہ قسطیں بدلیں؟' : 'Replace installments?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: UrduAwareText(isUrdu ? 'بدلیں' : 'Replace'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final start = isUrdu ? 'کام شروع ہونے پر' : 'On start';
    final half = isUrdu ? 'آدھا کام مکمل ہونے پر' : 'At halfway';
    final end = isUrdu ? 'کام مکمل ہونے پر' : 'On completion';
    final titles = count == 2 ? [start, end] : [start, half, end];
    final share = remaining ~/ count;

    setState(() {
      _milestones = [
        for (var i = 0; i < count; i++)
          ContractMilestone(
            id: const Uuid().v4(),
            title: titles[i],
            description: '',
            // تقسیم سے بچا ہوا فرق آخری قسط میں
            amount: (i == count - 1 ? remaining - share * i : share).toDouble(),
          ),
      ];
    });
  }

  Future<void> _pickDueDate() async {
    final isUrdu = Provider.of<LanguageService>(context, listen: false).isUrdu;
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
      helpText: isUrdu ? 'ڈیلیوری تاریخ منتخب کریں' : 'Pick delivery date',
    );
    if (picked != null && mounted) setState(() => _dueDate = picked);
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (picked != null && mounted) setState(() => _startDate = picked);
  }

  // ─── محفوظ کرنے کا مرکزی فنکشن ─────────────────────────
  Future<void> _saveWithStatus({required bool isIncoming}) async {
    final isUrdu = Provider.of<LanguageService>(context, listen: false).isUrdu;
    final contractDirection = widget.contractToEdit?.isIncoming ?? isIncoming;

    final title = _titleController.text.trim();
    final partyName = _partyNameController.text.trim().isNotEmpty
        ? _partyNameController.text.trim()
        : (_selectedParty?.name ?? '');

    if (title.isEmpty) {
      AppToast.warning(
          context,
          isUrdu
              ? 'برائے مہربانی ٹھیکے کا عنوان درج کریں'
              : 'Please enter title');
      return;
    }
    if (partyName.isEmpty) {
      AppToast.warning(
          context,
          isUrdu
              ? 'برائے مہربانی پارٹی کا نام درج یا منتخب کریں'
              : 'Please select or enter party name');
      return;
    }
    if (_selectedParty == null) {
      AppToast.warning(
        context,
        isUrdu
            ? 'قسطوں کو کھاتے میں درج کرنے کے لیے کھاتے سے پارٹی منتخب کریں'
            : 'Select a party account so installments can be recorded',
      );
      return;
    }

    // آئٹمز کی validity
    for (final item in _items) {
      if (!item.isValid) {
        AppToast.warning(
            context,
            isUrdu
                ? 'تمام آئٹمز کا نام، مقدار اور ریٹ درست ہونا چاہیے'
                : 'All items must have valid name, quantity and rate');
        return;
      }
    }

    if (_mode == _AmountMode.byRate && _items.isEmpty) {
      AppToast.warning(context,
          isUrdu ? 'کم از کم ایک آئٹم شامل کریں' : 'Add at least one item');
      return;
    }

    final amount = _total;

    if ((!_isOpenAmount && amount <= 0) || (_isOpenAmount && amount < 0)) {
      AppToast.warning(
          context,
          isUrdu
              ? 'برائے مہربانی رقم درست درج کریں'
              : 'Please enter valid total amount');
      return;
    }

    if (_dueDate != null &&
        DateUtils.dateOnly(_dueDate!)
            .isBefore(DateUtils.dateOnly(_startDate))) {
      AppToast.warning(
          context,
          isUrdu
              ? 'اختتام کی تاریخ شروع سے پہلے نہیں ہو سکتی'
              : 'End date cannot be before start date');
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    // پیشگی رقم
    final advance = _parseWhole(_advanceController.text) ?? 0.0;
    if (!advance.isFinite ||
        advance < 0 ||
        (!_isOpenAmount && advance > amount)) {
      AppToast.warning(
        context,
        isUrdu
            ? 'پیشگی رقم 0 سے زیادہ اور کل رقم سے کم ہونی چاہیے'
            : 'Advance must be between 0 and total amount',
      );
      return;
    }

    final installments = _milestones.fold<double>(0, (s, m) => s + m.amount);
    if (!_isOpenAmount && advance + installments > amount) {
      AppToast.warning(
          context,
          isUrdu
              ? 'ایڈوانس اور قسطیں کل رقم سے زیادہ ہیں'
              : 'Advance and installments exceed the total');
      return;
    }

    final description = widget.contractToEdit?.description ?? '';

    if (_isSaving) return;
    setState(() => _isSaving = true);

    final contractService =
        Provider.of<ContractService>(context, listen: false);
    final databaseService =
        Provider.of<DatabaseService>(context, listen: false);
    final documentService = ContractDocumentService();
    final items = _mode == _AmountMode.lumpSum ? <ContractItem>[] : _items;
    final now = DateTime.now();
    final contractId =
        widget.contractToEdit?.id ?? now.microsecondsSinceEpoch.toString();
    final uploadedDocuments = <ContractDocument>[];
    final uploadedExistingDocuments = <String, ContractDocument>{};

    try {
      if (_documents.length + _pendingDocuments.length >
          ContractDocumentService.maxDocumentsPerContract) {
        throw StateError(
            'Max ${ContractDocumentService.maxDocumentsPerContract} images allowed.');
      }
      for (final document in _documents) {
        if (document.storagePath.isEmpty) {
          uploadedExistingDocuments[document.id] =
              await documentService.uploadPendingDocument(
            contractId: contractId,
            document: document,
          );
        }
      }
      for (final image in _pendingDocuments) {
        uploadedDocuments.add(await documentService.uploadImage(
            contractId: contractId, image: image));
      }
    } catch (error) {
      final cleanupError =
          await _cleanupUploadedDocuments(documentService, uploadedDocuments);
      if (mounted) {
        AppToast.error(
          context,
          isUrdu ? 'تصویر اپلوڈ نہیں ہو سکی' : 'Could not upload image',
          subtitle: cleanupError == null
              ? error.toString()
              : '$error\nCleanup: $cleanupError',
        );
        setState(() => _isSaving = false);
      }
      return;
    }

    if (!mounted) {
      await _cleanupUploadedDocuments(documentService, uploadedDocuments);
      return;
    }

    final documents = [
      ..._documents.map(
        (document) => uploadedExistingDocuments[document.id] ?? document,
      ),
      ...uploadedDocuments,
    ];
    final removedDocuments = (widget.contractToEdit?.documents ?? const [])
        .where((d) => documents.every((saved) => saved.id != d.id))
        .toList();

    try {
      if (widget.contractToEdit == null) {
        final newContract = ContractModel(
          id: contractId,
          partyId: _selectedParty?.id ?? '',
          partyName: partyName,
          professionId: null,
          title: title,
          description: description,
          totalAmount: amount,
          isOpenAmount: _isOpenAmount,
          isIncoming: contractDirection,
          startDate: _startDate,
          documents: documents,
          items: items,
          milestones: _milestones,
          dueDate: _dueDate,
          advanceAmount: advance,
          terms: _termsController.text.trim(),
          siteAddress: _addressController.text.trim(),
          includesMaterial: _includesMaterial,
          createdAt: now,
          updatedAt: now,
        );
        await contractService.addContract(
          newContract,
          databaseService: databaseService,
        );
      } else {
        final updated = widget.contractToEdit!.copyWith(
          partyId: _selectedParty?.id ?? widget.contractToEdit!.partyId,
          partyName: partyName.isNotEmpty
              ? partyName
              : widget.contractToEdit!.partyName,
          professionId: widget.contractToEdit!.professionId,
          clearProfessionId: false,
          title: title,
          description: description,
          totalAmount: amount,
          isOpenAmount: _isOpenAmount,
          isIncoming: contractDirection,
          startDate: _startDate,
          documents: documents,
          items: items,
          milestones: _milestones,
          dueDate: _dueDate,
          clearDueDate: _dueDate == null,
          advanceAmount: advance,
          terms: _termsController.text.trim(),
          siteAddress: _addressController.text.trim(),
          includesMaterial: _includesMaterial,
        );
        await contractService.updateContract(
          updated,
          databaseService: databaseService,
        );
      }
    } catch (error) {
      final cleanupError =
          await _cleanupUploadedDocuments(documentService, uploadedDocuments);
      if (mounted) {
        AppToast.error(
          context,
          isUrdu ? 'ٹھیکہ محفوظ نہیں ہو سکا' : 'Could not save contract',
          subtitle: cleanupError == null
              ? error.toString()
              : '$error\nCleanup: $cleanupError',
        );
        setState(() => _isSaving = false);
      }
      return;
    }

    String? syncError;
    try {
      await databaseService.syncWithFirebase();
    } catch (error) {
      syncError = error.toString();
    }

    String? documentCleanupError;
    for (final d in removedDocuments) {
      try {
        await documentService.deleteDocument(d);
      } catch (e) {
        documentCleanupError ??= e.toString();
      }
    }

    if (!mounted) return;
    if (syncError != null) {
      AppToast.warning(
        context,
        isUrdu ? 'ٹھیکہ محفوظ ہو گیا' : 'Contract saved locally',
        subtitle: isUrdu
            ? 'کلاؤڈ سنک نہیں ہو سکی: $syncError'
            : 'Cloud sync failed: $syncError',
      );
    } else if (documentCleanupError != null) {
      AppToast.warning(
        context,
        isUrdu ? 'ٹھیکہ محفوظ ہو گیا' : 'Contract saved',
        subtitle: isUrdu
            ? 'کچھ پرانی تصاویر حذف نہیں ہو سکیں: $documentCleanupError'
            : 'Some images not deleted: $documentCleanupError',
      );
    } else {
      AppToast.success(
        context,
        widget.contractToEdit == null
            ? (isUrdu ? 'ٹھیکہ کامیابی سے شامل ہو گیا' : 'Contract saved')
            : (isUrdu ? 'ٹھیکہ اپڈیٹ ہو گیا' : 'Contract updated'),
      );
    }
    setState(() => _isSaving = false);
    Navigator.pop(context);
  }

  Future<String?> _cleanupUploadedDocuments(
      ContractDocumentService s, List<ContractDocument> docs) async {
    final errors = <String>[];
    for (final d in docs) {
      try {
        await s.deleteDocument(d);
      } catch (e) {
        errors.add(e.toString());
      }
    }
    return errors.isEmpty ? null : errors.join('\n');
  }

  Future<void> _pickContractImages(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final remaining = ContractDocumentService.maxDocumentsPerContract -
          _documents.length -
          _pendingDocuments.length;
      if (remaining <= 0) {
        final isUrdu =
            Provider.of<LanguageService>(context, listen: false).isUrdu;
        AppToast.warning(
            context,
            isUrdu
                ? 'زیادہ سے زیادہ ${ContractDocumentService.maxDocumentsPerContract} تصاویر لگ سکتی ہیں'
                : 'Up to ${ContractDocumentService.maxDocumentsPerContract} images allowed');
        return;
      }
      final pickedImages = source == ImageSource.camera
          ? await picker.pickImage(
              source: source, maxWidth: 2400, maxHeight: 3200, imageQuality: 95)
          : null;
      final images = source == ImageSource.camera
          ? (pickedImages == null ? <XFile>[] : [pickedImages])
          : await picker.pickMultiImage(
              maxWidth: 2400,
              maxHeight: 3200,
              imageQuality: 95,
              limit: remaining);
      if (images.isEmpty || !mounted) return;
      setState(() => _pendingDocuments.addAll(images.take(remaining)));
    } catch (error) {
      if (!mounted) return;
      AppToast.error(
        context,
        Provider.of<LanguageService>(context, listen: false).isUrdu
            ? 'تصویر منتخب نہیں ہو سکی'
            : 'Could not select image',
        subtitle: error.toString(),
      );
    }
  }

  // ═══════════════════════════════════════════════════════════
  // UI بلڈرز
  // ═══════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final lang = Provider.of<LanguageService>(context);
    final isUrdu = lang.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;
    const divider = Divider(height: 1, color: Color(0xFFE5E7EB));

    return Directionality(
      textDirection: lang.textDirection,
      child: Scaffold(
        backgroundColor: _C.bg,
        appBar: ScreenAppBar(
          title: widget.contractToEdit == null
              ? (isUrdu ? 'نیا ٹھیکہ' : 'New Contract')
              : (isUrdu ? 'ٹھیکے میں ترمیم' : 'Edit Contract'),
          isUrdu: isUrdu,
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ۱۔ بنیادی معلومات
                  _buildSection(
                    isUrdu ? '۱۔ بنیادی معلومات' : '1. Basic Details',
                    fontFamily,
                    [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: _buildPartySelectionArea(
                          isUrdu,
                          fontFamily,
                          allowPartyChange: widget.contractToEdit == null ||
                              widget.contractToEdit!.payments.isEmpty,
                        ),
                      ),
                      const SizedBox(height: 4),
                      _buildProfileStyleField(
                        controller: _titleController,
                        label: isUrdu ? 'کام کا نام *' : 'Work Title *',
                        icon: PhosphorIcons.fileText(),
                        fontFamily: fontFamily,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? (isUrdu ? 'کام کا نام لکھیں' : 'Title required')
                            : null,
                      ),
                      divider,
                      _buildProfileStyleField(
                        controller: _addressController,
                        label: isUrdu
                            ? 'جگہ کا پتہ (اختیاری)'
                            : 'Site Address (Optional)',
                        icon: PhosphorIcons.mapPin(),
                        fontFamily: fontFamily,
                      ),
                    ],
                  ),

                  // ۲۔ ٹھیکہ اور رقم
                  _buildSection(
                    isUrdu ? '۲۔ ٹھیکہ اور رقم' : '2. Type & Amount',
                    fontFamily,
                    [
                      _buildAmountModeSelector(isUrdu, fontFamily),
                      if (_mode != _AmountMode.lumpSum)
                        _buildItemsSection(isUrdu, fontFamily),
                      if (_mode != _AmountMode.byRate) ...[
                        divider,
                        _buildProfileStyleField(
                          controller: _amountController,
                          label: _isOpenAmount
                              ? (isUrdu
                                  ? 'تخمینی رقم (اختیاری)'
                                  : 'Estimated Amount (Optional)')
                              : (isUrdu ? 'کل رقم *' : 'Total Amount *'),
                          icon: PhosphorIcons.money(),
                          fontFamily: fontFamily,
                          isNumber: true,
                          validator: (v) {
                            if (_isOpenAmount) return null;
                            final n = _parseWhole(v ?? '');
                            if (n == null || n <= 0) {
                              return isUrdu
                                  ? 'درست رقم لکھیں'
                                  : 'Invalid amount';
                            }
                            return null;
                          },
                        ),
                      ],
                      divider,
                      _buildMaterialSelector(isUrdu, fontFamily),
                    ],
                  ),

                  // ۳۔ ادائیگی
                  _buildSection(
                    isUrdu ? '۳۔ ادائیگی' : '3. Payment',
                    fontFamily,
                    [
                      _buildProfileStyleField(
                        controller: _advanceController,
                        label:
                            isUrdu ? 'ایڈوانس (اختیاری)' : 'Advance (Optional)',
                        icon: PhosphorIcons.wallet(),
                        fontFamily: fontFamily,
                        isNumber: true,
                      ),
                      divider,
                      _buildMilestonesSection(isUrdu, fontFamily),
                    ],
                  ),

                  // ۴۔ مدت اور تفصیل
                  _buildSection(
                    isUrdu ? '۴۔ مدت اور تفصیل' : '4. Schedule & Details',
                    fontFamily,
                    [
                      Row(
                        children: [
                          Expanded(
                            child: _buildDateTile(
                              label: isUrdu ? 'شروع' : 'Start',
                              date: _startDate,
                              isUrdu: isUrdu,
                              fontFamily: fontFamily,
                              onTap: _pickStartDate,
                            ),
                          ),
                          Expanded(
                            child: _buildDateTile(
                              label: isUrdu ? 'متوقع اختتام' : 'Expected End',
                              date: _dueDate,
                              isUrdu: isUrdu,
                              fontFamily: fontFamily,
                              onTap: _pickDueDate,
                              onClear: () => setState(() => _dueDate = null),
                            ),
                          ),
                        ],
                      ),
                      divider,
                      _buildTermsField(isUrdu, fontFamily),
                    ],
                  ),

                  _buildContractDocumentsSection(isUrdu, fontFamily),
                  _buildSummary(isUrdu, fontFamily),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: SafeArea(
            child: widget.contractToEdit == null
                ? Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          text: isUrdu ? 'ٹھیکہ لیا' : 'Take Contract',
                          icon: PhosphorIcons.arrowDownLeft(),
                          color: AppTheme.incomeColor,
                          size: AppButtonSize.large,
                          isFullWidth: true,
                          isLoading: _isSaving,
                          onPressed: () => _saveWithStatus(isIncoming: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          text: isUrdu ? 'ٹھیکہ دیا' : 'Give Contract',
                          icon: PhosphorIcons.arrowUpRight(),
                          color: AppTheme.expenseColor,
                          size: AppButtonSize.large,
                          isFullWidth: true,
                          isLoading: _isSaving,
                          onPressed: () => _saveWithStatus(isIncoming: false),
                        ),
                      ),
                    ],
                  )
                : AppButton(
                    text: isUrdu ? 'محفوظ کریں' : 'Save Changes',
                    icon: Icons.save_outlined,
                    color: AppTheme.themeColor,
                    size: AppButtonSize.large,
                    isFullWidth: true,
                    isLoading: _isSaving,
                    onPressed: () => _saveWithStatus(
                        isIncoming: widget.contractToEdit!.isIncoming),
                  ),
          ),
        ),
      ),
    );
  }

  // ── سیکشن کارڈ ─────────────────────────────────────────
  Widget _buildSection(
      String title, String? fontFamily, List<Widget> children) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD1D5DB), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: UrduAwareText(
              title,
              style: TextStyle(
                fontFamily: fontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppTheme.themeColor,
              ),
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _buildAmountModeSelector(bool isUrdu, String? fontFamily) {
    final labels = {
      _AmountMode.lumpSum: isUrdu ? 'مقطوع' : 'Lump Sum',
      _AmountMode.byRate: isUrdu ? 'ریٹ کے حساب سے' : 'By Rate',
      _AmountMode.open: isUrdu ? 'بعد میں طے' : 'Open',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Wrap(
        spacing: 8,
        children: [
          for (final entry in labels.entries)
            ChoiceChip(
              label: UrduAwareText(
                entry.value,
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontWeight: FontWeight.w800,
                  color: _mode == entry.key ? Colors.white : AppTheme.darkColor,
                ),
              ),
              selected: _mode == entry.key,
              selectedColor: AppTheme.themeColor,
              showCheckmark: false,
              onSelected: (_) => setState(() => _mode = entry.key),
            ),
        ],
      ),
    );
  }

  Widget _buildMaterialSelector(bool isUrdu, String? fontFamily) {
    final labels = {
      false: isUrdu ? 'صرف مزدوری' : 'Labour Only',
      true: isUrdu ? 'سامان سمیت' : 'With Material',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Wrap(
        spacing: 8,
        children: [
          for (final entry in labels.entries)
            ChoiceChip(
              label: UrduAwareText(
                entry.value,
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontWeight: FontWeight.w800,
                  color: _includesMaterial == entry.key
                      ? Colors.white
                      : AppTheme.darkColor,
                ),
              ),
              selected: _includesMaterial == entry.key,
              selectedColor: AppTheme.themeColor,
              showCheckmark: false,
              onSelected: (_) => setState(() => _includesMaterial = entry.key),
            ),
        ],
      ),
    );
  }

  Widget _buildDateTile({
    required String label,
    required DateTime? date,
    required bool isUrdu,
    required String? fontFamily,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(PhosphorIcons.calendar(),
                size: 20, color: AppTheme.themeColor),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UrduAwareText(
                    label,
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  UrduAwareText(
                    date == null
                        ? (isUrdu ? 'منتخب نہیں' : 'Not set')
                        : Formatters.formatDate(date),
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.darkColor,
                    ),
                  ),
                ],
              ),
            ),
            if (date != null && onClear != null)
              InkWell(
                onTap: onClear,
                child: const Icon(Icons.close,
                    size: 18, color: AppTheme.expenseColor),
              ),
          ],
        ),
      ),
    );
  }

  // ── خلاصہ ──────────────────────────────────────────────
  Widget _buildSummary(bool isUrdu, String? fontFamily) {
    return AnimatedBuilder(
      animation: Listenable.merge([_amountController, _advanceController]),
      builder: (context, _) {
        final total = _total;
        final advance = _parseWhole(_advanceController.text) ?? 0;

        Widget row(String label, String value, {bool bold = false}) {
          final style = TextStyle(
            fontFamily: fontFamily,
            fontSize: bold ? 15 : 13,
            fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
            color: AppTheme.darkColor,
          );
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                UrduAwareText(label, style: style),
                const Spacer(),
                Text(value,
                    textDirection: TextDirection.ltr,
                    style: style.copyWith(fontFamily: null)),
              ],
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.themeColor, width: 1.5),
          ),
          child: Column(
            children: [
              row(
                _isOpenAmount
                    ? (isUrdu ? 'تخمینی رقم' : 'Estimate')
                    : (isUrdu ? 'کل رقم' : 'Total'),
                Formatters.formatAmountWithCurrency(total),
              ),
              row(isUrdu ? 'ایڈوانس' : 'Advance',
                  Formatters.formatAmountWithCurrency(advance)),
              if (_milestones.isNotEmpty)
                row(
                  isUrdu ? 'قسطوں کا کل' : 'Installments',
                  Formatters.formatAmountWithCurrency(
                      _milestones.fold<double>(0, (s, m) => s + m.amount)),
                ),
              if (!_isOpenAmount)
                row(
                  isUrdu ? 'باقی' : 'Remaining',
                  Formatters.formatAmountWithCurrency(
                      total > advance ? total - advance : 0),
                  bold: true,
                ),
            ],
          ),
        );
      },
    );
  }

  // ── آئٹمز سیکشن ─────────────────────────────────────────
  Widget _buildItemsSection(bool isUrdu, String? fontFamily) {
    final total = _items.fold<double>(0, (s, i) => s + i.amount);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(PhosphorIcons.listBullets(),
                  size: 18, color: AppTheme.themeColor),
              const SizedBox(width: 8),
              Expanded(
                child: UrduAwareText(
                  isUrdu
                      ? 'آئٹمز / ریٹ لسٹ (مقدار × ریٹ)'
                      : 'Items / Rate List (Qty × Rate)',
                  style: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
              ),
              if (_items.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.themeColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: UrduAwareText(
                    '${_items.length}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.themeColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_items.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: AppTheme.themeColor.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  Icon(PhosphorIcons.info(),
                      size: 16, color: AppTheme.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: UrduAwareText(
                      isUrdu
                          ? 'کوئی آئٹم نہیں — رقم دستی طور پر درج کریں یا آئٹمز شامل کریں'
                          : 'No items — enter amount manually or add items',
                      style: TextStyle(
                        fontFamily: fontFamily,
                        fontSize: 11.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ..._items.asMap().entries.map((e) {
              final idx = e.key;
              final item = e.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _showItemDialog(item: item, index: idx),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: UrduAwareText(
                                  item.name,
                                  style: TextStyle(
                                    fontFamily: fontFamily,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.darkColor,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () =>
                                    setState(() => _items.removeAt(idx)),
                                child: const Icon(Icons.delete_outline_rounded,
                                    size: 16, color: AppTheme.expenseColor),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              UrduAwareText(
                                '${_fmtNum(item.quantity)} ${item.unit.isNotEmpty ? item.unit : ""} × ${Formatters.formatAmountWithCurrency(item.rate)}',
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
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                  color: AppTheme.themeColor,
                                ),
                              ),
                            ],
                          ),
                          if (item.note.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            UrduAwareText(
                              item.note,
                              style: TextStyle(
                                fontFamily: fontFamily,
                                fontSize: 10.5,
                                color: AppTheme.textSecondary,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          if (_items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.themeColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    UrduAwareText(
                      isUrdu ? 'آئٹمز کا کل:' : 'Items total:',
                      style: TextStyle(
                        fontFamily: fontFamily,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: AppTheme.darkColor,
                      ),
                    ),
                    const Spacer(),
                    UrduAwareText(
                      Formatters.formatAmountWithCurrency(total),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.themeColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          InkWell(
            onTap: () => _showItemDialog(),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: AppTheme.themeColor.withValues(alpha: 0.5),
                    style: BorderStyle.solid),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(PhosphorIcons.plusCircle(),
                      size: 18, color: AppTheme.themeColor),
                  const SizedBox(width: 6),
                  UrduAwareText(
                    isUrdu ? '+ نیا آئٹم شامل کریں' : '+ Add Item',
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.themeColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── سنگ میل سیکشن ──────────────────────────────────────
  Widget _buildMilestonesSection(bool isUrdu, String? fontFamily) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(PhosphorIcons.flag(), size: 18, color: AppTheme.themeColor),
              const SizedBox(width: 8),
              Expanded(
                child: UrduAwareText(
                  isUrdu ? 'قسطیں / کام کے مراحل' : 'Installments / Milestones',
                  style: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
              ),
              if (_milestones.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.incomeColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: UrduAwareText(
                    '${_milestones.where((m) => m.isCompleted).length}/${_milestones.length}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.incomeColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ..._milestones.asMap().entries.map((e) {
            final idx = e.key;
            final m = e.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _showMilestoneDialog(milestone: m, index: idx),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: m.isCompleted
                          ? AppTheme.incomeColor.withValues(alpha: 0.08)
                          : const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: m.isCompleted
                            ? AppTheme.incomeColor.withValues(alpha: 0.3)
                            : const Color(0xFFE5E7EB),
                      ),
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _milestones[idx] = m.copyWith(
                                isCompleted: !m.isCompleted,
                                completedAt:
                                    !m.isCompleted ? DateTime.now() : null,
                                clearCompletedAt: m.isCompleted,
                              );
                            });
                          },
                          child: Icon(
                            m.isCompleted
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 20,
                            color: m.isCompleted
                                ? AppTheme.incomeColor
                                : AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              UrduAwareText(
                                m.title,
                                style: TextStyle(
                                  fontFamily: fontFamily,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.darkColor,
                                  decoration: m.isCompleted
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
                        if (m.amount > 0) ...[
                          Text(
                            Formatters.formatAmountWithCurrency(m.amount),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.themeColor,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        GestureDetector(
                          onTap: () =>
                              setState(() => _milestones.removeAt(idx)),
                          child: const Icon(Icons.close,
                              size: 16, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
          if (!_isOpenAmount) ...[
            UrduAwareText(
              isUrdu ? 'تیار قسطیں' : 'Ready Installments',
              style: TextStyle(
                fontFamily: fontFamily,
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final count in const [2, 3])
                  ActionChip(
                    label: UrduAwareText(
                      count == 2
                          ? (isUrdu ? 'دو قسطیں' : '2 Installments')
                          : (isUrdu ? 'تین قسطیں' : '3 Installments'),
                      style: TextStyle(
                        fontFamily: fontFamily,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.themeColor,
                      ),
                    ),
                    onPressed: () => _applyReadyInstallments(count),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          InkWell(
            onTap: () => _showMilestoneDialog(),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: AppTheme.themeColor.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(PhosphorIcons.plusCircle(),
                      size: 16, color: AppTheme.themeColor),
                  const SizedBox(width: 6),
                  UrduAwareText(
                    isUrdu ? '+ نیا مرحلہ شامل کریں' : '+ Add Milestone',
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.themeColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── شرائط و ضوابط ──────────────────────────────────────
  Widget _buildTermsField(bool isUrdu, String? fontFamily) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(PhosphorIcons.scroll(),
                  size: 18, color: AppTheme.themeColor),
              const SizedBox(width: 8),
              UrduAwareText(
                isUrdu
                    ? 'شرائط و ضوابط (اختیاری)'
                    : 'Terms & Conditions (Optional)',
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _termsController,
            minLines: 2,
            maxLines: 5,
            style: TextStyle(
              fontFamily: fontFamily,
              fontSize: 12.5,
              color: AppTheme.darkColor,
            ),
            decoration: InputDecoration(
              hintText: isUrdu
                  ? 'مثلاً: وارنٹی 6 ماہ، ادائیگی 3 اقساط میں، وغیرہ…'
                  : 'e.g. 6-month warranty, payment in 3 installments…',
              hintStyle: TextStyle(
                fontFamily: fontFamily,
                fontSize: 11.5,
                color: AppTheme.textSecondary,
              ),
              filled: true,
              fillColor: const Color(0xFFF9FAFB),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide:
                    const BorderSide(color: AppTheme.themeColor, width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── پارٹی سلیکشن ───────────────────────────────────────
  Widget _buildPartySelectionArea(
    bool isUrdu,
    String? fontFamily, {
    required bool allowPartyChange,
  }) {
    if (_selectedParty != null) {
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
              key: ValueKey('contract_party_${_selectedParty!.id}'),
              party: _selectedParty!,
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
                  if (allowPartyChange) ...[
                    TextButton.icon(
                      onPressed: _pickPartyFromBottomSheet,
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
                          _selectedParty = null;
                          _partyNameController.clear();
                        });
                      },
                    ),
                  ] else
                    Expanded(
                      child: UrduAwareText(
                        isUrdu
                            ? 'قسط درج ہونے کے بعد پارٹی تبدیل نہیں ہو سکتی'
                            : 'Party locked after installments',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return InkWell(
      onTap: _pickPartyFromBottomSheet,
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
                        ? 'پارٹی / کلائنٹ منتخب کریں'
                        : 'Select Party / Client',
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

  Future<void> _pickPartyFromBottomSheet() async {
    final result = await showCustomerPickerSheet(context);
    if (result != null && result.account != null) {
      setState(() {
        _selectedParty = result.account;
        _partyNameController.text = result.account!.name;
      });
    }
  }

  // ── دستاویزات سیکشن (موجودہ) ──────────────────────────
  Widget _buildContractDocumentsSection(bool isUrdu, String? fontFamily) {
    final totalCount = _documents.length + _pendingDocuments.length;
    final maxCount = ContractDocumentService.maxDocumentsPerContract;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD1D5DB), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppTheme.themeColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(PhosphorIcons.camera(),
                    size: 18, color: AppTheme.themeColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: UrduAwareText(
                  isUrdu
                      ? 'معاہدہ / اسٹامپ پیپر کی تصاویر'
                      : 'Contract / Stamp Paper Pictures',
                  style: TextStyle(
                    fontFamily: fontFamily,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: AppTheme.darkColor,
                  ),
                ),
              ),
              if (totalCount > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.themeColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$totalCount/$maxCount',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.themeColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 80,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                ..._documents.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final doc = entry.value;
                  final url = _documentUrls[doc.id];
                  return Container(
                    margin: const EdgeInsets.only(right: 8),
                    width: 80,
                    height: 80,
                    child: Stack(
                      children: [
                        GestureDetector(
                          onTap: () {
                            final paths = _getAllImagePaths();
                            if (paths.isNotEmpty) {
                              final pIdx = url != null && url.isNotEmpty
                                  ? paths.indexOf(url)
                                  : 0;
                              openFullScreenImageGallery(
                                context,
                                paths,
                                initialIndex: pIdx >= 0 ? pIdx : 0,
                              );
                            }
                          },
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: url != null && url.isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: url,
                                    width: 80,
                                    height: 80,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => Container(
                                      color: Colors.grey[200],
                                      child: const Icon(Icons.broken_image,
                                          color: Colors.grey),
                                    ),
                                  )
                                : FutureBuilder<Uint8List>(
                                    future: ContractDocumentService()
                                        .loadImage(doc),
                                    builder: (context, snapshot) {
                                      if (snapshot.hasData) {
                                        return Image.memory(
                                          snapshot.data!,
                                          width: 80,
                                          height: 80,
                                          fit: BoxFit.cover,
                                        );
                                      }
                                      return Container(
                                        color: Colors.grey[200],
                                        child: const Center(
                                          child: SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ),
                        Positioned(
                          bottom: 4,
                          left: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: idx == 0
                                  ? AppTheme.themeColor
                                  : Colors.black54,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              idx == 0
                                  ? (isUrdu ? 'اصل' : 'Main')
                                  : (isUrdu ? 'کلاؤڈ' : 'Cloud'),
                              style: const TextStyle(
                                fontSize: 8.5,
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 3,
                          right: 3,
                          child: GestureDetector(
                            onTap: _isSaving
                                ? null
                                : () => _confirmRemoveDocument(doc, isUrdu),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Color(0xB3000000),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close,
                                  color: Colors.white, size: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                ..._pendingDocuments.asMap().entries.map((entry) {
                  final pendingIdx = entry.key;
                  final file = entry.value;
                  final overallIdx = _documents.length + pendingIdx;
                  return Container(
                    margin: const EdgeInsets.only(right: 8),
                    width: 80,
                    height: 80,
                    child: Stack(
                      children: [
                        GestureDetector(
                          onTap: () {
                            final paths = _getAllImagePaths();
                            if (paths.isNotEmpty) {
                              final pIdx = paths.indexOf(file.path);
                              openFullScreenImageGallery(
                                context,
                                paths,
                                initialIndex: pIdx >= 0 ? pIdx : 0,
                              );
                            }
                          },
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(File(file.path),
                                width: 80, height: 80, fit: BoxFit.cover),
                          ),
                        ),
                        Positioned(
                          bottom: 4,
                          left: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: overallIdx == 0
                                  ? AppTheme.themeColor
                                  : const Color(0xFF10B981),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              overallIdx == 0
                                  ? (isUrdu ? 'اصل' : 'Main')
                                  : (isUrdu ? 'نیا' : 'New'),
                              style: const TextStyle(
                                fontSize: 8.5,
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 3,
                          right: 3,
                          child: GestureDetector(
                            onTap: _isSaving
                                ? null
                                : () => setState(
                                    () => _pendingDocuments.remove(file)),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Color(0xB3000000),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close,
                                  color: Colors.white, size: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                if (totalCount < maxCount)
                  GestureDetector(
                    onTap: _isSaving
                        ? null
                        : () => _showImageSourcePicker(isUrdu, fontFamily),
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.themeColor.withValues(alpha: 0.4),
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(PhosphorIcons.plusCircle(),
                              size: 22, color: AppTheme.themeColor),
                          const SizedBox(height: 4),
                          UrduAwareText(
                            isUrdu ? '+ شامل کریں' : '+ Add',
                            style: TextStyle(
                              fontFamily: fontFamily,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.themeColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showImageSourcePicker(bool isUrdu, String? fontFamily) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              UrduAwareText(
                isUrdu ? 'تصویر کا ذریعہ' : 'Select Image Source',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  fontFamily: fontFamily,
                  color: AppTheme.darkColor,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading:
                    Icon(PhosphorIcons.camera(), color: AppTheme.themeColor),
                title: UrduAwareText(
                  isUrdu ? 'کیمرے سے تصویر' : 'Take a Photo',
                  style: TextStyle(fontFamily: fontFamily, fontSize: 13.5),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _pickContractImages(ImageSource.camera);
                },
              ),
              ListTile(
                leading:
                    Icon(PhosphorIcons.images(), color: AppTheme.themeColor),
                title: UrduAwareText(
                  isUrdu ? 'گیلری سے منتخب' : 'Choose from Gallery',
                  style: TextStyle(fontFamily: fontFamily, fontSize: 13.5),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _pickContractImages(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmRemoveDocument(
      ContractDocument document, bool isUrdu) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: UrduAwareText(isUrdu ? 'تصویر ہٹائیں؟' : 'Remove image?'),
        content: UrduAwareText(
          isUrdu
              ? 'محفوظ کرنے پر یہ تصویر کلاؤڈ سے حذف ہو جائے گی۔'
              : 'Saving will delete this image from cloud.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: UrduAwareText(isUrdu ? 'ہٹائیں' : 'Remove',
                style: const TextStyle(color: AppTheme.expenseColor)),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() => _documents.remove(document));
    }
  }

  // ── ہیلپرز ─────────────────────────────────────────────
  Widget _buildProfileStyleField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? fontFamily,
    bool isNumber = false,
    bool isPhone = false,
    bool readOnly = false,
    int maxLines = 1,
    String? suffix,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      readOnly: readOnly,
      keyboardType: isPhone
          ? TextInputType.phone
          : (isNumber ? TextInputType.number : TextInputType.text),
      inputFormatters:
          isNumber ? [FilteringTextInputFormatter.digitsOnly] : null,
      validator: validator,
      onChanged: isPhone
          ? (val) {
              if (val.length >= 10) {
                final formatted = Formatters.formatPhoneNumber(val);
                if (formatted != val && formatted.isNotEmpty) {
                  controller.value = TextEditingValue(
                    text: formatted,
                    selection:
                        TextSelection.collapsed(offset: formatted.length),
                  );
                }
              }
            }
          : null,
      style: TextStyle(
        fontFamily: (isPhone || isNumber) ? null : fontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: readOnly ? AppTheme.textSecondary : AppTheme.darkColor,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: AppTheme.textSecondary,
        ),
        prefixIcon: Icon(icon, color: AppTheme.themeColor),
        suffixIcon: readOnly
            ? Icon(Icons.lock_outline, size: 16, color: AppTheme.textSecondary)
            : (suffix != null
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: UrduAwareText(
                      suffix,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  )
                : null),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }

  Widget _dialogField(TextEditingController controller, String label,
      {String? fontFamily, bool isNumber = false}) {
    return TextField(
      controller: controller,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      inputFormatters:
          isNumber ? [FilteringTextInputFormatter.digitsOnly] : null,
      style: TextStyle(
          fontFamily: fontFamily, color: AppTheme.darkColor, fontSize: 13.5),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
            fontFamily: fontFamily,
            color: AppTheme.textSecondary,
            fontSize: 12.5),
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

  String _fmtNum(double v) => v.round().toString();
}
