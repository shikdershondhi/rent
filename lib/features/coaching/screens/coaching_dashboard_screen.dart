import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../domain/batch_summary.dart';
import '../domain/fee_ledger.dart';
import '../models/year_month.dart';
import '../widgets/management_form.dart';
import '../widgets/month_picker.dart';
import '../widgets/month_status_chip.dart';
import 'student_detail_screen.dart';

class CoachingDashboardScreen extends StatefulWidget {
  const CoachingDashboardScreen({super.key});

  @override
  State<CoachingDashboardScreen> createState() =>
      _CoachingDashboardScreenState();
}

class _CoachingDashboardScreenState extends State<CoachingDashboardScreen>
    with AutomaticKeepAliveClientMixin {
  String? _batchId;
  YearMonth? _month;
  MonthStatus? _filter;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = context.watch<CoachingController>();
    if (!controller.isLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final batches = controller.batches;
    if (batches.isEmpty) {
      return const Center(child: Text('Add a batch in the Batches tab'));
    }
    final batch = _batchId == null ? null : controller.batchById(_batchId!);
    final month = _month ?? controller.currentMonth;
    final summary =
        batch == null ? null : controller.summaryFor(batch.id, month);
    final rows = summary?.rows ?? const <StudentMonthRow>[];
    final filtered = _filter == null
        ? [
            ...rows.where((row) => row.status != MonthStatus.notBillable),
            ...rows.where((row) => row.status == MonthStatus.notBillable),
          ]
        : rows.where((row) => row.status == _filter).toList();
    return CustomScrollView(slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        sliver: SliverList.list(children: [
          DropdownButtonFormField<String>(
            initialValue: batch?.id,
            decoration: const InputDecoration(labelText: 'Batch'),
            hint: const Text('Select a batch'),
            isExpanded: true,
            items: [
              for (final item in batches)
                DropdownMenuItem(
                    value: item.id,
                    child: Text(item.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (id) => setState(() => _batchId = id),
          ),
          if (summary != null) ...[
            const SizedBox(height: 12),
            MonthPickerField(
                label: 'Month',
                value: month,
                onChanged: (selected) => setState(() => _month = selected)),
            const SizedBox(height: 12),
            Text(
                'Paid ${summary.paid} · Partial ${summary.partial} · Unpaid ${summary.unpaid}',
                style: Theme.of(context).textTheme.titleMedium),
            Text(
                'Collected ৳${paymentAmountText(summary.collected)} · Expected ৳${paymentAmountText(summary.expected)}'),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final status in [
                null,
                MonthStatus.paid,
                MonthStatus.partial,
                MonthStatus.unpaid
              ])
                ChoiceChip(
                  label: Text(status?.label ?? 'All'),
                  selected: _filter == status,
                  onSelected: (_) => setState(() => _filter = status),
                ),
            ]),
          ],
        ]),
      ),
      if (summary != null && filtered.isEmpty)
        SliverToBoxAdapter(
            child: Center(
                child: Text(rows.isEmpty
                    ? 'No students yet'
                    : 'No matching students'))),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        sliver: SliverList.builder(
          itemCount: filtered.length,
          itemBuilder: (_, index) => _StudentRow(row: filtered[index]),
        ),
      ),
    ]);
  }
}

class _StudentRow extends StatelessWidget {
  final StudentMonthRow row;
  const _StudentRow({required this.row});

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          title: Text(row.student.name),
          subtitle: Text(
              'Outstanding today: ৳${paymentAmountText(row.outstandingToday)}'),
          trailing: MonthStatusChip(row.status),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                  builder: (_) =>
                      StudentDetailScreen(studentId: row.student.id))),
        ),
      );
}
