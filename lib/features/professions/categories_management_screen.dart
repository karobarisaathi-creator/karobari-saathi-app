// lib/features/professions/categories_management_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/config/professions_config.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/theme/app_theme.dart';

class CategoriesManagementScreen extends StatefulWidget {
  final List<String> categories;
  final bool isUrdu;
  final ProfessionCategory categoryType;
  final Future<void> Function(List<String>) onCategoriesUpdated;
  final String? title;
  final String? description;
  final bool useDefaultCategories;

  /// ✨ نیا: اگر پیشے کا id دیا جائے تو ہر زمرے کا استعمال چیک ہو سکتا ہے
  final String? professionId;

  const CategoriesManagementScreen({
    super.key,
    required this.categories,
    required this.isUrdu,
    required this.categoryType,
    required this.onCategoriesUpdated,
    this.title,
    this.description,
    this.useDefaultCategories = true,
    this.professionId,
  });

  @override
  State<CategoriesManagementScreen> createState() =>
      _CategoriesManagementScreenState();
}

class _CategoriesManagementScreenState
    extends State<CategoriesManagementScreen> {
  final List<String> _incomeCategories = [];
  final List<String> _expenseCategories = [];
  late List<String> _originalIncomeCategories;
  late List<String> _originalExpenseCategories;
  bool _isSaving = false;

  static const List<Color> _incomeShades = [
    Color(0xFF059669), // Emerald 600
    Color(0xFF10B981), // Emerald 500
    Color(0xFF047857), // Emerald 700
    Color(0xFF16A34A), // Green 600
    Color(0xFF0D9488), // Teal 600
    Color(0xFF15803D), // Green 700
    Color(0xFF065F46), // Emerald 800
    Color(0xFF14B8A6), // Teal 500
  ];

  static const List<Color> _expenseShades = [
    Color(0xFFDC2626), // Red 600
    Color(0xFFEF4444), // Red 500
    Color(0xFFB91C1C), // Red 700
    Color(0xFFE11D48), // Rose 600
    Color(0xFFEA580C), // Orange-Red 600
    Color(0xFFBE123C), // Rose 700
    Color(0xFF991B1B), // Red 800
    Color(0xFFF43F5E), // Rose 500
  ];

  Color _getIncomeCategoryColor(int index) {
    return _incomeShades[index % _incomeShades.length];
  }

  Color _getExpenseCategoryColor(int index) {
    return _expenseShades[index % _expenseShades.length];
  }

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  void _loadCategories() {
    _incomeCategories.clear();
    _expenseCategories.clear();

    final List<String> rawCats = widget.categories;

    for (final raw in rawCats) {
      bool isInc = raw.startsWith('INC:');
      bool isExp = raw.startsWith('EXP:');
      var clean = raw;
      if (isInc) clean = clean.substring(4);
      if (isExp) clean = clean.substring(4);
      clean = clean.trim();
      if (clean.isEmpty) continue;

      if (isInc) {
        if (!_incomeCategories.contains(clean)) _incomeCategories.add(clean);
      } else if (isExp) {
        if (!_expenseCategories.contains(clean)) _expenseCategories.add(clean);
      } else {
        final lower = clean.toLowerCase();
        if (lower.contains('آمدنی') ||
            lower.contains('فروخت') ||
            lower.contains('income') ||
            lower.contains('sales') ||
            lower.contains('revenue')) {
          if (!_incomeCategories.contains(clean)) _incomeCategories.add(clean);
        } else {
          if (!_expenseCategories.contains(clean)) _expenseCategories.add(clean);
        }
      }
    }

    if (_incomeCategories.isEmpty &&
        _expenseCategories.isEmpty &&
        widget.useDefaultCategories) {
      final defaults = ProfessionsConfig.defaultCategories(
        widget.categoryType,
        isUrdu: widget.isUrdu,
      );
      for (final cat in defaults) {
        final lower = cat.toLowerCase();
        if (lower.contains('آمدنی') ||
            lower.contains('فروخت') ||
            lower.contains('income') ||
            lower.contains('sales') ||
            lower.contains('revenue')) {
          if (!_incomeCategories.contains(cat)) _incomeCategories.add(cat);
        } else {
          if (!_expenseCategories.contains(cat)) _expenseCategories.add(cat);
        }
      }
    }

    _originalIncomeCategories = List.from(_incomeCategories);
    _originalExpenseCategories = List.from(_expenseCategories);
  }

  // ═══════════════════════════════════════════════════════════
  // استعمال چیک
  // ═══════════════════════════════════════════════════════════
  Future<int> _countUsages(String categoryName) async {
    if (widget.professionId == null) return 0;
    try {
      final db = Provider.of<DatabaseService>(context, listen: false);
      return db.transactions
          .where((t) =>
              t.professionId == widget.professionId &&
              _cleanCategory(t.category) == categoryName)
          .length;
    } catch (_) {
      return 0;
    }
  }

  String _cleanCategory(String cat) {
    var c = cat;
    if (c.startsWith('INC:')) c = c.substring(4);
    if (c.startsWith('EXP:')) c = c.substring(4);
    return c;
  }

  // ═══════════════════════════════════════════════════════════
  // حذف کی تصدیق (استعمال کے ساتھ)
  // ═══════════════════════════════════════════════════════════
  Future<bool> _confirmDeleteCategory(String categoryName) async {
    final usageCount = await _countUsages(categoryName);

    if (!mounted) return false;

    if (usageCount > 0) {
      // استعمال میں ہے — سخت انتباہ
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(PhosphorIcons.warning(PhosphorIconsStyle.fill),
                  color: AppTheme.expenseColor, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: UrduAwareText(
                  widget.isUrdu ? 'زمرہ استعمال ہو رہا ہے' : 'Category in use',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UrduAwareText(
                widget.isUrdu
                    ? 'یہ زمرہ ($categoryName) $usageCount ٹرانزیکشنز میں استعمال ہو رہا ہے۔'
                    : 'This category ($categoryName) is used in $usageCount transactions.',
                style: const TextStyle(fontSize: 13, height: 1.6),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.expenseColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(PhosphorIcons.info(),
                        size: 16, color: AppTheme.expenseColor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: UrduAwareText(
                        widget.isUrdu
                            ? 'حذف کرنے سے وہ ٹرانزیکشنز زمرہ کے بغیر ہو جائیں گی۔'
                            : 'Deleting will leave those transactions without a category.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.expenseColor,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: UrduAwareText(widget.isUrdu ? 'منسوخ' : 'Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: UrduAwareText(
                widget.isUrdu ? 'پھر بھی حذف' : 'Delete anyway',
                style: const TextStyle(
                    color: AppTheme.expenseColor,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
      return confirmed == true;
    } else {
      // سادہ تصدیق
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: UrduAwareText(
            widget.isUrdu ? 'زمرہ حذف کریں؟' : 'Delete category?',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          content: UrduAwareText(
            widget.isUrdu
                ? 'کیا آپ واقعی "$categoryName" حذف کرنا چاہتے ہیں؟'
                : 'Are you sure you want to delete "$categoryName"?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: UrduAwareText(widget.isUrdu ? 'منسوخ' : 'Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: UrduAwareText(
                widget.isUrdu ? 'حذف' : 'Delete',
                style: const TextStyle(
                    color: AppTheme.expenseColor,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
      return confirmed == true;
    }
  }

  bool get _hasChanges {
    return !_listEquals(_incomeCategories, _originalIncomeCategories) ||
        !_listEquals(_expenseCategories, _originalExpenseCategories);
  }

  // ═══════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final fontFamily = widget.isUrdu ? 'NooriNastaleeq' : null;
    final fontWeight = widget.isUrdu ? FontWeight.bold : FontWeight.normal;
    final totalCategories = _incomeCategories.length + _expenseCategories.length;

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: ScreenAppBar(
        title: widget.title ?? (widget.isUrdu ? 'زمرے' : 'Categories'),
        isUrdu: widget.isUrdu,
        actions: [
          IconButton(
            tooltip: widget.isUrdu ? 'محفوظ کریں' : 'Save categories',
            onPressed: (_isSaving || !_hasChanges) ? null : _saveCategories,
            icon: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    Icons.check,
                    color: _hasChanges
                        ? AppTheme.themeColor
                        : AppTheme.textSecondary,
                  ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // انفو باکس
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.themeColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline,
                      color: AppTheme.themeColor, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: UrduAwareText(
                      widget.description ??
                          (widget.isUrdu
                              ? 'یہ زمرے آپ کے پیشے کے لین دین میں استعمال ہوں گے۔'
                              : 'These categories will be used in your profession transactions.'),
                      style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.themeColor,
                          fontFamily: fontFamily,
                          fontWeight: fontWeight),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // کاؤنٹ بیج
            if (totalCategories > 0)
              Row(
                children: [
                  UrduAwareText(
                    widget.isUrdu
                        ? 'کل $totalCategories زمرے'
                        : '$totalCategories categories',
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 11.5,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_hasChanges) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.incomeColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: UrduAwareText(
                        widget.isUrdu ? 'تبدیلیاں' : 'Changes',
                        style: const TextStyle(
                          fontFamily: null,
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.incomeColor,
                        ),
                      ),
                    ),
                  ],
                ],
              ),

            const SizedBox(height: 14),

            // 1. آمدنی کے زمرے (Income Categories Section)
            _buildCategorySection(
              title: widget.isUrdu ? 'آمدنی کے زمرے' : 'Income Categories',
              icon: PhosphorIcons.arrowDownLeft(),
              color: AppTheme.incomeColor,
              categories: _incomeCategories,
              isIncome: true,
              fontFamily: fontFamily,
              fontWeight: fontWeight,
            ),

            const SizedBox(height: 16),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            const SizedBox(height: 16),

            // 2. اخراجات کے زمرے (Expense Categories Section)
            _buildCategorySection(
              title: widget.isUrdu ? 'اخراجات کے زمرے' : 'Expense Categories',
              icon: PhosphorIcons.arrowUpRight(),
              color: AppTheme.expenseColor,
              categories: _expenseCategories,
              isIncome: false,
              fontFamily: fontFamily,
              fontWeight: fontWeight,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategorySection({
    required String title,
    required IconData icon,
    required Color color,
    required List<String> categories,
    required bool isIncome,
    required String? fontFamily,
    required FontWeight fontWeight,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: UrduAwareText(
                '$title (${categories.length})',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: color,
                  fontFamily: fontFamily,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => _showAddCategoryDialog(defaultIsIncome: isIncome),
              icon: Icon(Icons.add, size: 16, color: color),
              label: UrduAwareText(
                widget.isUrdu ? 'نیا' : 'Add',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: color,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (categories.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.15)),
            ),
            child: Center(
              child: UrduAwareText(
                widget.isUrdu
                    ? 'کوئی زمرہ شامل نہیں ہوا'
                    : 'No categories added yet',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: categories.length,
            itemBuilder: (context, index) {
              final cat = categories[index];
              final itemColor = isIncome
                  ? _getIncomeCategoryColor(index)
                  : _getExpenseCategoryColor(index);

              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: itemColor.withValues(alpha: 0.3),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: itemColor.withValues(alpha: 0.04),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    )
                  ],
                ),
                child: ListTile(
                  dense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  leading: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: itemColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      isIncome
                          ? PhosphorIcons.arrowDownLeft()
                          : PhosphorIcons.arrowUpRight(),
                      size: 14,
                      color: itemColor,
                    ),
                  ),
                  title: UrduAwareText(
                    cat,
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: AppTheme.darkColor,
                    ),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.remove_circle_outline,
                        color: Colors.red, size: 18),
                    onPressed: () async {
                      final confirmed = await _confirmDeleteCategory(cat);
                      if (confirmed && mounted) {
                        setState(() {
                          categories.removeAt(index);
                        });
                      }
                    },
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // نیا زمرہ ڈائلاگ
  // ═══════════════════════════════════════════════════════════
  void _showAddCategoryDialog({bool defaultIsIncome = false}) {
    final TextEditingController controller = TextEditingController();
    final fontFamily = widget.isUrdu ? 'NooriNastaleeq' : null;
    bool isIncome = defaultIsIncome;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: UrduAwareText(
            widget.isUrdu ? 'نیا زمرہ شامل کریں' : 'Add New Category',
            style: TextStyle(
                fontFamily: fontFamily, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Type Selector Chips (Income vs Expense)
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setDialogState(() => isIncome = true),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: isIncome
                              ? AppTheme.incomeColor
                              : AppTheme.incomeColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.incomeColor),
                        ),
                        alignment: Alignment.center,
                        child: UrduAwareText(
                          widget.isUrdu ? 'آمدنی' : 'Income',
                          style: TextStyle(
                            fontFamily: fontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isIncome
                                ? Colors.white
                                : AppTheme.incomeColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () => setDialogState(() => isIncome = false),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: !isIncome
                              ? AppTheme.expenseColor
                              : AppTheme.expenseColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.expenseColor),
                        ),
                        alignment: Alignment.center,
                        child: UrduAwareText(
                          widget.isUrdu ? 'خرچ' : 'Expense',
                          style: TextStyle(
                            fontFamily: fontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: !isIncome
                                ? Colors.white
                                : AppTheme.expenseColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                style: TextStyle(fontFamily: fontFamily),
                decoration: InputDecoration(
                  hintText: widget.isUrdu
                      ? 'زمرہ کا نام لکھیں...'
                      : 'Enter category name...',
                  hintStyle: TextStyle(fontFamily: fontFamily, fontSize: 13),
                  border: const OutlineInputBorder(),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
                onSubmitted: (value) {
                  _handleAddCategory(
                      dialogContext, controller, isIncome, fontFamily);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: UrduAwareText(widget.isUrdu ? 'منسوخ' : 'Cancel')),
            ElevatedButton(
              onPressed: () => _handleAddCategory(
                  dialogContext, controller, isIncome, fontFamily),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    isIncome ? AppTheme.incomeColor : AppTheme.expenseColor,
              ),
              child: UrduAwareText(
                widget.isUrdu ? 'شامل کریں' : 'Add',
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future.delayed(const Duration(milliseconds: 500), () {
        controller.dispose();
      });
    });
  }

  void _handleAddCategory(
    BuildContext dialogContext,
    TextEditingController controller,
    bool isIncome,
    String? fontFamily,
  ) {
    final name = controller.text.trim();
    if (name.isEmpty) return;

    final targetList = isIncome ? _incomeCategories : _expenseCategories;

    if (targetList
        .any((c) => c.trim().toLowerCase() == name.toLowerCase())) {
      AppToast.error(
        context,
        widget.isUrdu
            ? 'یہ زمرہ پہلے سے موجود ہے'
            : 'This category already exists',
      );
      return;
    }

    setState(() {
      targetList.add(name);
    });
    Navigator.pop(dialogContext);
  }

  // ═══════════════════════════════════════════════════════════
  // محفوظ کریں (حذف شدہ کی تصدیق کے ساتھ)
  // ═══════════════════════════════════════════════════════════
  Future<void> _saveCategories() async {
    final List<String> finalCategories = [
      ..._incomeCategories.map((c) => 'INC:$c'),
      ..._expenseCategories.map((c) => 'EXP:$c'),
    ];

    final removedClean = <String>[];
    for (final orig in _originalIncomeCategories) {
      if (!_incomeCategories.contains(orig)) removedClean.add(orig);
    }
    for (final orig in _originalExpenseCategories) {
      if (!_expenseCategories.contains(orig)) removedClean.add(orig);
    }

    if (removedClean.isNotEmpty && widget.professionId != null) {
      // چیک کریں کہ حذف شدہ زمرے استعمال ہو رہے ہیں یا نہیں
      final usedRemoved = <String, int>{};
      for (final cat in removedClean) {
        final count = await _countUsages(cat);
        if (count > 0) usedRemoved[cat] = count;
      }

      if (usedRemoved.isNotEmpty && mounted) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Icon(PhosphorIcons.warning(PhosphorIconsStyle.fill),
                    color: AppTheme.expenseColor, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: UrduAwareText(
                    widget.isUrdu
                        ? 'کچھ زمرے ابھی بھی استعمال میں ہیں'
                        : 'Some categories are still in use',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UrduAwareText(
                  widget.isUrdu
                      ? 'یہ زمرے حذف کرنے سے متعلقہ ٹرانزیکشنز زمرہ کے بغیر ہو جائیں گی:'
                      : 'Deleting these categories will leave related transactions without a category:',
                  style: const TextStyle(fontSize: 12.5, height: 1.6),
                ),
                const SizedBox(height: 10),
                ...usedRemoved.entries.map((e) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Icon(PhosphorIcons.dot(),
                              size: 14, color: AppTheme.expenseColor),
                          const SizedBox(width: 4),
                          Expanded(
                            child: UrduAwareText(
                              '${e.key} — ${e.value} ${widget.isUrdu ? "ٹرانزیکشنز" : "transactions"}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.darkColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: UrduAwareText(widget.isUrdu ? 'منسوخ' : 'Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: UrduAwareText(
                  widget.isUrdu ? 'پھر بھی محفوظ' : 'Save anyway',
                  style: const TextStyle(
                      color: AppTheme.expenseColor,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        );

        if (confirmed != true) return;
      }
    }

    if (!mounted) return;

    setState(() => _isSaving = true);
    try {
      await widget.onCategoriesUpdated(finalCategories);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      AppToast.error(
        context,
        widget.isUrdu ? 'زمرے محفوظ نہیں ہو سکے' : 'Could not save categories',
        subtitle: error.toString(),
      );
    }
  }

  // ═══════════════════════════════════════════════════════════
  // Helper: list equality
  // ═══════════════════════════════════════════════════════════
  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
