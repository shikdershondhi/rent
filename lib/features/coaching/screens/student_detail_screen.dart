import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../data/coaching_repository.dart';
import '../models/payment.dart';
import '../models/student.dart';
import '../widgets/management_form.dart';
import '../widgets/month_status_chip.dart';
import '../widgets/receipt_dialog.dart';
import 'payment_form_screen.dart';
import 'student_form_screen.dart';

enum _PaymentAction { edit, delete }

class StudentDetailScreen extends StatelessWidget {
  final String studentId;
  const StudentDetailScreen({super.key, required this.studentId});

  void _showError(BuildContext context, Object error, String fallback) {
    final message = error is CoachingException ? error.message : fallback;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _deletePayment(BuildContext context, Payment payment) async {
    final controller = context.read<CoachingController>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Delete payment?'),
        content: Text('Delete ${payment.invoiceId}? This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await controller.deletePayment(payment.id);
    } catch (error) {
      if (context.mounted) {
        _showError(context, error, 'Could not delete payment.');
      }
    }
  }

  void _showReceipt(BuildContext context, CoachingController controller,
      Student student, Payment payment) {
    final batch = controller.batchById(student.batchId);
    if (batch == null) return;
    showReceiptDialog(context,
        payment: payment,
        student: student,
        batch: batch,
        ledgerAfter: controller.ledgerFor(student.id));
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CoachingController>();
    final student = controller.studentById(studentId);
    if (student == null) {
      return Scaffold(
          appBar: AppBar(title: const Text('Student')),
          body: const Center(child: Text('Student not found')));
    }
    final ledger = controller.ledgerFor(studentId);
    final payments = controller.paymentsOf(studentId).toList()
      ..sort((a, b) {
        final byDate = b.paidOn.compareTo(a.paidOn);
        return byDate == 0 ? b.createdAt.compareTo(a.createdAt) : byDate;
      });
    final batch = controller.batchById(student.batchId);
    final theme = Theme.of(context);
    final dates = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(student.name)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(
            [
              if (batch != null) batch.name,
              if (student.rollId.isNotEmpty) 'Roll: ${student.rollId}',
              if (student.guardianName.isNotEmpty)
                'Guardian: ${student.guardianName}',
              if (student.phone.isNotEmpty) 'Phone: ${student.phone}',
              'Started ${student.startMonth.label}',
              if (!student.isActive) 'Inactive',
            ].join(' · '),
            style: theme.textTheme.bodyMedium),
        const SizedBox(height: 12),
        Text('Outstanding: ৳${paymentAmountText(ledger.outstanding)}',
            style: theme.textTheme.titleMedium),
        Text('Advance credit: ৳${paymentAmountText(ledger.advanceCredit)}',
            style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          FilledButton.icon(
            icon: const Icon(Icons.payments),
            label: const Text('Collect fee'),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => PaymentFormScreen(studentId: studentId))),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.edit),
            label: const Text('Edit'),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => StudentFormScreen(
                        batchId: student.batchId, student: student))),
          ),
        ]),
        const SizedBox(height: 20),
        Text('Monthly ledger', style: theme.textTheme.titleMedium),
        for (final entry in ledger.months.reversed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(entry.month.label),
            subtitle: Text('Fee ৳${paymentAmountText(entry.fee)} · '
                'Covered ৳${paymentAmountText(entry.covered)}'),
            trailing: MonthStatusChip(entry.status),
          ),
        const SizedBox(height: 20),
        Text('Payment history', style: theme.textTheme.titleMedium),
        if (payments.isEmpty) const Text('No payments yet'),
        for (final payment in payments)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(payment.invoiceId),
            subtitle: Text('${dates.formatMediumDate(payment.paidOn)} · '
                '৳${paymentAmountText(payment.total)}'),
            onTap: () => _showReceipt(context, controller, student, payment),
            trailing: PopupMenuButton<_PaymentAction>(
              tooltip: 'Payment actions',
              onSelected: (action) => switch (action) {
                _PaymentAction.edit => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => PaymentFormScreen(
                            studentId: studentId, payment: payment))),
                _PaymentAction.delete => _deletePayment(context, payment),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: _PaymentAction.edit, child: Text('Edit')),
                PopupMenuItem(
                    value: _PaymentAction.delete, child: Text('Delete')),
              ],
            ),
          ),
      ]),
    );
  }
}
