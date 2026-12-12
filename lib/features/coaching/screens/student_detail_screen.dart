import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../data/coaching_repository.dart';
import '../models/payment.dart';
import '../models/student.dart';
import '../widgets/coaching_card.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/management_form.dart';
import '../widgets/status_pill.dart';
import '../widgets/receipt_dialog.dart';
import 'payment_form_screen.dart';
import 'student_form_screen.dart';

enum _PaymentAction { edit, delete }

class StudentDetailScreen extends StatelessWidget {
  final String studentId;
  const StudentDetailScreen({super.key, required this.studentId});

  void _showError(BuildContext context, Object error, String fallback) {
    final message = error is CoachingException ? error.message : fallback;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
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

  void _showReceipt(
    BuildContext context,
    CoachingController controller,
    Student student,
    Payment payment,
  ) {
    final batch = controller.batchById(student.batchId);
    if (batch == null) return;
    showReceiptDialog(
      context,
      payment: payment,
      student: student,
      batch: batch,
      ledgerAfter: controller.ledgerFor(student.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CoachingController>();
    final student = controller.studentById(studentId);
    if (student == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Student')),
        body: const Center(child: Text('Student not found')),
      );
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
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverToBoxAdapter(
              child: CoachingSection(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InitialsAvatar(
                        student.name,
                        status: ledger.monthOf(controller.currentMonth)?.status,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              batch?.name ?? student.name,
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              '${takaText(student.feeFor(controller.currentMonth))} / month',
                            ),
                            Text(
                              [
                                if (student.rollId.isNotEmpty)
                                  'Roll: ${student.rollId}',
                                if (student.guardianName.isNotEmpty)
                                  'Guardian: ${student.guardianName}',
                                if (student.phone.isNotEmpty)
                                  'Phone: ${student.phone}',
                                'Started ${student.startMonth.label}',
                                if (!student.isActive) 'Inactive',
                              ].join(' · '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Text(
                    'Outstanding: ${takaText(ledger.outstanding)}',
                    style: theme.textTheme.titleMedium,
                  ),
                  Text('Advance credit: ${takaText(ledger.advanceCredit)}'),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.icon(
                        icon: const Icon(Icons.payments),
                        label: const Text('Collect fee'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                PaymentFormScreen(studentId: studentId),
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.edit),
                        label: const Text('Edit'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => StudentFormScreen(
                              batchId: student.batchId,
                              student: student,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const _SectionTitle('Monthly ledger'),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.builder(
              itemCount: ledger.months.length,
              itemBuilder: (_, index) {
                final entry = ledger.months[ledger.months.length - index - 1];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(
                    Icons.calendar_month_outlined,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  title: Text(entry.month.label),
                  subtitle: Text(
                    'Fee ${takaText(entry.fee)} · Covered ${takaText(entry.covered)}',
                  ),
                  trailing: StatusPill(entry.status, uppercase: false),
                );
              },
            ),
          ),
          const _SectionTitle('Payment history'),
          if (payments.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('No payments yet'),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            sliver: SliverList.separated(
              itemCount: payments.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, index) {
                final payment = payments[index];
                return CoachingCard(
                  child: ListTile(
                    title: Text(payment.invoiceId),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${dates.formatMediumDate(payment.paidOn)} · ${takaText(payment.total)}',
                        ),
                        if (payment.forMonths.isNotEmpty)
                          Text(
                            'For: ${payment.forMonths.map((month) => month.label).join(', ')}',
                          ),
                        if (payment.coverageSnapshot.isNotEmpty)
                          Text('Covers: ${payment.coverageSnapshot}'),
                      ],
                    ),
                    onTap: () =>
                        _showReceipt(context, controller, student, payment),
                    trailing: PopupMenuButton<_PaymentAction>(
                      tooltip: 'Payment actions',
                      onSelected: (action) => switch (action) {
                        _PaymentAction.edit => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => PaymentFormScreen(
                              studentId: studentId,
                              payment: payment,
                            ),
                          ),
                        ),
                        _PaymentAction.delete => _deletePayment(
                          context,
                          payment,
                        ),
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: _PaymentAction.edit,
                          child: Text('Edit'),
                        ),
                        PopupMenuItem(
                          value: _PaymentAction.delete,
                          child: Text('Delete'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
    ),
  );
}
