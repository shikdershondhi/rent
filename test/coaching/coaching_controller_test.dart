import 'package:flutter_test/flutter_test.dart';
import 'package:rent/features/coaching/coaching_controller.dart';
import 'package:rent/features/coaching/data/coaching_repository.dart';
import 'package:rent/features/coaching/domain/fee_ledger.dart';
import 'package:rent/features/coaching/models/batch.dart';
import 'package:rent/features/coaching/models/payment.dart';
import 'package:rent/features/coaching/models/student.dart';
import 'package:rent/features/coaching/models/year_month.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const jan = YearMonth(2026, 1);
  const feb = YearMonth(2026, 2);
  const mar = YearMonth(2026, 3);
  late CoachingController controller;
  final batch = Batch(
    id: 'batch',
    name: 'Sample batch',
    classGrade: '',
    session: '',
    schedule: '',
    notes: '',
    defaultMonthlyFee: 1000,
    createdAt: DateTime(2026),
  );

  Future<Student> enroll(String id) => controller.addStudent(
    Student(
      id: id,
      batchId: batch.id,
      name: id,
      rollId: '',
      guardianName: '',
      phone: '',
      notes: '',
      startMonth: jan,
      feeHistory: const [FeeChange(fromMonth: jan, amount: 1000)],
      inactivePeriods: const [],
      createdAt: DateTime(2026),
    ),
  );

  Future<Payment> pay(String id, double amount) => controller.recordPayment(
    studentId: id,
    tuitionAmount: amount,
    paidOn: DateTime(2026, 3, 1),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'coaching_history_v1': <String>['Sample older invoice'],
      'coaching_invoice_counter_v1': 9,
    });
    controller = CoachingController(clock: () => mar);
    addTearDown(controller.dispose);
  });

  test(
    'notifies after committing a batch and propagates rejected writes',
    () async {
      expect(controller.isLoaded, isFalse);
      await controller.load();
      expect(controller.isLoaded, isTrue);
      final counts = <int>[];
      controller.addListener(() => counts.add(controller.batches.length));
      final stored = await controller.addBatch(batch);
      expect(controller.batchById(stored.id)?.name, batch.name);
      await expectLater(
        controller.addBatch(batch),
        throwsA(isA<CoachingException>()),
      );
      expect(counts, [1]);
    },
  );

  test(
    'receipt snapshots show cumulative coverage, including concurrent payments',
    () async {
      await controller.load();
      await controller.addBatch(batch);
      await enroll('first');
      final receipts = await Future.wait([
        pay('first', 1500),
        pay('first', 250.25),
      ]);
      expect(
        receipts.first.coverageSnapshot,
        'Jan 2026 (full), Feb 2026 (500 of 1000)',
      );
      expect(receipts.last.coverageSnapshot, 'Feb 2026 (750.25 of 1000)');
      await pay('first', 1250);
      expect((await pay('first', 100)).coverageSnapshot, 'Advance credit');
      expect(controller.ledgerFor('first', asOf: mar).advanceCredit, 100.25);
    },
  );

  test(
    'summary counts billable students and reports total outstanding today',
    () async {
      await controller.load();
      await controller.addBatch(batch);
      for (final id in ['paid', 'partial', 'unpaid']) {
        await enroll(id);
      }
      await pay('paid', 1000);
      await pay('partial', 500);
      final summary = controller.summaryFor(batch.id, jan);
      expect([summary.paid, summary.partial, summary.unpaid], [1, 1, 1]);
      expect(summary.expected, 3000);
      expect(summary.collected, 1500);
      final row = summary.rows.singleWhere(
        (row) => row.student.id == 'partial',
      );
      expect(row.status, MonthStatus.partial);
      expect([row.fee, row.covered, row.outstandingToday], [1000, 500, 2500]);
    },
  );

  test(
    'inactive months are excluded and reactivation resumes at the changed fee',
    () async {
      await controller.load();
      await controller.addBatch(batch);
      await enroll('first');
      await controller.deactivateStudent('first', feb);
      final inactive = controller.summaryFor(batch.id, feb);
      expect(inactive.expected, 0);
      expect(inactive.unpaid, 0);
      expect(inactive.rows.single.status, MonthStatus.notBillable);
      await controller.changeStudentFee('first', 800, mar);
      await controller.changeStudentFee('first', 750, mar);
      await controller.reactivateStudent('first', mar);
      final student = controller.studentById('first')!;
      expect(student.inactivePeriods.single.to, feb);
      expect(student.feeHistory.length, 2);
      expect(controller.summaryFor(batch.id, jan).expected, 1000);
      expect(controller.summaryFor(batch.id, feb).expected, 0);
      expect(controller.summaryFor(batch.id, mar).expected, 750);
    },
  );

  test(
    'clearing legacy history preserves the database, receipts and numbering',
    () async {
      await controller.load();
      await controller.addBatch(batch);
      await enroll('first');
      final receipt = await pay('first', 250);
      expect(receipt.invoiceId, 'CF-00010');
      expect(controller.legacyHistory, ['Sample older invoice']);
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString('coaching_db_v1');
      await controller.clearLegacyHistory();
      expect(prefs.containsKey('coaching_history_v1'), isFalse);
      expect(prefs.getString('coaching_db_v1'), stored);
      expect(prefs.getInt('coaching_invoice_counter_v1'), 9);
      await controller.load();
      expect(controller.legacyHistory, isEmpty);
      expect(controller.paymentsOf('first').single.id, receipt.id);
      final next = await pay('first', 500);
      expect(next.invoiceId, 'CF-00011');
      expect(controller.allPaymentsNewestFirst.first.id, next.id);
    },
  );

  test('editing a payment recomputes its receipt coverage', () async {
    await controller.load();
    await controller.addBatch(batch);
    await enroll('first');
    final receipt = await pay('first', 1500);
    expect(receipt.coverageSnapshot, 'Jan 2026 (full), Feb 2026 (500 of 1000)');
    await controller.updatePayment(receipt.copyWith(tuitionAmount: 500));
    final edited = controller.paymentsOf('first').single;
    expect(edited.coverageSnapshot, 'Jan 2026 (500 of 1000)');
    expect(edited.invoiceId, receipt.invoiceId);
  });

  test('undecodable database sets loadFailed and blocks writes', () async {
    SharedPreferences.setMockInitialValues({'coaching_db_v1': '{broken'});
    await controller.load();
    expect(controller.isLoaded, isTrue);
    expect(controller.loadFailed, isTrue);
    await expectLater(
      controller.addBatch(batch),
      throwsA(
        isA<CoachingException>().having(
          (e) => e.message,
          'message',
          'Coaching data could not be loaded. Restore a backup to continue.',
        ),
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('coaching_db_v1'), '{broken');
  });

  test(
    'recording and editing ticked months updates the stored receipt',
    () async {
      await controller.load();
      await controller.addBatch(batch);
      await enroll('Student A');
      final receipt = await controller.recordPayment(
        studentId: 'Student A',
        tuitionAmount: 1000,
        paidOn: DateTime(2026, 3, 1),
        forMonths: [feb],
      );
      expect(receipt.coverageSnapshot, 'Feb 2026 (full)');
      final apr = mar.next();
      await controller.updatePayment(receipt.copyWith(forMonths: [apr]));
      await controller.load();
      final edited = controller.paymentsOf('Student A').single;
      expect(edited.forMonths, [apr]);
      expect(edited.coverageSnapshot, 'Apr 2026 (full)');
    },
  );

  test(
    'editing keeps billable ticks covered by later payments or beyond the grid',
    () async {
      await controller.load();
      await controller.addBatch(batch);
      final student = await enroll('Student A');
      const august = YearMonth(2026, 8);
      final payment = await controller.recordPayment(
        studentId: student.id,
        tuitionAmount: 1000,
        paidOn: DateTime(2026, 1, 5),
        forMonths: [jan.previous(), jan, august],
      );
      await pay(student.id, 2000);
      final months = controller.payableMonths(
        student.id,
        excludingPaymentId: payment.id,
      );
      expect(months.map((m) => m.month), [
        jan,
        ...YearMonth.range(mar, const YearMonth(2026, 6)),
        august,
      ]);
      expect(months.map((m) => m.remaining), [0, 1000, 1000, 1000, 1000, 1000]);
    },
  );

  test(
    'payable months show remaining fees through current month plus three',
    () async {
      await controller.load();
      await controller.addBatch(batch);
      await enroll('Student A');
      final apr = mar.next();
      final may = apr.next();
      final jun = may.next();
      await controller.deactivateStudent('Student A', may);
      await controller.reactivateStudent('Student A', jun);
      await controller.changeStudentFee('Student A', 800, apr);
      final receipt = await controller.recordPayment(
        studentId: 'Student A',
        tuitionAmount: 1000,
        paidOn: DateTime(2026, 3, 1),
        forMonths: [feb],
      );
      await controller.recordPayment(
        studentId: 'Student A',
        tuitionAmount: 250.25,
        paidOn: DateTime(2026, 3, 2),
        forMonths: [apr],
      );
      final months = controller.payableMonths('Student A');
      expect(months.map((m) => m.month), [jan, mar, apr, jun]);
      expect(months.map((m) => m.isFuture), [false, false, true, true]);
      expect(months.map((m) => m.fee), [1000, 1000, 800, 800]);
      expect(months.map((m) => m.remaining), [1000, 1000, 549.75, 800]);
      final editing = controller.payableMonths(
        'Student A',
        excludingPaymentId: receipt.id,
      );
      expect(editing.map((m) => m.month), [jan, feb, mar, apr, jun]);
      expect(editing[1].remaining, 1000);
    },
  );
}
