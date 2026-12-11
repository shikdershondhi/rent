import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../data/coaching_repository.dart';
import '../models/student.dart';
import '../models/year_month.dart';
import '../widgets/management_form.dart';
import '../widgets/month_picker.dart';

class StudentFormScreen extends StatefulWidget {
  final String batchId;
  final Student? student;

  const StudentFormScreen({super.key, required this.batchId, this.student});

  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  final _form = GlobalKey<FormState>();
  late String _batchId;
  late YearMonth _startMonth;
  late double _initialFee;
  late String _name, _roll, _guardian, _phone, _notes;
  late double _fee;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final student = widget.student;
    final today = YearMonth.fromDate(DateTime.now());
    _batchId = student?.batchId ?? widget.batchId;
    _startMonth = student?.startMonth ?? today;
    _initialFee = student?.feeFor(today) ??
        context
            .read<CoachingController>()
            .batchById(_batchId)
            ?.defaultMonthlyFee ??
        0;
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() => _saving = true);
    final controller = context.read<CoachingController>();
    final original = widget.student;
    try {
      if (original == null) {
        await controller.addStudent(Student(
          id: '',
          batchId: _batchId,
          name: _name,
          rollId: _roll,
          guardianName: _guardian,
          phone: _phone,
          notes: _notes,
          startMonth: _startMonth,
          feeHistory: [FeeChange(fromMonth: _startMonth, amount: _fee)],
          inactivePeriods: [],
          createdAt: DateTime.now(),
        ));
      } else {
        YearMonth? effective;
        if (_fee != _initialFee) {
          effective = await showMonthPickerDialog(context,
              title: 'Apply from which month?');
          if (effective == null || !mounted) return;
        }
        final current = controller.studentById(original.id);
        if (current == null) {
          throw const CoachingException('Student not found.');
        }
        await controller.updateStudent(current.copyWith(
          batchId: _batchId,
          name: _name,
          rollId: _roll,
          guardianName: _guardian,
          phone: _phone,
          notes: _notes,
          startMonth: _startMonth,
        ));
        if (effective != null) {
          await controller.changeStudentFee(original.id, _fee, effective);
        }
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
            const SnackBar(content: Text('Could not save student.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final student = widget.student;
    final batches = context.watch<CoachingController>().batches;
    return ManagementForm(
      title: student == null ? 'Add student' : 'Edit student',
      formKey: _form,
      onSave: _saving ? null : _save,
      fields: [
        TextFormField(
            decoration: const InputDecoration(labelText: 'Student name'),
            initialValue: student?.name,
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Enter a student name.' : null,
            onSaved: (v) => _name = v!.trim()),
        TextFormField(
            decoration: const InputDecoration(labelText: 'Roll / ID'),
            initialValue: student?.rollId,
            onSaved: (v) => _roll = v!.trim()),
        TextFormField(
            decoration: const InputDecoration(labelText: 'Guardian name'),
            initialValue: student?.guardianName,
            onSaved: (v) => _guardian = v!.trim()),
        TextFormField(
            decoration: const InputDecoration(labelText: 'Phone'),
            initialValue: student?.phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSaved: (v) => _phone = v!.trim()),
        if (student != null)
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(labelText: 'Batch'),
            initialValue: _batchId,
            isExpanded: true,
            items: [
              for (final batch in batches)
                DropdownMenuItem(
                    value: batch.id,
                    child: Text(batch.name, overflow: TextOverflow.ellipsis))
            ],
            onChanged: (value) {
              if (value != null) _batchId = value;
            },
          ),
        MonthPickerField(
            label: 'Start month',
            value: _startMonth,
            onChanged: (v) => setState(() => _startMonth = v)),
        MonthlyFeeField(
            label: 'Monthly fee',
            initialFee: _initialFee,
            onSaved: (v) => _fee = v),
        TextFormField(
            decoration: const InputDecoration(labelText: 'Notes'),
            initialValue: student?.notes,
            maxLines: 2,
            onSaved: (v) => _notes = v!.trim()),
      ],
    );
  }
}
