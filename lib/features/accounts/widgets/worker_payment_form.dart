import 'package:flutter/material.dart';

class WorkerPaymentForm extends StatelessWidget {
  final Widget basicInfo;
  final Widget workerSelector;
  final Widget paymentDetails;
  final Widget wageControls;
  final Widget paymentMethods;

  const WorkerPaymentForm({
    super.key,
    required this.basicInfo,
    required this.workerSelector,
    required this.paymentDetails,
    required this.wageControls,
    required this.paymentMethods,
  });

  @override
  Widget build(BuildContext context) => Column(
        children: [
          basicInfo,
          const SizedBox(height: 4),
          workerSelector,
          const SizedBox(height: 4),
          paymentDetails,
          const SizedBox(height: 4),
          wageControls,
          const SizedBox(height: 4),
          paymentMethods,
        ],
      );
}
