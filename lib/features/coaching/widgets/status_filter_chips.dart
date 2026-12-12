import 'package:flutter/material.dart';

import '../domain/batch_summary.dart';
import '../domain/fee_ledger.dart';
import 'status_pill.dart';

class StatusFilterChips extends StatelessWidget {
  const StatusFilterChips({
    super.key,
    required this.summary,
    required this.selected,
    required this.onChanged,
  });

  final BatchMonthSummary summary;
  final MonthStatus? selected;
  final ValueChanged<MonthStatus?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          for (final (status, count) in [
            (null, summary.rows.length),
            (MonthStatus.unpaid, summary.unpaid),
            (MonthStatus.partial, summary.partial),
            (MonthStatus.paid, summary.paid),
          ])
            ChoiceChip(
              label: Text('${status?.label ?? 'All'} $count'),
              selected: selected == status,
              showCheckmark: false,
              selectedColor: colors.primary,
              backgroundColor: colors.surface,
              labelStyle: TextStyle(
                color: selected == status ? colors.onPrimary : colors.onSurface,
              ),
              side: BorderSide(
                color: selected == status
                    ? colors.primary
                    : colors.outlineVariant,
              ),
              onSelected: (_) => onChanged(status),
            ),
        ],
      ),
    );
  }
}
