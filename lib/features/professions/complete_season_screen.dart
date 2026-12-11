// lib/features/professions/complete_season_screen.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/config/professions_config.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/app_button.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/widgets/screen_app_bar.dart';
import 'package:account_app/core/widgets/image_selector_field.dart';
import 'package:account_app/core/utils/formatters.dart';

class CompleteSeasonScreen extends StatefulWidget {
  final Profession season;
  final bool isEditingDetails;

  const CompleteSeasonScreen({
    super.key,
    required this.season,
    this.isEditingDetails = false,
  });

  @override
  State<CompleteSeasonScreen> createState() => _CompleteSeasonScreenState();
}

class _CompleteSeasonScreenState extends State<CompleteSeasonScreen> {
  late TextEditingController _seasonNameController;
  late TextEditingController _areaController;
  late TextEditingController _prodController;
  late TextEditingController _notesController;
  late DateTime _startDate;
  late DateTime _endDate;
  List<File> _seasonImages = [];
  bool _isSaving = false;

  bool get _isAgriculture =>
      widget.season.cropType.isNotEmpty ||
      ProfessionsConfig.categoryTypeFor(widget.season) ==
          ProfessionCategory.agriculture;

  String _workNoun(bool isUrdu) => _isAgriculture
      ? (isUrdu ? 'سیزن' : 'Season')
      : (isUrdu ? 'پروجیکٹ' : 'Project');

  String _areaLabel(bool isUrdu) {
    final catType = ProfessionsConfig.categoryTypeFor(widget.season);
    switch (catType) {
      case ProfessionCategory.agriculture:
        return isUrdu ? 'رقبہ / سائز (ایکڑ / کنال)' : 'Area / Size (Acres/Kanal)';
      case ProfessionCategory.construction:
        return isUrdu
            ? 'پروجیکٹ رقبہ / کوریج (اسکوائر فٹ)'
            : 'Project Area (Sq Ft)';
      case ProfessionCategory.retail:
      case ProfessionCategory.manufacturing:
        return isUrdu
            ? 'کام یا اسٹاک کا حجم (تعداد / سائز)'
            : 'Work / Stock Volume';
      default:
        return isUrdu
            ? 'کام کا حجم / پیمانہ (اختیاری)'
            : 'Work Scale / Size (Optional)';
    }
  }

  String _prodLabel(bool isUrdu) {
    final catType = ProfessionsConfig.categoryTypeFor(widget.season);
    switch (catType) {
      case ProfessionCategory.agriculture:
        return isUrdu ? 'کل پیداوار (من / کلو)' : 'Total Yield (Mun / Kg)';
      case ProfessionCategory.construction:
        return isUrdu
            ? 'مکمل شدہ کام / یونٹس (تعداد)'
            : 'Completed Work / Units';
      case ProfessionCategory.retail:
      case ProfessionCategory.manufacturing:
        return isUrdu ? 'کل پیداوار / فروخت (تعداد)' : 'Total Output / Sales';
      default:
        return isUrdu
            ? 'کل حاصل کردہ مقدار / یونٹس (اختیاری)'
            : 'Total Quantity / Units (Optional)';
    }
  }

  String _perUnitName(bool isUrdu) {
    final catType = ProfessionsConfig.categoryTypeFor(widget.season);
    switch (catType) {
      case ProfessionCategory.agriculture:
        return isUrdu ? 'ایکڑ' : 'Acre';
      case ProfessionCategory.construction:
        return isUrdu ? 'اسکوائر فٹ' : 'Sq Ft';
      default:
        return isUrdu ? 'یونٹ' : 'Unit';
    }
  }

  @override
  void initState() {
    super.initState();
    _seasonNameController = TextEditingController(
      text: widget.season.season.isNotEmpty
          ? widget.season.season
          : widget.season.cropType.isNotEmpty
              ? '${widget.season.cropType} ${widget.season.createdAt.year}'
              : widget.season.name,
    );
    _areaController = TextEditingController(
      text:
          widget.season.areaAcres > 0 ? widget.season.areaAcres.toString() : '',
    );
    _prodController = TextEditingController(
      text: widget.season.productionMun > 0
          ? widget.season.productionMun.toString()
          : '',
    );
    _notesController = TextEditingController(
      text: widget.season.notes,
    );

    _startDate = widget.season.startDate ?? widget.season.createdAt;
    _endDate = widget.season.endDate ?? widget.season.updatedAt;

    _seasonImages = widget.season.imagePaths
        .map((path) => File(path))
        .where((file) => file.existsSync())
        .toList();
  }

  @override
  void dispose() {
    _seasonNameController.dispose();
    _areaController.dispose();
    _prodController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double? _parseOptionalMeasurement(String value) {
    if (value.trim().isEmpty) return 0;
    return Formatters.tryParseAmount(value, allowDecimals: true);
  }



  // ═══════════════════════════════════════════════════════════
  // SAVE
  // ═══════════════════════════════════════════════════════════
  Future<void> _saveSeasonDetails({
    required bool withDetails,
    required bool isUrdu,
  }) async {
    if (_isSaving) return;

    final seasonName = _seasonNameController.text.trim();
    if (seasonName.isEmpty) {
      AppToast.warning(
        context,
        isUrdu
            ? 'مدت، سیزن یا پروجیکٹ کا نام درج کریں'
            : 'Enter a period, season, or project name',
      );
      return;
    }

    final areaVal = withDetails
        ? _parseOptionalMeasurement(_areaController.text)
        : widget.season.areaAcres;
    final prodVal = withDetails
        ? _parseOptionalMeasurement(_prodController.text)
        : widget.season.productionMun;

    if (areaVal == null || prodVal == null || areaVal < 0 || prodVal < 0) {
      AppToast.warning(
        context,
        isUrdu
            ? 'حجم اور مقدار درست درج کریں'
            : 'Enter a valid area/volume and quantity amount',
      );
      return;
    }

    setState(() => _isSaving = true);
    var didPop = false;
    try {
      final db = Provider.of<DatabaseService>(context, listen: false);
      final parentProfession = widget.season.parentId == null
          ? null
          : db.getProfession(widget.season.parentId!);
      final existingDescription = widget.season.description;
      final preservedDescription =
          existingDescription?.startsWith('ICON:') ?? false
              ? existingDescription
              : parentProfession?.description ?? existingDescription;

      final updated = widget.season.copyWith(
        season: seasonName,
        areaAcres: areaVal,
        productionMun: prodVal,
        description: preservedDescription,
        notes: _notesController.text.trim(),
        isActive: widget.isEditingDetails ? widget.season.isActive : false,
        startDate: _startDate,
        endDate: _endDate,
        imagePaths: _seasonImages.map((f) => f.path).toList(),
        updatedAt: DateTime.now(),
      );

      await db.updateProfession(updated);
      if (mounted) {
        didPop = true;
        Navigator.pop(context);
      }
    } catch (error, stackTrace) {
      debugPrint('Unable to complete season: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        AppToast.error(
          context,
          isUrdu ? 'مکمل نہیں ہو سکا' : 'Could not complete',
        );
      }
    } finally {
      if (mounted && !didPop) setState(() => _isSaving = false);
    }
  }

  // ═══════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;

    final area = _parseOptionalMeasurement(_areaController.text) ?? 0.0;
    final hasArea = area > 0;
    final income = widget.season.totalIncome;
    final expense = widget.season.totalExpense;

    final costPerUnit = area > 0 ? expense / area : 0.0;
    final incomePerUnit = area > 0 ? income / area : 0.0;
    final netProfit = income - expense;

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: ScreenAppBar(
        title: widget.isEditingDetails
            ? (isUrdu ? 'تفصیلات میں ترمیم' : 'Edit Details')
            : (isUrdu
                ? '${_workNoun(isUrdu)} مکمل کریں'
                : 'Complete ${_workNoun(isUrdu)}'),
        isUrdu: isUrdu,
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppButton(
                text: widget.isEditingDetails
                    ? (isUrdu ? 'تفصیلات محفوظ کریں' : 'Save Details')
                    : (isUrdu
                        ? '${_workNoun(isUrdu)} مکمل کریں'
                        : 'Complete ${_workNoun(isUrdu)}'),
                icon: PhosphorIcons.checkCircle(PhosphorIconsStyle.bold),
                size: AppButtonSize.large,
                isFullWidth: true,
                isLoading: _isSaving,
                onPressed: _isSaving
                    ? null
                    : () => _saveSeasonDetails(
                          withDetails: true,
                          isUrdu: isUrdu,
                        ),
              ),
              if (!widget.isEditingDetails) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _isSaving
                      ? null
                      : () => _saveSeasonDetails(
                            withDetails: false,
                            isUrdu: isUrdu,
                          ),
                  child: UrduAwareText(
                    isUrdu
                        ? 'بغیر تفصیل کے فوری مکمل کریں'
                        : 'Complete without details',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ═══ Card 1: Header ═══
            _buildHeaderCard(isUrdu, fontFamily),
            const SizedBox(height: 12),

            // ═══ Section Title ═══
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: UrduAwareText(
                isUrdu
                    ? 'پروجیکٹ / سیزن کی معلومات درج کریں'
                    : 'Enter Project / Season Details',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                  fontFamily: fontFamily,
                ),
              ),
            ),
            const SizedBox(height: 4),

            // ═══ Date Range Card ═══
            _buildDateRangeCard(isUrdu, fontFamily),
            const SizedBox(height: 8),

            // ═══ Input Fields Card ═══
            _buildInputFieldsCard(isUrdu, fontFamily),
            const SizedBox(height: 8),

            // ═══ Images Card ═══
            _buildImagesCard(isUrdu, fontFamily),
            const SizedBox(height: 8),

            // ═══ Financial Summary ═══
            _buildFinancialSummaryCard(
              isUrdu: isUrdu,
              fontFamily: fontFamily,
              hasArea: hasArea,
              income: income,
              expense: expense,
              costPerUnit: costPerUnit,
              incomePerUnit: incomePerUnit,
              netProfit: netProfit,
            ),
            const SizedBox(height: 8),



            // ═══ Budget Warnings ═══
            _buildBudgetWarningCard(isUrdu, fontFamily),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _pickStartDate(bool isUrdu) async {
    final date = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: _endDate,
      helpText: isUrdu ? 'شروع کی تاریخ' : 'Start date',
    );
    if (date != null && mounted) {
      setState(() {
        _startDate = date;
        if (_endDate.isBefore(_startDate)) {
          _endDate = _startDate;
        }
      });
    }
  }

  Future<void> _pickEndDate(bool isUrdu) async {
    final date = await showDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: _startDate,
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: isUrdu ? 'اختتام کی تاریخ' : 'End date',
    );
    if (date != null && mounted) {
      setState(() => _endDate = date);
    }
  }

  Widget _buildDateRangeCard(bool isUrdu, String? fontFamily) {
    final df = DateFormat('dd/MM/yyyy');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _pickStartDate(isUrdu),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.themeColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppTheme.themeColor.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UrduAwareText(
                      isUrdu ? 'شروع کی تاریخ' : 'Start Date',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.textSecondary,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(PhosphorIcons.calendar(),
                            size: 16, color: AppTheme.themeColor),
                        const SizedBox(width: 6),
                        UrduAwareText(
                          df.format(_startDate),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.darkColor,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () => _pickEndDate(isUrdu),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.incomeColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppTheme.incomeColor.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UrduAwareText(
                      isUrdu ? 'اختتام کی تاریخ' : 'End Date',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.textSecondary,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(PhosphorIcons.calendarCheck(),
                            size: 16, color: AppTheme.incomeColor),
                        const SizedBox(width: 6),
                        UrduAwareText(
                          df.format(_endDate),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.darkColor,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // HEADER CARD
  // ═══════════════════════════════════════════════════════════
  Widget _buildHeaderCard(bool isUrdu, String? fontFamily) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: AppTheme.themeColor.withValues(alpha: 0.3), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.themeColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _isAgriculture
                  ? PhosphorIcons.plant(PhosphorIconsStyle.bold)
                  : PhosphorIcons.briefcase(PhosphorIconsStyle.bold),
              color: AppTheme.themeColor,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UrduAwareText(
                  widget.season.season.isNotEmpty
                      ? widget.season.season
                      : widget.season.name,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                    fontFamily: fontFamily,
                  ),
                ),
                const SizedBox(height: 2),
                UrduAwareText(
                  _isAgriculture
                      ? (isUrdu ? 'زراعت سیزن' : 'Agriculture Season')
                      : (isUrdu ? 'پروجیکٹ ریکارڈ' : 'Project Record'),
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: widget.season.isActive == false
                  ? AppTheme.incomeColor.withValues(alpha: 0.15)
                  : AppTheme.themeColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(16),
            ),
            child: UrduAwareText(
              widget.season.isActive == false
                  ? (isUrdu ? 'مکمل شدہ' : 'Completed')
                  : (isUrdu ? 'جاری' : 'Active'),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: widget.season.isActive == false
                    ? AppTheme.incomeColor
                    : AppTheme.themeColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // INPUT FIELDS & NOTES CARD (Combined in one card with lighter borders & 8px spacing)
  // ═══════════════════════════════════════════════════════════
  Widget _buildInputFieldsCard(bool isUrdu, String? fontFamily) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.inputBorder.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppTheme.backgroundColor.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.inputBorder.withValues(alpha: 0.2)),
            ),
            child: TextField(
              controller: _seasonNameController,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(
                  color: AppTheme.darkColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5),
              decoration: InputDecoration(
                labelText: isUrdu
                    ? 'مدت / سیزن / پروجیکٹ کا نام'
                    : 'Period / Season / Project Name',
                hintText: isUrdu
                    ? 'مثلاً: گندم 2026، ماہانہ کام، یا گھر کی تعمیر'
                    : 'e.g. Wheat 2026, Monthly Work, or House Project',
                labelStyle: TextStyle(
                    fontFamily: fontFamily,
                    color: AppTheme.textSecondary,
                    fontSize: 13),
                prefixIcon: Icon(PhosphorIcons.tag(),
                    color: AppTheme.themeColor, size: 20),
                border: InputBorder.none,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.backgroundColor.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.inputBorder.withValues(alpha: 0.2)),
            ),
            child: TextField(
              controller: _areaController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                CurrencyInputFormatter(allowDecimals: true),
              ],
              style: const TextStyle(
                  color: AppTheme.darkColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5),
              decoration: InputDecoration(
                labelText: _areaLabel(isUrdu),
                labelStyle: TextStyle(
                    fontFamily: fontFamily,
                    color: AppTheme.textSecondary,
                    fontSize: 13),
                prefixIcon: Icon(PhosphorIcons.mapPin(),
                    color: AppTheme.themeColor, size: 20),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 12),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.backgroundColor.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.inputBorder.withValues(alpha: 0.2)),
            ),
            child: TextField(
              controller: _prodController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                CurrencyInputFormatter(allowDecimals: true),
              ],
              style: const TextStyle(
                  color: AppTheme.darkColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5),
              decoration: InputDecoration(
                labelText: _prodLabel(isUrdu),
                labelStyle: TextStyle(
                    fontFamily: fontFamily,
                    color: AppTheme.textSecondary,
                    fontSize: 13),
                prefixIcon: Icon(PhosphorIcons.scales(),
                    color: AppTheme.themeColor, size: 20),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 12),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.backgroundColor.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.inputBorder.withValues(alpha: 0.2)),
            ),
            child: TextField(
              controller: _notesController,
              minLines: 3,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(
                  color: AppTheme.darkColor,
                  fontSize: 13,
                  fontFamily: fontFamily),
              decoration: InputDecoration(
                labelText: isUrdu
                    ? 'نوٹ / تبصرہ (اختیاری)'
                    : 'Notes / Remarks (Optional)',
                labelStyle: TextStyle(
                    fontFamily: fontFamily,
                    color: AppTheme.textSecondary,
                    fontSize: 13),
                prefixIcon: Icon(PhosphorIcons.notePencil(),
                    color: AppTheme.themeColor, size: 20),
                hintText: isUrdu
                    ? "یہاں نوٹ یا تبصرہ لکھیں..."
                    : "Write notes or remarks here...",
                hintStyle: TextStyle(
                    color: AppTheme.textSecondary,
                    fontFamily: fontFamily,
                    fontSize: 12),
                alignLabelWithHint: true,
                border: InputBorder.none,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // IMAGES CARD
  // ═══════════════════════════════════════════════════════════
  Widget _buildImagesCard(bool isUrdu, String? fontFamily) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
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
              Icon(PhosphorIcons.camera(),
                  color: AppTheme.themeColor, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UrduAwareText(
                      isUrdu ? 'تصاویر' : 'Images',
                      style: TextStyle(
                        color: AppTheme.darkColor,
                        fontFamily: fontFamily,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    UrduAwareText(
                      isUrdu
                          ? 'پروجیکٹ، بل یا معاہدے کی تصاویر (زیادہ سے زیادہ 5)'
                          : 'Project, bill or agreement photos (up to 5)',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontFamily: fontFamily,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (_seasonImages.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.themeColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${_seasonImages.length}/5',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.themeColor,
                      fontFamily: null,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ImageSelectorField(
            selectedFiles: _seasonImages,
            onFilesChanged: (list) => setState(() => _seasonImages = list),
            maxTotal: 5,
            isVertical: false,
            isFullWidth: true,
            aspectRatio: 3,
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // FINANCIAL SUMMARY
  // ═══════════════════════════════════════════════════════════
  Widget _buildFinancialSummaryCard({
    required bool isUrdu,
    required String? fontFamily,
    required bool hasArea,
    required double income,
    required double expense,
    required double costPerUnit,
    required double incomePerUnit,
    required double netProfit,
  }) {
    final unitName = _perUnitName(isUrdu);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(PhosphorIcons.calculator(),
                    size: 16, color: const Color(0xFF2563EB)),
              ),
              const SizedBox(width: 8),
              UrduAwareText(
                isUrdu ? 'مالیاتی خلاصہ' : 'Financial Summary',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildSummaryRow(
            hasArea
                ? (isUrdu ? 'فی $unitName خرچ' : 'Cost / $unitName')
                : (isUrdu ? 'کل خرچ' : 'Total Expense'),
            Formatters.formatAmountWithCurrency(
              hasArea ? costPerUnit : expense,
            ),
            fontFamily,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: Color(0xFFE2E8F0)),
          ),
          _buildSummaryRow(
            hasArea
                ? (isUrdu ? 'فی $unitName آمدنی' : 'Income / $unitName')
                : (isUrdu ? 'کل آمدنی' : 'Total Income'),
            income > 0
                ? Formatters.formatAmountWithCurrency(
                    hasArea ? incomePerUnit : income,
                  )
                : (isUrdu ? 'ابھی درج نہیں' : 'Not recorded'),
            fontFamily,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: Color(0xFFE2E8F0)),
          ),
          _buildSummaryRow(
            isUrdu ? 'خالص منافع / نقصان' : 'Net Profit / Loss',
            income > 0 || expense > 0
                ? Formatters.formatAmountWithCurrency(netProfit)
                : (isUrdu ? 'ابھی کوئی اندراج نہیں' : 'No transactions'),
            fontFamily,
            isBold: true,
            valueColor: netProfit >= 0
                ? AppTheme.incomeColor
                : AppTheme.expenseColor,
          ),
        ],
      ),
    );
  }



  // ═══════════════════════════════════════════════════════════
  // BUDGET WARNINGS
  // ═══════════════════════════════════════════════════════════
  Widget _buildBudgetWarningCard(bool isUrdu, String? fontFamily) {
    final budgetLimits = widget.season.budgetLimits;
    if (budgetLimits == null || budgetLimits.isEmpty) {
      return const SizedBox.shrink();
    }

    final db = Provider.of<DatabaseService>(context, listen: false);
    final txs = db.transactions
        .where(
            (t) => t.professionId == widget.season.id && t.type == 'expense')
        .toList();

    final Map<String, double> categoryActuals = {};
    for (final t in txs) {
      var cat = t.category;
      if (cat.startsWith('EXP:')) cat = cat.substring(4);
      categoryActuals[cat] = (categoryActuals[cat] ?? 0) + t.amount;
    }

    final overruns = <MapEntry<String, MapEntry<double, double>>>[];
    for (final entry in budgetLimits.entries) {
      final actual = categoryActuals[entry.key] ?? 0;
      if (actual > entry.value) {
        overruns.add(
            MapEntry(entry.key, MapEntry(entry.value, actual)));
      }
    }

    if (overruns.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.expenseColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: AppTheme.expenseColor.withValues(alpha: 0.3), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(PhosphorIcons.bellRinging(),
                  size: 18, color: AppTheme.expenseColor),
              const SizedBox(width: 8),
              UrduAwareText(
                isUrdu ? 'بجٹ وارننگ' : 'Budget Warnings',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.expenseColor,
                  fontFamily: fontFamily,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.expenseColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${overruns.length}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontFamily: null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...overruns.map((e) {
            final over = e.value.value - e.value.key;
            final pct =
                e.value.key > 0 ? (over / e.value.key * 100) : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color:
                          AppTheme.expenseColor.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    Icon(PhosphorIcons.warning(PhosphorIconsStyle.fill),
                        size: 16, color: AppTheme.expenseColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          UrduAwareText(
                            e.key,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.darkColor,
                              fontFamily: fontFamily,
                            ),
                          ),
                          UrduAwareText(
                            isUrdu
                                ? 'بجٹ: ${Formatters.formatAmountWithCurrency(e.value.key)} • اصل: ${Formatters.formatAmountWithCurrency(e.value.value)}'
                                : 'Budget: ${Formatters.formatAmountWithCurrency(e.value.key)} • Actual: ${Formatters.formatAmountWithCurrency(e.value.value)}',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AppTheme.textSecondary,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                    UrduAwareText(
                      '+${pct.toStringAsFixed(0)}%',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.expenseColor,
                        fontFamily: null,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // HELPERS
  // ═══════════════════════════════════════════════════════════
  Widget _buildSummaryRow(
    String label,
    String value,
    String? fontFamily, {
    bool isBold = false,
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        UrduAwareText(
          label,
          style: TextStyle(
            fontSize: 13,
            color: AppTheme.textSecondary,
            fontFamily: fontFamily,
          ),
        ),
        UrduAwareText(
          value,
          style: TextStyle(
            fontSize: isBold ? 14.5 : 13,
            fontWeight: isBold ? FontWeight.w900 : FontWeight.w600,
            color: valueColor ?? AppTheme.darkColor,
            fontFamily: fontFamily,
          ),
        ),
      ],
    );
  }
}
