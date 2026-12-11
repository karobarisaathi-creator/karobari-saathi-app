import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:flutter/material.dart';

class ContractLaborPaymentDraft {
  final Account worker;
  final double amount;
  final String note;

  const ContractLaborPaymentDraft({
    required this.worker,
    required this.amount,
    required this.note,
  });
}

class ContractLaborPaymentDialog extends StatefulWidget {
  final bool isUrdu;
  final bool isEditing;
  final List<Account> workerAccounts;
  final Account? initialWorker;
  final String initialWorkerName;
  final double? initialAmount;
  final String initialNote;

  const ContractLaborPaymentDialog({
    super.key,
    required this.isUrdu,
    required this.isEditing,
    required this.workerAccounts,
    required this.initialWorker,
    required this.initialWorkerName,
    required this.initialAmount,
    required this.initialNote,
  });

  @override
  State<ContractLaborPaymentDialog> createState() =>
      _ContractLaborPaymentDialogState();
}

class _ContractLaborPaymentDialogState
    extends State<ContractLaborPaymentDialog> {
  late final TextEditingController _workerController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late Account? _selectedWorker;
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    _selectedWorker = widget.initialWorker;
    _workerController = TextEditingController(
      text: widget.initialWorker?.name ?? widget.initialWorkerName,
    );
    _amountController = TextEditingController(
      text: widget.initialAmount?.toString() ?? '',
    );
    _noteController = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _workerController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  double get _amount =>
      Formatters.tryParseAmount(
        _amountController.text.trim(),
        allowDecimals: true,
      ) ??
      double.tryParse(_amountController.text.trim()) ??
      0;

  Widget _field({
    required TextEditingController controller,
    required String label,
    required Key key,
    bool isNumber = false,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      key: key,
      controller: controller,
      onChanged: onChanged,
      keyboardType: isNumber
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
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

  @override
  Widget build(BuildContext context) {
    final isUrdu = widget.isUrdu;
    final query = _workerController.text.trim().toLowerCase();
    final suggestions = _showSuggestions && query.isNotEmpty
        ? widget.workerAccounts
            .where(
                (account) => account.name.trim().toLowerCase().contains(query))
            .take(4)
            .toList()
        : const <Account>[];
    final canSave = _selectedWorker != null && _amount.isFinite && _amount > 0;

    return AlertDialog(
      scrollable: true,
      title: UrduAwareText(
        widget.isEditing
            ? (isUrdu ? 'مزدوری میں ترمیم' : 'Edit labor payment')
            : (isUrdu ? 'مزدوری درج کریں' : 'Record labor payment'),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _field(
            key: const ValueKey('contract_labor_worker_name'),
            controller: _workerController,
            label: isUrdu ? 'مزدور کا نام' : 'Worker name',
            onChanged: (value) {
              final normalized = value.trim().toLowerCase();
              setState(() {
                _showSuggestions = true;
                _selectedWorker = widget.workerAccounts
                    .where((account) =>
                        account.name.trim().toLowerCase() == normalized)
                    .firstOrNull;
              });
            },
          ),
          if (suggestions.isNotEmpty)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final account in suggestions)
                  ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    title: Text(account.name),
                    subtitle:
                        account.phone.isEmpty ? null : Text(account.phone),
                    trailing: _selectedWorker?.id == account.id
                        ? const Icon(
                            Icons.check_circle,
                            color: AppTheme.themeColor,
                          )
                        : null,
                    onTap: () {
                      setState(() {
                        _selectedWorker = account;
                        _workerController.text = account.name;
                        _showSuggestions = false;
                      });
                    },
                  ),
              ],
            ),
          if (_selectedWorker == null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.only(top: 5, bottom: 3),
                child: UrduAwareText(
                  isUrdu
                      ? 'محفوظ مزدور کھاتہ منتخب کریں'
                      : 'Select a saved worker account',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          _field(
            key: const ValueKey('contract_labor_amount'),
            controller: _amountController,
            label: isUrdu ? 'رقم' : 'Amount',
            isNumber: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          _field(
            key: const ValueKey('contract_labor_note'),
            controller: _noteController,
            label: isUrdu ? 'نوٹ' : 'Note',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: UrduAwareText(isUrdu ? 'منسوخ' : 'Cancel'),
        ),
        ElevatedButton(
          key: const ValueKey('contract_labor_save'),
          onPressed: canSave
              ? () => Navigator.pop(
                    context,
                    ContractLaborPaymentDraft(
                      worker: _selectedWorker!,
                      amount: _amount,
                      note: _noteController.text.trim(),
                    ),
                  )
              : null,
          child: UrduAwareText(isUrdu ? 'محفوظ کریں' : 'Save'),
        ),
      ],
    );
  }
}
