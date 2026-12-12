import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../domain/fee_ledger.dart';

extension MonthStatusLabel on MonthStatus {
  String get label => switch (this) {
    MonthStatus.paid => 'Paid',
    MonthStatus.partial => 'Partial',
    MonthStatus.unpaid => 'Unpaid',
    MonthStatus.notBillable => 'Not billable',
  };

  Color colorFor(ColorScheme colors) => switch (this) {
    MonthStatus.paid => AppTheme.secondaryEmerald,
    MonthStatus.partial => AppTheme.accentAmber,
    MonthStatus.unpaid => AppTheme.dangerRose,
    MonthStatus.notBillable => colors.onSurfaceVariant,
  };
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {this.uppercase = true, super.key});

  final MonthStatus status;
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = status.colorFor(Theme.of(context).colorScheme);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Text(
          uppercase ? status.label.toUpperCase() : status.label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Color.lerp(
              color,
              dark ? Colors.white : Colors.black,
              dark ? 0.5 : 0.45,
            ),
            fontWeight: FontWeight.bold,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}
