import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../data/coaching_repository.dart';
import '../domain/fee_ledger.dart';
import '../models/payment.dart';
import '../widgets/management_form.dart';
import '../widgets/receipt_dialog.dart';

class PaymentFormScreen extends StatefulWidget {
  final String studentId;
  final Payment? payment;

  const PaymentFormScreen({super.key, required this.studentId, this.payment});

  @override
  State<PaymentFormScreen> createState() => _PaymentFormScreenState();
}

class _ChargeDraft {
  String label;
  String amount;
  _ChargeDraft({this.label = '', this.amount = ''});
}

class _PaymentFormScreenState extends State<PaymentFormScreen> {
  final _form = GlobalKey<FormState>();
  final _extras = <_ChargeDraft>[];
  late DateTime _paidOn;
  late double _tuition;
  late String _note;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final payment = widget.payment;
    _paidOn = payment?.paidOn ?? DateTime.now();
    for (final line in payment?.extras ?? const <ChargeLine>[]) {
      _extras
          .add(_ChargeDraft(label: line.label, amount: feeText(line.amount)));
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
        context: context,
        initialDate: _paidOn,
        firstDate: DateTime(_paidOn.year < 1900 ? _paidOn.year : 1900),
        lastDate: DateTime(_paidOn.year > 2100 ? _paidOn.year : 2100, 12, 31));
    if (picked != null && mounted) setState(() => _paidOn = picked);
  }

  double? _amount(String? value) {
    final number = double.tryParse(value?.trim() ?? '');
    if (number == null || !number.isFinite || number < 0) return null;
    return double.parse(number.toStringAsFixed(2));
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() => _saving = true);
    final controller = context.read<CoachingController>();
    final original = widget.payment;
    try {
      final extras = [
        for (final line in _extras)
          ChargeLine(label: line.label.trim(), amount: _amount(line.amount)!),
      ];
      final Payment saved;
      if (original == null) {
        saved = await controller.recordPayment(
            studentId: widget.studentId,
            tuitionAmount: _tuition,
            paidOn: _paidOn,
            extras: extras,
            note: _note);
      } else {
        saved = original.copyWith(
            tuitionAmount: _tuition,
            paidOn: _paidOn,
            extras: extras,
            note: _note);
        await controller.updatePayment(saved);
      }
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      final student = controller.studentById(saved.studentId)!;
      final batch = controller.batchById(student.batchId)!;
      final ledger = controller.ledgerFor(student.id);
      final navigator = Navigator.of(context);
      navigator.pop();
      await showReceiptDialog(navigator.context,
          payment: saved, student: student, batch: batch, ledgerAfter: ledger);
    } on CoachingException catch (e) {
      if (mounted) _showError(e.message);
    } catch (_) {
      if (mounted) _showError('Could not save payment.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CoachingController>();
    final student = controller.studentById(widget.studentId);
    if (student == null) {
      return const Scaffold(body: Center(child: Text('Student not found.')));
    }
    final month = controller.currentMonth;
    final ledger = controller.ledgerFor(student.id, asOf: month);
    final monthlyFee = student.feeFor(month);
    final dueMonths = ledger.months.where((entry) =>
        entry.status == MonthStatus.partial ||
        entry.status == MonthStatus.unpaid);
    final initialAmount = widget.payment?.tuitionAmount ??
        (ledger.outstanding > 0 ? ledger.outstanding : monthlyFee);
    return ManagementForm(
      title: widget.payment == null ? 'Collect fee' : 'Edit payment',
      formKey: _form,
      onSave: _saving ? null : _save,
      fields: [
        Card(
            child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(student.name, style: Theme.of(context).textTheme.titleMedium),
            Text('Monthly fee: ৳${paymentAmountText(monthlyFee)}'),
            Text('Outstanding: ৳${paymentAmountText(ledger.outstanding)}'),
            Text('Advance credit: ৳${paymentAmountText(ledger.advanceCredit)}'),
            Text(
                'Months due: ${dueMonths.isEmpty ? 'None' : dueMonths.map((entry) => entry.month.label).join(', ')}'),
          ]),
        )),
        TextFormField(
          decoration:
              const InputDecoration(labelText: 'Amount', prefixText: '৳ '),
          initialValue: paymentAmountText(initialAmount),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (value) {
            final amount = _amount(value);
            if (amount == null || (amount == 0 && _extras.isEmpty)) {
              return 'Enter an amount';
            }
            return null;
          },
          onSaved: (value) => _tuition = _amount(value)!,
        ),
        ListTile(
          title: const Text('Paid on'),
          subtitle:
              Text(MaterialLocalizations.of(context).formatMediumDate(_paidOn)),
          trailing: const Icon(Icons.calendar_today),
          onTap: _pickDate,
        ),
        Column(children: [
          for (final line in _extras)
            Padding(
              key: ObjectKey(line),
              padding: const EdgeInsets.only(bottom: 12),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: TextFormField(
                  decoration: const InputDecoration(labelText: 'Charge label'),
                  initialValue: line.label,
                  onChanged: (value) => line.label = value,
                )),
                const SizedBox(width: 8),
                Expanded(
                    child: TextFormField(
                  decoration: const InputDecoration(
                      labelText: 'Extra amount', prefixText: '৳ '),
                  initialValue: line.amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  validator: (value) =>
                      _amount(value) == null ? 'Enter an amount' : null,
                  onChanged: (value) => line.amount = value,
                )),
                IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    tooltip: 'Remove charge',
                    onPressed: () => setState(() => _extras.remove(line))),
              ]),
            ),
          TextButton.icon(
              onPressed: () => setState(() => _extras.add(_ChargeDraft())),
              icon: const Icon(Icons.add),
              label: const Text('Add charge')),
        ]),
        TextFormField(
            decoration: const InputDecoration(labelText: 'Note'),
            initialValue: widget.payment?.note,
            maxLines: 2,
            onSaved: (value) => _note = value!.trim()),
      ],
    );
  }
}
