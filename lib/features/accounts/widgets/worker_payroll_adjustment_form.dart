import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/models/worker_payroll_model.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';

class WorkerPayrollAdjustmentForm extends StatelessWidget {
  final bool isUrdu;
  final Widget dateField;
  final WorkerPayrollAdjustmentType selectedType;
  final ValueChanged<WorkerPayrollAdjustmentType> onTypeChanged;
  final Widget amountField;
  final TextEditingController noteController;

  const WorkerPayrollAdjustmentForm({
    super.key,
    required this.isUrdu,
    required this.dateField,
    required this.selectedType,
    required this.onTypeChanged,
    required this.amountField,
    required this.noteController,
  });

  @override
  Widget build(BuildContext context) {
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';
    return Column(
      children: [
        dateField,
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              UrduAwareText(
                isUrdu ? 'اجرت کا اندراج' : 'Payroll adjustment',
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<WorkerPayrollAdjustmentType>(
                initialValue: selectedType,
                dropdownColor: Colors.white,
                borderRadius: BorderRadius.circular(16),
                elevation: 6,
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
                  labelText: isUrdu ? 'اندراج کی قسم' : 'Entry type',
                  labelStyle: TextStyle(
                    fontFamily: fontFamily,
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
                    borderSide:
                        BorderSide(color: AppTheme.themeColor, width: 1.5),
                  ),
                ),
                items: [
                  DropdownMenuItem(
                    value: WorkerPayrollAdjustmentType.deduction,
                    child: Row(
                      children: [
                        Icon(
                          PhosphorIcons.minusCircle(),
                          size: 18,
                          color: AppTheme.expenseColor,
                        ),
                        const SizedBox(width: 8),
                        UrduAwareText(
                          isUrdu ? 'کٹوتی' : 'Deduction',
                          style: TextStyle(fontFamily: fontFamily, fontSize: 13.5),
                        ),
                      ],
                    ),
                  ),
                  DropdownMenuItem(
                    value: WorkerPayrollAdjustmentType.fixedWork,
                    child: Row(
                      children: [
                        Icon(
                          PhosphorIcons.checkCircle(),
                          size: 18,
                          color: AppTheme.incomeColor,
                        ),
                        const SizedBox(width: 8),
                        UrduAwareText(
                          isUrdu ? 'مکمل کام کی اجرت' : 'Completed work',
                          style: TextStyle(fontFamily: fontFamily, fontSize: 13.5),
                        ),
                      ],
                    ),
                  ),
                ],
                onChanged: (type) {
                  if (type != null) onTypeChanged(type);
                },
              ),
              const SizedBox(height: 12),
              amountField,
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                maxLines: 3,
                style: TextStyle(
                  color: AppTheme.darkColor,
                  fontFamily: fontFamily,
                  fontSize: 15,
                ),
                decoration: InputDecoration(
                  labelText: isUrdu ? 'وجہ / تفصیل' : 'Reason / details',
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
                    borderSide:
                        BorderSide(color: AppTheme.themeColor, width: 1.5),
                  ),
                  prefixIcon: Icon(
                    PhosphorIcons.note(),
                    color: AppTheme.themeColor,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
