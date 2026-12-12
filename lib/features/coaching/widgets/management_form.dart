import 'package:flutter/material.dart';

String feeText(double fee) => fee.toString().replaceFirst(RegExp(r'\.0$'), '');

String paymentAmountText(double amount) =>
    feeText(double.parse(amount.toStringAsFixed(2)));

String takaText(double amount) {
  final parts = paymentAmountText(amount).split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\d(?=(\d{3})+$)'),
    (match) => '${match[0]},',
  );
  return '৳${[whole, ...parts.skip(1)].join('.')}';
}

class MonthlyFeeField extends StatelessWidget {
  final String label;
  final double initialFee;
  final ValueChanged<double> onSaved;

  const MonthlyFeeField({
    super.key,
    required this.label,
    required this.initialFee,
    required this.onSaved,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      decoration: InputDecoration(labelText: label, prefixText: '৳ '),
      initialValue: feeText(initialFee),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (value) {
        final fee = double.tryParse(value?.trim() ?? '');
        return fee == null || !fee.isFinite || fee < 0
            ? 'Enter a non-negative fee.'
            : null;
      },
      onSaved: (value) =>
          onSaved(double.parse(double.parse(value!.trim()).toStringAsFixed(2))),
    );
  }
}

class ManagementForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final String title;
  final List<Widget> fields;
  final VoidCallback? onSave;
  final String? filledSaveLabel;

  const ManagementForm({
    super.key,
    required this.formKey,
    required this.title,
    required this.fields,
    required this.onSave,
    this.filledSaveLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final field in fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: field,
                  ),
                if (filledSaveLabel != null)
                  FilledButton(onPressed: onSave, child: Text(filledSaveLabel!))
                else
                  ElevatedButton(onPressed: onSave, child: const Text('Save')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
