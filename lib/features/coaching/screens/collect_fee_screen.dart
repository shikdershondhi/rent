import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../domain/batch_summary.dart';
import '../domain/fee_ledger.dart';
import '../widgets/management_form.dart';
import 'payment_form_screen.dart';

class CollectFeeScreen extends StatefulWidget {
  const CollectFeeScreen({super.key});

  @override
  State<CollectFeeScreen> createState() => _CollectFeeScreenState();
}

class _CollectFeeScreenState extends State<CollectFeeScreen>
    with AutomaticKeepAliveClientMixin {
  String? _batchId;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = context.watch<CoachingController>();
    if (!controller.isLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (controller.batches.isEmpty) {
      return const Center(child: Text('No batches yet'));
    }
    final batch = _batchId == null ? null : controller.batchById(_batchId!);
    final rows = batch == null
        ? <StudentMonthRow>[]
        : controller.summaryFor(batch.id).rows;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: DropdownButtonFormField<String>(
          initialValue: batch?.id,
          decoration: const InputDecoration(labelText: 'Batch'),
          hint: const Text('Select a batch'),
          isExpanded: true,
          items: [
            for (final item in controller.batches)
              DropdownMenuItem(
                  value: item.id,
                  child: Text(item.name, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (id) => setState(() => _batchId = id),
        ),
      ),
      if (batch != null)
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('No students yet'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: rows.length,
                  itemBuilder: (context, index) =>
                      _StudentTile(row: rows[index]),
                ),
        ),
    ]);
  }
}

class _StudentTile extends StatelessWidget {
  final StudentMonthRow row;
  const _StudentTile({required this.row});

  @override
  Widget build(BuildContext context) {
    final student = row.student;
    final muted = student.isActive ? null : Theme.of(context).disabledColor;
    final status = switch (row.status) {
      MonthStatus.paid => 'Paid',
      MonthStatus.partial => 'Partial',
      MonthStatus.unpaid => 'Unpaid',
      MonthStatus.notBillable => 'Not billable',
    };
    return Card(
        child: ListTile(
      textColor: muted,
      title: Text(student.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text([
            if (student.rollId.isNotEmpty) 'Roll: ${student.rollId}',
            'Outstanding: ৳${paymentAmountText(row.outstandingToday)}',
          ].join(' · ')),
          Wrap(spacing: 6, children: [
            Chip(label: Text(status)),
            if (!student.isActive) const Chip(label: Text('Inactive')),
          ]),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => PaymentFormScreen(studentId: student.id),
          )),
    ));
  }
}
