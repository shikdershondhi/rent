import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../data/coaching_repository.dart';
import '../models/batch.dart';
import '../models/student.dart';
import '../widgets/month_picker.dart';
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
                  child: const Text('Cancel')),
              TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delete')),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _batchAction(_Action action, Batch batch) async {
    if (action == _Action.edit) {
      await Navigator.push(
          context,
          MaterialPageRoute<void>(
              builder: (_) => BatchFormScreen(batch: batch)));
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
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
                  builder: (_) => StudentFormScreen(
                      batchId: widget.batchId, student: student)));
        case _Action.changeStatus:
          final month = await showMonthPickerDialog(context,
              title: student.isActive
                  ? 'Inactive from which month?'
                  : 'Reactivate from which month?');
          if (month == null || !mounted) return;
          if (student.isActive) {
            await controller.deactivateStudent(student.id, month);
          } else {
            await controller.reactivateStudent(student.id, month);
          }
        case _Action.delete:
          if (!await _confirmDelete('Delete student?', student.name) ||
              !mounted) return;
          await controller.deleteStudent(student.id);
      }
    } on CoachingException catch (e) {
      if (!mounted) return;
      final offerInactive = action == _Action.delete &&
          student.isActive &&
          controller.paymentsOf(student.id).isNotEmpty;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.message),
        action: offerInactive
            ? SnackBarAction(
                label: 'Mark inactive',
                onPressed: () {
                  if (mounted) _studentAction(_Action.changeStatus, student);
                })
            : null,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CoachingController>();
    final batch = controller.batchById(widget.batchId);
    if (batch == null) {
      return const Scaffold(body: Center(child: Text('Batch not found.')));
    }
    final students = controller
        .studentsIn(batch.id)
        .where((student) =>
            student.name.toLowerCase().contains(_query) ||
            student.rollId.toLowerCase().contains(_query))
        .toList();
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
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: TextField(
            decoration: const InputDecoration(
                labelText: 'Search students', prefixIcon: Icon(Icons.search)),
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
        ),
        Expanded(
            child: students.isEmpty
                ? Center(
                    child: Text(_query.isEmpty
                        ? 'No students yet'
                        : 'No matching students'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                    itemCount: students.length,
                    itemBuilder: (context, index) {
                      final student = students[index];
                      return Card(
                          child: ListTile(
                        title: Text(student.name),
                        subtitle: Text([
                          if (student.rollId.isNotEmpty) student.rollId,
                          student.isActive ? 'Active' : 'Inactive'
                        ].join(' · ')),
                        trailing: PopupMenuButton<_Action>(
                          tooltip: 'Student actions',
                          onSelected: (action) =>
                              _studentAction(action, student),
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                                value: _Action.edit, child: Text('Edit')),
                            PopupMenuItem(
                                value: _Action.changeStatus,
                                child: Text(student.isActive
                                    ? 'Mark inactive'
                                    : 'Reactivate')),
                            const PopupMenuItem(
                                value: _Action.delete, child: Text('Delete')),
                          ],
                        ),
                      ));
                    },
                  )),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'addStudent',
        onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => StudentFormScreen(batchId: batch.id))),
        icon: const Icon(Icons.person_add),
        label: const Text('Add student'),
      ),
    );
  }
}
