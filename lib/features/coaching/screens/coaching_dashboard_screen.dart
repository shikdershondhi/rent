import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../domain/batch_summary.dart';
import '../domain/fee_ledger.dart';
import '../models/year_month.dart';
import '../widgets/batch_picker.dart';
import '../widgets/coaching_card.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/management_form.dart';
import '../widgets/month_picker.dart';
import '../widgets/stat_tile.dart';
import '../widgets/status_filter_chips.dart';
import '../widgets/status_pill.dart';
import '../widgets/student_search_field.dart';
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
  String? _searchBatchId;
  YearMonth? _month;
  MonthStatus? _filter;
  String _query = '';

  @override
  bool get wantKeepAlive => true;

  Future<void> _pickBatch(String? selectedId) async {
    final id = await showBatchPicker(context, selectedId: selectedId);
    if (mounted && id != null && id != _batchId) {
      setState(() => _batchId = id);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = context.watch<CoachingController>();
    if (!controller.isLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final batches = controller.batches;
    final previous = _batchId == null ? null : controller.batchById(_batchId!);
    final batch = previous ?? (batches.length == 1 ? batches.single : null);
    if (_searchBatchId != batch?.id) {
      _searchBatchId = batch?.id;
      _query = '';
    }
    if (batches.isEmpty) {
      return const Center(child: Text('Add a batch in the Batches tab'));
    }
    final month = _month ?? controller.currentMonth;
    final summary = batch == null
        ? null
        : controller.summaryFor(batch.id, month);
    final rows = (summary?.rows ?? const <StudentMonthRow>[]).where(
      (row) =>
          (_filter == null || row.status == _filter) &&
          matchesStudentQuery(row.student, _query),
    );
    final filtered = [
      ...rows.where((row) => row.status != MonthStatus.notBillable),
      ...rows.where((row) => row.status == MonthStatus.notBillable),
    ];
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BatchPickerCard(
                  batch: batch,
                  studentCount: summary?.rows.length ?? 0,
                  onTap: () => _pickBatch(batch?.id),
                ),
                if (summary != null) ...[
                  const SizedBox(height: 14),
                  MonthPickerField(
                    label: 'Month',
                    value: month,
                    onChanged: (value) => setState(() => _month = value),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'Paid',
                          value: '${summary.paid}',
                        ),
                      ),
                      Expanded(
                        child: StatTile(
                          label: 'Partial',
                          value: '${summary.partial}',
                        ),
                      ),
                      Expanded(
                        child: StatTile(
                          label: 'Unpaid',
                          value: '${summary.unpaid}',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  BatchTotalsRow(summary),
                  const SizedBox(height: 14),
                  StudentSearchField(
                    key: ValueKey(batch!.id),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  const SizedBox(height: 6),
                  StatusFilterChips(
                    summary: summary,
                    selected: _filter,
                    onChanged: (value) => setState(() => _filter = value),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (summary != null && filtered.isEmpty)
          SliverToBoxAdapter(
            child: Center(
              child: Text(
                summary.rows.isEmpty
                    ? 'No students yet'
                    : 'No matching students',
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          sliver: SliverList.separated(
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, index) => _StudentRow(row: filtered[index]),
          ),
        ),
      ],
    );
  }
}

class _StudentRow extends StatelessWidget {
  const _StudentRow({required this.row});

  final StudentMonthRow row;

  @override
  Widget build(BuildContext context) => CoachingCard(
    child: ListTile(
      leading: InitialsAvatar(row.student.name, status: row.status),
      title: Text(row.student.name),
      subtitle: Text('Outstanding today: ${takaText(row.outstandingToday)}'),
      trailing: StatusPill(row.status, uppercase: false),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => StudentDetailScreen(studentId: row.student.id),
        ),
      ),
    ),
  );
}
