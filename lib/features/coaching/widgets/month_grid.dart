import 'package:flutter/material.dart';

import '../domain/fee_ledger.dart';
import '../models/year_month.dart';
import 'management_form.dart';

class MonthGrid extends StatelessWidget {
  const MonthGrid({
    super.key,
    required this.months,
    required this.selected,
    required this.onChanged,
    this.currentYear,
  });

  final List<PayableMonth> months;
  final Set<YearMonth> selected;
  final ValueChanged<Set<YearMonth>> onChanged;
  final int? currentYear;

  static String monthLabel(YearMonth month, int currentYear) {
    final name = month.label.substring(0, 3);
    return month.year == currentYear ? name : '$name ${month.year}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final styles = Theme.of(context).textTheme;
    final year = currentYear ?? DateTime.now().year;

    return GridView.builder(
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        mainAxisExtent: 32 + MediaQuery.textScalerOf(context).scale(34),
      ),
      itemCount: months.length,
      itemBuilder: (context, index) {
        final entry = months[index];
        final checked = selected.contains(entry.month);
        final shape = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: checked ? colors.primary : colors.outlineVariant,
            width: checked ? 2 : 1,
          ),
        );
        return Semantics(
          key: Key('month-${entry.month.key}'),
          button: true,
          selected: checked,
          child: Material(
            color: checked
                ? Color.alphaBlend(
                    colors.primary.withValues(alpha: .12),
                    colors.surface,
                  )
                : colors.surface,
            shape: shape,
            child: InkWell(
              customBorder: shape,
              onTap: () {
                final next = {...selected};
                if (checked) {
                  next.remove(entry.month);
                } else {
                  next.add(entry.month);
                }
                onChanged(next);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (checked)
                            Icon(Icons.check, size: 14, color: colors.primary),
                          Text(
                            monthLabel(entry.month, year),
                            style: styles.labelLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        entry.isFuture ? 'advance' : takaText(entry.remaining),
                        style: styles.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
