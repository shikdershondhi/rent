import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../data/coaching_repository.dart';
import '../models/batch.dart';
import '../widgets/management_form.dart';

class BatchFormScreen extends StatefulWidget {
  final Batch? batch;
  const BatchFormScreen({super.key, this.batch});

  @override
  State<BatchFormScreen> createState() => _BatchFormScreenState();
}

class _BatchFormScreenState extends State<BatchFormScreen> {
  final _form = GlobalKey<FormState>();
  late String _name, _classGrade, _session, _schedule, _notes;
  late double _fee;
  bool _saving = false;

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() => _saving = true);
    final controller = context.read<CoachingController>();
    final original = widget.batch;
    final batch = Batch(
      id: original?.id ?? '',
      name: _name,
      classGrade: _classGrade,
      session: _session,
      schedule: _schedule,
      notes: _notes,
      defaultMonthlyFee: _fee,
      createdAt: original?.createdAt ?? DateTime.now(),
    );
    try {
      if (original == null) {
        await controller.addBatch(batch);
      } else {
        await controller.updateBatch(batch);
      }
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context);
      }
    } on CoachingException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not save batch.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final batch = widget.batch;
    return ManagementForm(
      title: batch == null ? 'Add batch' : 'Edit batch',
      formKey: _form,
      onSave: _saving ? null : _save,
      fields: [
        TextFormField(
            decoration: const InputDecoration(labelText: 'Batch name'),
            initialValue: batch?.name,
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Enter a batch name.' : null,
            onSaved: (v) => _name = v!.trim()),
        TextFormField(
            decoration: const InputDecoration(labelText: 'Class / grade'),
            initialValue: batch?.classGrade,
            onSaved: (v) => _classGrade = v!.trim()),
        TextFormField(
            decoration: const InputDecoration(labelText: 'Session'),
            initialValue: batch?.session,
            onSaved: (v) => _session = v!.trim()),
        TextFormField(
            decoration: const InputDecoration(labelText: 'Schedule'),
            initialValue: batch?.schedule,
            onSaved: (v) => _schedule = v!.trim()),
        MonthlyFeeField(
            label: 'Default monthly fee',
            initialFee: batch?.defaultMonthlyFee ?? 0,
            onSaved: (v) => _fee = v),
        TextFormField(
            decoration: const InputDecoration(labelText: 'Notes'),
            initialValue: batch?.notes,
            maxLines: 2,
            onSaved: (v) => _notes = v!.trim()),
      ],
    );
  }
}
