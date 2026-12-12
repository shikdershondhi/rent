import 'package:flutter/material.dart';

import '../domain/fee_ledger.dart';
import 'status_pill.dart';

export 'status_pill.dart' show MonthStatusLabel;

class MonthStatusChip extends StatelessWidget {
  final MonthStatus status;
  const MonthStatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) => StatusPill(status, uppercase: false);
}
