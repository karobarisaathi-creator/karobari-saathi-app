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
  _CategoriesManagementScreenState createState() =>
      _CategoriesManagementScreenState();
}

class _CategoriesManagementScreenState
    extends State<CategoriesManagementScreen> {
  late List<String> _categories;
  late List<String> _originalCategories;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  void _loadCategories() {
    // پرانے سابقے (INC: / EXP:) صاف کریں
    _originalCategories = widget.categories
        .map((c) {
      if (c.startsWith('INC:')) return c.substring(4);
      if (c.startsWith('EXP:')) return c.substring(4);
      return c;
    })
        .toSet()
        .toList();

    _categories = List.from(_originalCategories);

    // اگر خالی ہو تو ڈیفالٹ
    if (_categories.isEmpty && widget.useDefaultCategories) {
      _categories = ProfessionsConfig.defaultCategories(
        widget.categoryType,
        isUrdu: widget.isUrdu,
      );
      _originalCategories = List.from(_categories);
    }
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
                  widget.isUrdu
                      ? 'زمرہ استعمال ہو رہا ہے'
                      : 'Category in use',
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

  // ═══════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final fontFamily = widget.isUrdu ? 'NooriNastaleeq' : null;
    final fontWeight = widget.isUrdu ? FontWeight.bold : FontWeight.normal;

    // تبدیلی کا پتہ لگائیں
    final bool hasChanges = !_listEquals(_categories, _originalCategories);

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: ScreenAppBar(
        title: widget.title ?? (widget.isUrdu ? 'زمرے' : 'Categories'),
        isUrdu: widget.isUrdu,
        actions: [
          IconButton(
            tooltip: widget.isUrdu ? 'محفوظ کریں' : 'Save categories',
            onPressed: (_isSaving || !hasChanges) ? null : _saveCategories,
            icon: _isSaving
                ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
                : Icon(
              Icons.check,
              color: hasChanges
                  ? AppTheme.themeColor
                  : AppTheme.textSecondary,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // انفو باکس
          Padding(
            padding: const EdgeInsets.all(16),
            child: Container(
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
          ),

          // کاؤنٹ بیج
          if (_categories.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  UrduAwareText(
                    widget.isUrdu
                        ? 'کل ${_categories.length} زمرے'
                        : '${_categories.length} categories',
                    style: TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 11.5,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (hasChanges) ...[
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
            ),

          const SizedBox(height: 8),

          // لسٹ
          Expanded(
            child: _categories.isEmpty
                ? _buildEmptyState(fontFamily)
                : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: _categories.length,
              itemBuilder: (context, index) {
                final cat = _categories[index];
                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: const Color(0xFFE5E7EB), width: 1),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 5)
                    ],
                  ),
                  child: ListTile(
                    contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16),
                    title: UrduAwareText(cat,
                        style: TextStyle(
                            fontFamily: fontFamily,
                            fontWeight: fontWeight,
                            fontSize: 15)),
                    trailing: IconButton(
                      icon: const Icon(Icons.remove_circle_outline,
                          color: Colors.red, size: 20),
                      onPressed: () async {
                        final confirmed =
                        await _confirmDeleteCategory(cat);
                        if (confirmed && mounted) {
                          setState(() => _categories.removeAt(index));
                        }
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'categoryAdd',
        onPressed: _showAddCategoryDialog,
        backgroundColor: AppTheme.darkColor,
        icon: const Icon(Icons.add, color: Colors.white),
        label: UrduAwareText(widget.isUrdu ? 'نیا زمرہ' : 'Add Category',
            style: TextStyle(fontFamily: fontFamily, color: Colors.white)),
      ),
    );
  }

  Widget _buildEmptyState(String? fontFamily) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppTheme.themeColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(Icons.category_outlined,
                size: 32, color: AppTheme.themeColor),
          ),
          const SizedBox(height: 14),
          UrduAwareText(
            widget.isUrdu ? 'کوئی زمرہ نہیں' : 'No categories yet',
            style: TextStyle(
              fontFamily: fontFamily,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          UrduAwareText(
            widget.isUrdu
                ? 'نیا زمرہ شامل کرنے کے لیے نیچے بٹن دبائیں'
                : 'Tap the button below to add a category',
            style: TextStyle(
              fontFamily: fontFamily,
              color: AppTheme.textSecondary,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // نیا زمرہ ڈائلاگ
  // ═══════════════════════════════════════════════════════════
  void _showAddCategoryDialog() {
    final TextEditingController controller = TextEditingController();
    final fontFamily = widget.isUrdu ? 'NooriNastaleeq' : null;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: UrduAwareText(widget.isUrdu ? 'نیا زمرہ' : 'New Category',
            style: TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.bold)),
        content: TextField(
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
            _handleAddCategory(dialogContext, controller, fontFamily);
          },
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: UrduAwareText(widget.isUrdu ? 'منسوخ' : 'Cancel')),
          ElevatedButton(
            onPressed: () =>
                _handleAddCategory(dialogContext, controller, fontFamily),
            style:
            ElevatedButton.styleFrom(backgroundColor: AppTheme.darkColor),
            child: UrduAwareText(
              widget.isUrdu ? 'شامل کریں' : 'Add',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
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
      String? fontFamily,
      ) {
    final name = controller.text.trim();
    if (name.isEmpty) return;

    if (_categories.any(
            (category) => category.trim().toLowerCase() == name.toLowerCase())) {
      AppToast.error(
        context,
        widget.isUrdu
            ? 'یہ زمرہ پہلے سے موجود ہے'
            : 'This category already exists',
      );
      return;
    }

    setState(() => _categories.add(name));
    Navigator.pop(dialogContext);
  }

  // ═══════════════════════════════════════════════════════════
  // محفوظ کریں (حذف شدہ کی تصدیق کے ساتھ)
  // ═══════════════════════════════════════════════════════════
  Future<void> _saveCategories() async {
    // حذف شدہ زمروں کی جانچ
    final removed = _originalCategories
        .where((c) => !_categories.contains(c))
        .toList();

    if (removed.isNotEmpty && widget.professionId != null) {
      // چیک کریں کہ حذف شدہ زمرے استعمال ہو رہے ہیں یا نہیں
      final usedRemoved = <String, int>{};
      for (final cat in removed) {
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
      await widget.onCategoriesUpdated(_categories);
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