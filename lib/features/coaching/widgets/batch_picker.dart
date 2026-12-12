import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme.dart';
import '../coaching_controller.dart';
import '../models/batch.dart';
import 'management_form.dart';

String _batchDetails(Batch batch, int count) =>
    '${takaText(batch.defaultMonthlyFee)} / month · $count ${count == 1 ? 'student' : 'students'}';

class BatchPickerCard extends StatelessWidget {
  const BatchPickerCard({
    this.batch,
    this.studentCount = 0,
    required this.onTap,
    super.key,
  });

  final Batch? batch;
  final int studentCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final selected = batch;
    final radius = BorderRadius.circular(18);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppTheme.primaryIndigo, Color(0xFF8B5CF6)],
          ),
          borderRadius: radius,
        ),
        child: InkWell(
          key: const Key('batch-picker-card'),
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                BatchBadge(name: selected?.name, onGradient: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selected?.name ?? 'Select a batch',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (selected != null)
                        Text(
                          _batchDetails(selected, studentCount),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (selected != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Text(
                        'Change',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                else
                  const Icon(Icons.expand_more, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BatchBadge extends StatelessWidget {
  const BatchBadge({required this.name, this.onGradient = false, super.key});

  final String? name;
  final bool onGradient;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = onGradient ? Colors.white : colors.onPrimaryContainer;
    final trimmedName = name?.trim() ?? '';
    return ExcludeSemantics(
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: onGradient ? Colors.white.withValues(alpha: 0.22) : null,
          gradient: onGradient
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [colors.primaryContainer, colors.tertiaryContainer],
                ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: trimmedName.isEmpty
            ? Icon(Icons.groups_outlined, color: color)
            : Text(
                trimmedName.characters.first.toUpperCase(),
                style: TextStyle(
                  color: color,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
      ),
    );
  }
}

Future<String?> showBatchPicker(BuildContext context, {String? selectedId}) {
  final controller = context.read<CoachingController>();
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              'Select batch',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          Flexible(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final batches = controller.batches;
                return ListView.builder(
                  shrinkWrap: true,
                  itemCount: batches.length,
                  itemBuilder: (context, index) {
                    final batch = batches[index];
                    final selected = selectedId == batch.id;
                    return ListTile(
                      key: Key('batch-option-${batch.id}'),
                      selected: selected,
                      leading: BatchBadge(name: batch.name),
                      title: Text(batch.name),
                      subtitle: Text(
                        _batchDetails(
                          batch,
                          controller.studentsIn(batch.id).length,
                        ),
                      ),
                      trailing: selected ? const Icon(Icons.check) : null,
                      onTap: () => Navigator.pop(context, batch.id),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
