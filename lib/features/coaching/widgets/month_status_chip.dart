import 'package:flutter/material.dart';

import '../domain/fee_ledger.dart';

extension MonthStatusLabel on MonthStatus {
  String get label => switch (this) {
        MonthStatus.paid => 'Paid',
        MonthStatus.partial => 'Partial',
        MonthStatus.unpaid => 'Unpaid',
        MonthStatus.notBillable => 'Not billable',
      };
}

class MonthStatusChip extends StatelessWidget {
  final MonthStatus status;
  const MonthStatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) => Chip(
        label: Text(status.label),
        labelStyle: status == MonthStatus.notBillable
            ? TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)
            : null,
      );
}
