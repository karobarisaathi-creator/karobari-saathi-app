import 'dart:io';

import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/image_selector_field.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class WorkerPaymentOptionsSection extends StatelessWidget {
  final bool isUrdu;
  final Widget controls;
  final String? title;

  const WorkerPaymentOptionsSection({
    super.key,
    required this.isUrdu,
    required this.controls,
    this.title,
  });

  @override
  Widget build(BuildContext context) => _SectionCard(
        children: [
          _SectionHeader(
            title: title ??
                (isUrdu ? 'مزدوری کی قسم اور ٹھیکہ' : 'Wage type & contract'),
            fontFamily: isUrdu ? 'NooriNastaleeq' : '',
          ),
          controls,
        ],
      );
}

class TransactionBasicInfoSection extends StatelessWidget {
  final bool isUrdu;
  final bool showBillNumber;
  final TextEditingController? billNumberController;
  final Widget dateField;
  final Widget? professionSelector;

  const TransactionBasicInfoSection({
    super.key,
    required this.isUrdu,
    required this.showBillNumber,
    required this.dateField,
    this.billNumberController,
    this.professionSelector,
  });

  @override
  Widget build(BuildContext context) {
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';
    return _SectionCard(
      children: [
        _SectionHeader(
          title: isUrdu ? 'بنیادی معلومات' : 'Basic Information',
          fontFamily: fontFamily,
        ),
        if (showBillNumber)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: billNumberController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                  ],
                  cursorColor: AppTheme.themeColor,
                  decoration: InputDecoration(
                    labelText: isUrdu ? 'بل نمبر' : 'Bill Number',
                    labelStyle: TextStyle(
                      fontFamily: isUrdu ? 'NooriNastaleeq' : '',
                      color: Colors.grey.shade600,
                      fontSize: 13,
                      fontWeight: isUrdu ? FontWeight.bold : FontWeight.normal,
                    ),
                    prefixIcon: Icon(
                      PhosphorIcons.hash(),
                      color: AppTheme.themeColor,
                      size: 20,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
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
                        color: AppTheme.themeColor,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: dateField),
            ],
          )
        else
          dateField,
        if (professionSelector != null) ...[
          const SizedBox(height: 12),
          professionSelector!,
        ],
      ],
    );
  }
}

class TransactionItemsSection extends StatelessWidget {
  final bool isUrdu;
  final List<Widget> itemRows;
  final Widget amountField;

  const TransactionItemsSection({
    super.key,
    required this.isUrdu,
    required this.itemRows,
    required this.amountField,
  });

  @override
  Widget build(BuildContext context) {
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';
    return _SectionCard(
      children: [
        _SectionHeader(
          title: isUrdu ? 'آئٹمز اور کل رقم' : 'Items & Total Amount',
          fontFamily: fontFamily,
        ),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: itemRows.length,
          separatorBuilder: (context, index) => const SizedBox(height: 8),
          itemBuilder: (context, index) => itemRows[index],
        ),
        const SizedBox(height: 8),
        amountField,
      ],
    );
  }
}

class SpecialPaymentDetailsSection extends StatelessWidget {
  final bool isUrdu;
  final bool isWorkerPayment;
  final TextEditingController noteController;
  final Widget amountField;

  const SpecialPaymentDetailsSection({
    super.key,
    required this.isUrdu,
    required this.isWorkerPayment,
    required this.noteController,
    required this.amountField,
  });

  @override
  Widget build(BuildContext context) {
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';
    return _SectionCard(
      children: [
        _SectionHeader(
          title: isWorkerPayment
              ? (isUrdu ? 'مزدوری کی تفصیل' : 'Wage details')
              : (isUrdu ? 'قسط کی تفصیل' : 'Installment details'),
          fontFamily: fontFamily,
        ),
        amountField,
        const SizedBox(height: 8),
        TextField(
          controller: noteController,
          maxLines: 2,
          style: TextStyle(
            color: AppTheme.darkColor,
            fontFamily: fontFamily,
            fontSize: 15,
          ),
          decoration: InputDecoration(
            labelText: isUrdu ? 'نوٹ (اختیاری)' : 'Note (optional)',
            labelStyle: TextStyle(
              fontFamily: fontFamily,
              color: Colors.grey.shade600,
              fontSize: 13,
              fontWeight: isUrdu ? FontWeight.bold : FontWeight.normal,
            ),
            hintText:
                isUrdu ? 'یہاں تفصیل درج کریں...' : 'Enter details here...',
            hintStyle: TextStyle(
              fontFamily: fontFamily,
              color: Colors.grey.shade400,
              fontSize: 12.5,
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
            prefixIcon: Icon(
              PhosphorIcons.note(),
              color: AppTheme.themeColor,
              size: 20,
            ),
          ),
        ),
      ],
    );
  }
}

class PaymentMethodSection extends StatelessWidget {
  final bool isUrdu;
  final String label;
  final String selectedMethod;
  final ValueChanged<String> onChanged;

  const PaymentMethodSection({
    super.key,
    required this.isUrdu,
    required this.label,
    required this.selectedMethod,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';
    return _SectionCard(
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: UrduAwareText(
            label,
            style: TextStyle(
              fontFamily: fontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _methodBoxButton(
                    value: 'cash',
                    label: isUrdu ? 'نقد' : 'Cash',
                    icon: PhosphorIcons.money(),
                    fontFamily: fontFamily,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _methodBoxButton(
                    value: 'bank_transfer',
                    label: isUrdu ? 'بینک ٹرانسفر' : 'Bank transfer',
                    icon: PhosphorIcons.bank(),
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _methodBoxButton(
                    value: 'mobile_wallet',
                    label: isUrdu ? 'موبائل والٹ' : 'Mobile wallet',
                    icon: PhosphorIcons.deviceMobile(),
                    fontFamily: fontFamily,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _methodBoxButton(
                    value: 'cheque',
                    label: isUrdu ? 'چیک' : 'Cheque',
                    icon: PhosphorIcons.note(),
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _methodBoxButton({
    required String value,
    required String label,
    required IconData icon,
    required String fontFamily,
  }) {
    final isSelected = selectedMethod == value;
    return GestureDetector(
      onTap: () => onChanged(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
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
              size: 18,
              color: isSelected ? AppTheme.themeColor : AppTheme.textSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: UrduAwareText(
                label,
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 12.5,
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
}

class TransactionAttachmentsSection extends StatelessWidget {
  final bool isUrdu;
  final List<File> selectedFiles;
  final ValueChanged<List<File>> onFilesChanged;

  const TransactionAttachmentsSection({
    super.key,
    required this.isUrdu,
    required this.selectedFiles,
    required this.onFilesChanged,
  });

  @override
  Widget build(BuildContext context) {
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';
    return _SectionCard(
      children: [
        _SectionHeader(
          title: isUrdu ? 'منسلکات' : 'Attachments',
          fontFamily: fontFamily,
        ),
        ImageSelectorField(
          selectedFiles: selectedFiles,
          onFilesChanged: onFilesChanged,
          maxTotal: 1,
          isVertical: true,
          isFullWidth: true,
          aspectRatio: 3,
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final List<Widget> children;

  const _SectionCard({required this.children});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppTheme.themeColor.withValues(alpha: 0.2),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String fontFamily;

  const _SectionHeader({
    required this.title,
    required this.fontFamily,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: UrduAwareText(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: AppTheme.themeColor,
            fontFamily: fontFamily,
          ),
        ),
      );
}
