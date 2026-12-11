import 'package:flutter/material.dart';

import '../models/year_month.dart';

class MonthPickerField extends StatelessWidget {
  final String label;
  final YearMonth value;
  final ValueChanged<YearMonth> onChanged;

  const MonthPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: Row(children: [
        IconButton(
          tooltip: 'Previous month',
          onPressed: value == const YearMonth(0, 1)
              ? null
              : () => onChanged(value.previous()),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(child: Text(value.label, textAlign: TextAlign.center)),
        IconButton(
          tooltip: 'Next month',
          onPressed: value == const YearMonth(9999, 12)
              ? null
              : () => onChanged(value.next()),
          icon: const Icon(Icons.chevron_right),
        ),
      ]),
    );
  }
}

Future<YearMonth?> showMonthPickerDialog(
  BuildContext context, {
  required String title,
  YearMonth? initialMonth,
}) {
  var month = initialMonth ?? YearMonth.fromDate(DateTime.now());
  return showDialog<YearMonth>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: StatefulBuilder(
        builder: (context, setState) => MonthPickerField(
          label: 'Month',
          value: month,
          onChanged: (value) => setState(() => month = value),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.pop(context, month),
            child: const Text('Apply')),
      ],
    ),
  );
}
