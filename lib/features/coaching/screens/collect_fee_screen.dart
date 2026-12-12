import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../domain/batch_summary.dart';
import '../domain/fee_ledger.dart';
import '../widgets/batch_picker.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/management_form.dart';
import '../widgets/stat_tile.dart';
import '../widgets/status_pill.dart';
import '../widgets/student_search_field.dart';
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

  Future<void> _pickBatch(String? selectedId) async {
    final id = await showBatchPicker(context, selectedId: selectedId);
    if (mounted && id != null) setState(() => _batchId = id);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = context.watch<CoachingController>();
    if (!controller.isLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final batches = controller.batches;
    if (batches.isEmpty) {
      return const Center(child: Text('No batches yet'));
    }
    final previous = _batchId == null ? null : controller.batchById(_batchId!);
    final batch = previous ?? (batches.length == 1 ? batches.single : null);
    final month = controller.currentMonth;
    final summary = batch == null
        ? null
        : controller.summaryFor(batch.id, month);
    return _CollectionList(
      key: ValueKey(batch?.id),
      picker: BatchPickerCard(
        batch: batch,
        studentCount: summary?.rows.length ?? 0,
        onTap: () => _pickBatch(batch?.id),
      ),
      summary: summary,
      monthLabel: month.label.substring(0, 3),
    );
  }
}

class _CollectionList extends StatefulWidget {
  const _CollectionList({
    super.key,
    required this.picker,
    required this.summary,
    required this.monthLabel,
  });

  final BatchPickerCard picker;
  final BatchMonthSummary? summary;
  final String monthLabel;

  @override
  State<_CollectionList> createState() => _CollectionListState();
}

class _CollectionListState extends State<_CollectionList> {
  String _query = '';
  MonthStatus? _filter;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final summary = widget.summary;
    final rows =
        summary?.rows
            .where(
              (row) =>
                  (_filter == null || row.status == _filter) &&
                  matchesStudentQuery(row.student, _query),
            )
            .toList() ??
        [];
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                widget.picker,
                if (summary != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'Collected ${widget.monthLabel}',
                          value: takaText(summary.collected),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          label: 'Due ${widget.monthLabel}',
                          value: takaText(
                            math.max(0, summary.expected - summary.collected),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  StudentSearchField(
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (status, count) in [
                          (null, summary.rows.length),
                          (MonthStatus.unpaid, summary.unpaid),
                          (MonthStatus.partial, summary.partial),
                          (MonthStatus.paid, summary.paid),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text('${status?.label ?? 'All'} $count'),
                              selected: _filter == status,
                              showCheckmark: false,
                              selectedColor: colors.inverseSurface,
                              labelStyle: TextStyle(
                                color: _filter == status
                                    ? colors.onInverseSurface
                                    : null,
                              ),
                              onSelected: (_) =>
                                  setState(() => _filter = status),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (summary != null && rows.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                summary.rows.isEmpty ? 'No students yet' : 'No students match',
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          sliver: SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (_, index) => _StudentTile(row: rows[index]),
          ),
        ),
      ],
    );
  }
}

class _StudentTile extends StatelessWidget {
  final StudentMonthRow row;
  const _StudentTile({required this.row});

  @override
  Widget build(BuildContext context) {
    final student = row.student;
    final theme = Theme.of(context);
    final subtitle = [
      if (student.rollId.isNotEmpty) 'Roll ${student.rollId}',
      if (row.outstandingToday > 0)
        'Due ${takaText(row.outstandingToday)}'
      else
        'Paid up',
    ].join(' · ');
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => PaymentFormScreen(studentId: student.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            children: [
              InitialsAvatar(student.name, status: row.status),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (!student.isActive)
                      const Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('Inactive'),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(row.status),
            ],
          ),
        ),
      ),
    );
  }
}
