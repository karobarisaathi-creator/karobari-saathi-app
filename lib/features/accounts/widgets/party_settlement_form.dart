import 'package:flutter/material.dart';

class PartySettlementForm extends StatelessWidget {
  final Widget basicInfo;
  final Widget items;
  final Widget paymentMethods;
  final Widget attachments;

  const PartySettlementForm({
    super.key,
    required this.basicInfo,
    required this.items,
    required this.paymentMethods,
    required this.attachments,
  });

  @override
  Widget build(BuildContext context) => Column(
        children: [
          basicInfo,
          const SizedBox(height: 4),
          items,
          const SizedBox(height: 4),
          paymentMethods,
          const SizedBox(height: 4),
          attachments,
        ],
      );
}
