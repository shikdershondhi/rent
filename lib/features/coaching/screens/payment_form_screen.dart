import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../data/coaching_repository.dart';
import '../models/payment.dart';
import '../models/year_month.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/management_form.dart';
import '../widgets/month_grid.dart';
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
  late Set<YearMonth> _selected;
  TextEditingController? _amountController;
  late DateTime _paidOn;
  late double _tuition;
  late String _note;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final payment = widget.payment;
    _selected = {...?payment?.forMonths};
    _paidOn = payment?.paidOn ?? DateTime.now();
    for (final line in payment?.extras ?? const <ChargeLine>[]) {
      _extras.add(
        _ChargeDraft(label: line.label, amount: feeText(line.amount)),
      );
    }
  }

  @override
  void dispose() {
    _amountController?.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _paidOn,
      firstDate: DateTime(_paidOn.year < 1900 ? _paidOn.year : 1900),
      lastDate: DateTime(_paidOn.year > 2100 ? _paidOn.year : 2100, 12, 31),
    );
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
          forMonths: _selected.toList(),
          extras: extras,
          note: _note,
        );
      } else {
        saved = await controller.updatePayment(
          original.copyWith(
            tuitionAmount: _tuition,
            paidOn: _paidOn,
            forMonths: _selected.toList(),
            extras: extras,
            note: _note,
          ),
        );
      }
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      final student = controller.studentById(saved.studentId)!;
      final batch = controller.batchById(student.batchId)!;
      final ledger = controller.ledgerFor(student.id);
      final navigator = Navigator.of(context);
      navigator.pop();
      await showReceiptDialog(
        navigator.context,
        payment: saved,
        student: student,
        batch: batch,
        ledgerAfter: ledger,
      );
    } on CoachingException catch (e) {
      if (mounted) _showError(e.message);
    } catch (_) {
      if (mounted) _showError('Could not save payment.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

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
    final batch = controller.batchById(student.batchId);
    final months = controller.payableMonths(
      student.id,
      excludingPaymentId: widget.payment?.id,
    );
    final defaultAmount =
        widget.payment?.tuitionAmount ??
        (ledger.outstanding > 0 ? ledger.outstanding : monthlyFee);
    _amountController ??= TextEditingController(
      text: paymentAmountText(defaultAmount),
    );
    double selectedTotal(Set<YearMonth> selection) => months
        .where((entry) => selection.contains(entry.month))
        .fold(0.0, (sum, entry) => sum + entry.remaining);
    final selectedLabels = months
        .where((entry) => _selected.contains(entry.month))
        .map((entry) => MonthGrid.monthLabel(entry.month, month.year))
        .join(' + ');
    final theme = Theme.of(context);
    return ManagementForm(
      title: widget.payment == null ? 'Collect fee' : 'Edit payment',
      formKey: _form,
      onSave: _saving ? null : _save,
      filledSaveLabel: widget.payment == null
          ? 'Save & show receipt'
          : 'Save changes',
      fields: [
        Row(
          children: [
            InitialsAvatar(student.name, status: ledger.monthOf(month)?.status),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      student.name,
                      if (student.rollId.isNotEmpty) 'Roll ${student.rollId}',
                      if (batch != null) batch.name,
                    ].join(' · '),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text('${takaText(monthlyFee)} / month'),
                  Text(
                    'Outstanding ${takaText(ledger.outstanding)} · Advance ${takaText(ledger.advanceCredit)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        _FormCard(
          label: 'PAYING FOR',
          children: [
            if (months.isEmpty)
              const Text('No months due')
            else
              MonthGrid(
                months: months,
                selected: _selected,
                currentYear: month.year,
                onChanged: (selection) {
                  setState(() {
                    _selected = selection;
                    _amountController!.text = paymentAmountText(
                      selection.isEmpty
                          ? defaultAmount
                          : selectedTotal(selection),
                    );
                  });
                },
              ),
          ],
        ),
        _FormCard(
          label: 'AMOUNT RECEIVED',
          children: [
            TextFormField(
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '৳ ',
              ),
              controller: _amountController,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final amount = _amount(value);
                if (amount == null || (amount == 0 && _extras.isEmpty)) {
                  return 'Enter an amount';
                }
                return null;
              },
              onSaved: (value) => _tuition = _amount(value)!,
            ),
            if (selectedLabels.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '$selectedLabels fee  ${takaText(selectedTotal(_selected))}',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ],
        ),
        _FormCard(
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Paid on'),
              subtitle: Text(
                MaterialLocalizations.of(context).formatMediumDate(_paidOn),
              ),
              trailing: const Icon(Icons.calendar_today),
              onTap: _pickDate,
            ),
            Column(
              children: [
                for (final line in _extras)
                  Padding(
                    key: ObjectKey(line),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            decoration: const InputDecoration(
                              labelText: 'Charge label',
                            ),
                            initialValue: line.label,
                            onChanged: (value) => line.label = value,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            decoration: const InputDecoration(
                              labelText: 'Extra amount',
                              prefixText: '৳ ',
                            ),
                            initialValue: line.amount,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            validator: (value) => _amount(value) == null
                                ? 'Enter an amount'
                                : null,
                            onChanged: (value) => line.amount = value,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          tooltip: 'Remove charge',
                          onPressed: () => setState(() => _extras.remove(line)),
                        ),
                      ],
                    ),
                  ),
                TextButton.icon(
                  onPressed: () => setState(() => _extras.add(_ChargeDraft())),
                  icon: const Icon(Icons.add),
                  label: const Text('Add charge'),
                ),
              ],
            ),
            TextFormField(
              decoration: const InputDecoration(labelText: 'Note'),
              initialValue: widget.payment?.note,
              maxLines: 2,
              onSaved: (value) => _note = value!.trim(),
            ),
          ],
        ),
      ],
    );
  }
}

class _FormCard extends StatelessWidget {
  const _FormCard({this.label, required this.children});

  final String? label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.outlined(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (label != null) ...[
              Text(
                label!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 12),
            ],
            ...children,
          ],
        ),
      ),
    );
  }
}
