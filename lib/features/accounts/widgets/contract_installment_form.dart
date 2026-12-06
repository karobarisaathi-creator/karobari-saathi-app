import 'package:flutter/material.dart';

class ContractInstallmentForm extends StatelessWidget {
  final Widget basicInfo;
  final Widget paymentDetails;
  final Widget paymentMethods;

  const ContractInstallmentForm({
    super.key,
    required this.basicInfo,
    required this.paymentDetails,
    required this.paymentMethods,
  });

  @override
  Widget build(BuildContext context) => Column(
        children: [
          basicInfo,
          const SizedBox(height: 4),
          paymentDetails,
          const SizedBox(height: 4),
          paymentMethods,
        ],
      );
}
