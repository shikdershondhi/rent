import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../data/coaching_repository.dart';
import '../models/batch.dart';
import '../models/student.dart';
import '../widgets/batch_picker.dart';
import '../widgets/coaching_card.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/management_form.dart';
import '../widgets/month_picker.dart';
import '../widgets/stat_tile.dart';
import '../widgets/status_pill.dart';
import '../widgets/student_search_field.dart';
import 'batch_form_screen.dart';
import 'student_form_screen.dart';

enum _Action { edit, changeStatus, delete }

class BatchDetailScreen extends StatefulWidget {
  final String batchId;
  const BatchDetailScreen({super.key, required this.batchId});

  @override
  State<BatchDetailScreen> createState() => _BatchDetailScreenState();
}

class _BatchDetailScreenState extends State<BatchDetailScreen> {
  String _query = '';

  Future<bool> _confirmDelete(String title, String name) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text('Delete "$name"?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _batchAction(_Action action, Batch batch) async {
    if (action == _Action.edit) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => BatchFormScreen(batch: batch)),
      );
      return;
    }
    if (!await _confirmDelete('Delete batch?', batch.name) || !mounted) return;
    try {
      await context.read<CoachingController>().deleteBatch(batch.id);
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context);
      }
    } on CoachingException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _studentAction(_Action action, Student student) async {
    final controller = context.read<CoachingController>();
    try {
      switch (action) {
        case _Action.edit:
          await Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) =>
                  StudentFormScreen(batchId: widget.batchId, student: student),
            ),
          );
        case _Action.changeStatus:
          final month = await showMonthPickerDialog(
            context,
            title: student.isActive
                ? 'Inactive from which month?'
                : 'Reactivate from which month?',
          );
          if (month == null || !mounted) return;
          if (student.isActive) {
            await controller.deactivateStudent(student.id, month);
          } else {
            await controller.reactivateStudent(student.id, month);
          }
        case _Action.delete:
          if (!await _confirmDelete('Delete student?', student.name) ||
              !mounted)
            return;
          await controller.deleteStudent(student.id);
      }
    } on CoachingException catch (e) {
      if (!mounted) return;
      final offerInactive =
          action == _Action.delete &&
          student.isActive &&
          controller.paymentsOf(student.id).isNotEmpty;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          action: offerInactive
              ? SnackBarAction(
                  label: 'Mark inactive',
                  onPressed: () {
                    if (mounted) _studentAction(_Action.changeStatus, student);
                  },
                )
              : null,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CoachingController>();
    final batch = controller.batchById(widget.batchId);
    if (batch == null) {
      return const Scaffold(body: Center(child: Text('Batch not found.')));
    }
    final month = controller.currentMonth;
    final summary = controller.summaryFor(batch.id, month);
    final rows = summary.rows
        .where((row) => matchesStudentQuery(row.student, _query))
        .toList();
    final count = summary.rows.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(batch.name),
        actions: [
          PopupMenuButton<_Action>(
            tooltip: 'Batch actions',
            onSelected: (action) => _batchAction(action, batch),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _Action.edit, child: Text('Edit')),
              PopupMenuItem(value: _Action.delete, child: Text('Delete')),
            ],
          ),
        ],
      ),
      body: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CoachingSection(
                    children: [
                      Row(
                        children: [
                          BatchBadge(name: batch.name),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  month.label,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                Text(
                                  '$count ${count == 1 ? 'student' : 'students'} · ${takaText(batch.defaultMonthlyFee)} / month',
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      BatchTotalsRow(summary),
                    ],
                  ),
                  const SizedBox(height: 12),
                  StudentSearchField(
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ],
              ),
            ),
          ),
          if (rows.isEmpty)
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
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
            sliver: SliverList.separated(
              itemCount: rows.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final row = rows[index];
                final student = row.student;
                return CoachingCard(
                  child: ListTile(
                    leading: InitialsAvatar(student.name, status: row.status),
                    title: Text(student.name),
                    subtitle: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          [
                            if (student.rollId.isNotEmpty)
                              'Roll ${student.rollId}',
                            student.isActive ? 'Active' : 'Inactive',
                          ].join(' · '),
                        ),
                        StatusPill(row.status),
                      ],
                    ),
                    trailing: PopupMenuButton<_Action>(
                      tooltip: 'Student actions',
                      onSelected: (action) => _studentAction(action, student),
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: _Action.edit,
                          child: Text('Edit'),
                        ),
                        PopupMenuItem(
                          value: _Action.changeStatus,
                          child: Text(
                            student.isActive ? 'Mark inactive' : 'Reactivate',
                          ),
                        ),
                        const PopupMenuItem(
                          value: _Action.delete,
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
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'addStudent',
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => StudentFormScreen(batchId: batch.id),
          ),
        ),
        icon: const Icon(Icons.person_add),
        label: const Text('Add student'),
      ),
    );
  }
}
