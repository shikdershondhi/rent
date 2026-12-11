import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rent/features/coaching/data/coaching_repository.dart';
import 'package:rent/features/coaching/models/batch.dart';
import 'package:rent/features/coaching/models/payment.dart';
import 'package:rent/features/coaching/models/student.dart';
import 'package:rent/features/coaching/models/year_month.dart';
import 'package:shared_preferences/shared_preferences.dart';

final date = DateTime(2026, 1, 1);
const month = YearMonth(2026, 1);
final batch = Batch(
    id: '',
    name: 'Batch A',
    classGrade: '',
    session: '',
    schedule: '',
    notes: '',
    defaultMonthlyFee: 100,
    createdAt: date);
Student student(String batchId) => Student(
    id: '',
    batchId: batchId,
    name: 'Student A',
    rollId: '',
    guardianName: '',
    phone: '',
    notes: '',
    startMonth: month,
    feeHistory: const [FeeChange(fromMonth: month, amount: 100)],
    inactivePeriods: const [],
    createdAt: date);
Payment payment(String studentId) => Payment(
    id: '',
    studentId: studentId,
    invoiceId: 'ignored',
    paidOn: date,
    tuitionAmount: 100,
    extras: const [ChargeLine(label: 'Book', amount: 10)],
    note: '',
    coverageSnapshot: 'January',
    createdAt: date);

Matcher failsWith(String message) => throwsA(
    isA<CoachingException>().having((e) => e.message, 'message', message));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late CoachingRepository repo;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    repo = CoachingRepository();
    await repo.load();
  });

  test('CRUD survives reload, including a move and a payment edit', () async {
    final a = await repo.addBatch(batch);
    final b = await repo.addBatch(batch.copyWith(id: 'b', name: 'Batch B'));
    final s = await repo.addStudent(student(a.id));
    final p = await repo.addPayment(payment(s.id));
    expect([a.id, s.id, p.id], everyElement(isNotEmpty));
    expect(b.id, 'b');
    expect(p.invoiceId, 'CF-00001');
    await repo.updateBatch(b.copyWith(name: 'Renamed'));
    await repo.updateStudent(s.copyWith(batchId: b.id));
    await repo
        .updatePayment(p.copyWith(invoiceId: 'ignored', tuitionAmount: 25));
    repo = CoachingRepository();
    await repo.load();
    expect(repo.batches.last.name, 'Renamed');
    expect(repo.studentsIn(a.id), isEmpty);
    expect(repo.studentsIn(b.id).single.toJson(),
        s.copyWith(batchId: b.id).toJson());
    expect(repo.paymentsOf(s.id).single.toJson(),
        p.copyWith(tuitionAmount: 25).toJson());
    expect(repo.batches.clear, throwsUnsupportedError);
    expect(repo.students.clear, throwsUnsupportedError);
    expect(repo.payments.clear, throwsUnsupportedError);

    await expectLater(repo.deleteBatch(b.id),
        failsWith('Remove or move the 1 students first.'));
    await expectLater(repo.deleteStudent(s.id),
        failsWith('This student has payments. Mark them inactive instead.'));
    await repo.deletePayment(p.id);
    await repo.deleteStudent(s.id);
    await repo.deleteBatch(b.id);
    await repo.load();
    expect(repo.batches.single.id, a.id);
    expect(repo.students, isEmpty);
    expect(repo.payments, isEmpty);
    expect(repo.invoiceCounter, 1);
  });

  test('rejected names and student moves preserve stored records', () async {
    final a = await repo.addBatch(batch);
    final b = await repo.addBatch(batch.copyWith(name: 'Other'));
    const duplicate = 'A batch with this name already exists.';
    await expectLater(
        repo.addBatch(batch.copyWith(name: ' batch a ')), failsWith(duplicate));
    await expectLater(
        repo.updateBatch(b.copyWith(name: 'BATCH A')), failsWith(duplicate));
    await repo.updateBatch(a.copyWith(name: 'BATCH A'));
    await expectLater(
        repo.addStudent(student('missing')), failsWith('Batch not found.'));
    final s = await repo.addStudent(student(a.id));
    await expectLater(repo.updateStudent(s.copyWith(batchId: 'missing')),
        failsWith('Batch not found.'));
    await repo.load();
    expect(repo.batches.map((b) => b.name), ['BATCH A', 'Other']);
    expect(repo.studentsIn(a.id).single.id, s.id);
  });

  test('invoice sequence survives deletion and concurrent adds', () async {
    final a = await repo.addBatch(batch);
    final s = await repo.addStudent(student(a.id));
    final records = await Future.wait(
        [repo.addPayment(payment(s.id)), repo.addPayment(payment(s.id))]);
    expect(records.map((p) => p.invoiceId), ['CF-00001', 'CF-00002']);
    await repo.deletePayment(records.last.id);
    await repo.load();
    expect((await repo.addPayment(payment(s.id))).invoiceId, 'CF-00003');
  });

  test('legacy counter seeds only a missing database', () async {
    SharedPreferences.setMockInitialValues({'coaching_invoice_counter_v1': 7});
    await repo.load();
    final a = await repo.addBatch(batch);
    final s = await repo.addStudent(student(a.id));
    expect((await repo.addPayment(payment(s.id))).invoiceId, 'CF-00008');
    await repo.load();
    expect(repo.invoiceCounter, 8);
  });

  for (final corrupt in [
    '{not json',
    jsonEncode({
      'schemaVersion': 1,
      'batches': [batch.toJson()],
      'students': [{}],
      'payments': [],
      'invoiceCounter': 9
    })
  ]) {
    test('invalid database is preserved, backed up and blocks writes: $corrupt',
        () async {
      await repo.addBatch(batch);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('coaching_db_v1', corrupt);
      await prefs.setInt('coaching_invoice_counter_v1', 7);
      await repo.load();
      expect(repo.loadFailed, isTrue);
      expect(repo.batches, isEmpty);
      expect(repo.students, isEmpty);
      expect(repo.payments, isEmpty);
      expect(repo.invoiceCounter, 0);
      expect(prefs.getString('coaching_db_v1'), corrupt);
      final copies = prefs
          .getKeys()
          .where((k) => k.startsWith('coaching_db_v1_corrupt_'))
          .toList();
      expect(copies, hasLength(1));
      expect(prefs.getString(copies.single), corrupt);
      await expectLater(
          repo.addBatch(batch),
          failsWith('Coaching data could not be loaded. '
              'Restore a backup to continue.'));
      expect(prefs.getString('coaching_db_v1'), corrupt);
      expect(prefs.getKeys().where((k) => k.startsWith('coaching_db_v1_')),
          hasLength(1));
    });
  }

  test('negative tuition and extras fail on both add and update', () async {
    final a = await repo.addBatch(batch);
    final s = await repo.addStudent(student(a.id));
    final p = await repo.addPayment(payment(s.id));
    for (final invalid in [
      p.copyWith(tuitionAmount: -1),
      p.copyWith(extras: const [ChargeLine(label: 'Book', amount: -1)])
    ]) {
      final failure = failsWith('Amounts cannot be negative.');
      await expectLater(repo.addPayment(invalid.copyWith(id: '')), failure);
      await expectLater(repo.updatePayment(invalid), failure);
    }
    await repo.load();
    expect(repo.invoiceCounter, 1);
    expect(repo.payments.single.toJson(), p.toJson());
  });
}
