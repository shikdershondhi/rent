import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coaching_controller.dart';
import '../widgets/management_form.dart';
import 'batch_detail_screen.dart';
import 'batch_form_screen.dart';

class BatchesScreen extends StatelessWidget {
  const BatchesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CoachingController>();
    if (!controller.isLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final batches = controller.batches;
    return Scaffold(
      body: batches.isEmpty
          ? const Center(child: Text('No batches yet'))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
              itemCount: batches.length,
              itemBuilder: (context, index) {
                final batch = batches[index];
                final count = controller.studentsIn(batch.id).length;
                final details = [
                  if (batch.classGrade.isNotEmpty) batch.classGrade,
                  '$count ${count == 1 ? 'student' : 'students'}',
                  '৳${feeText(batch.defaultMonthlyFee)} / month',
                ];
                return Card(
                    child: ListTile(
                  leading: Icon(Icons.groups_rounded,
                      color: Theme.of(context).colorScheme.secondary),
                  title: Text(batch.name),
                  subtitle: Text(details.join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              BatchDetailScreen(batchId: batch.id))),
                ));
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'addBatch',
        onPressed: () => Navigator.push(context,
            MaterialPageRoute<void>(builder: (_) => const BatchFormScreen())),
        icon: const Icon(Icons.add),
        label: const Text('Add batch'),
      ),
    );
  }
}
