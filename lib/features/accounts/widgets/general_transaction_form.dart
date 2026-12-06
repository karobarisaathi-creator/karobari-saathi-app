import 'package:flutter/material.dart';

class GeneralTransactionForm extends StatelessWidget {
  final Widget basicInfo;
  final Widget items;
  final Widget attachments;

  const GeneralTransactionForm({
    super.key,
    required this.basicInfo,
    required this.items,
    required this.attachments,
  });

  @override
  Widget build(BuildContext context) => Column(
        children: [
          basicInfo,
          const SizedBox(height: 4),
          items,
          const SizedBox(height: 4),
          attachments,
        ],
      );
}
