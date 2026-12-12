import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rent/core/theme.dart';
import 'package:rent/features/coaching/coaching_controller.dart';
import 'package:rent/features/coaching/coaching_screen.dart';
import 'package:rent/features/coaching/domain/batch_summary.dart';
import 'package:rent/features/coaching/models/batch.dart';
import 'package:rent/features/coaching/models/student.dart';
import 'package:rent/features/coaching/models/payment.dart';
import 'package:rent/features/coaching/screens/payment_form_screen.dart';
import 'package:rent/features/coaching/models/year_month.dart';
import 'package:rent/features/coaching/widgets/stat_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

// Exercises the display boundary independently of the ledger's allocation cap.
class _SurplusController extends CoachingController {
  _SurplusController(YearMonth month) : super(clock: () => month);

  @override
  BatchMonthSummary summaryFor(String batchId, [YearMonth? month]) {
    return BatchMonthSummary([
      for (final row in super.summaryFor(batchId, month).rows)
        StudentMonthRow(
          student: row.student,
          status: row.status,
          fee: row.fee,
          covered: row.fee + 100,
          outstandingToday: 0,
        ),
    ]);
  }
}

Future<CoachingController> openCollection(
  WidgetTester tester,
  YearMonth month, {
  YearMonth? startMonth,
  ThemeData? theme,
  CoachingController? seededController,
}) async {
  final controller = seededController ?? CoachingController(clock: () => month);
  await controller.load();
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: controller,
      child: MaterialApp(theme: theme, home: const CoachingScreen()),
    ),
  );
  final batch = await controller.addBatch(
    Batch(
      id: '',
      name: 'Evening',
      classGrade: '',
      session: '',
      schedule: '',
      notes: '',
      defaultMonthlyFee: 1000,
      createdAt: DateTime(2025),
    ),
  );
  final start = startMonth ?? month;
  await controller.addStudent(
    Student(
      id: '',
      batchId: batch.id,
      name: 'Mina',
      rollId: '17',
      guardianName: '',
      phone: '',
      notes: '',
      startMonth: start,
      feeHistory: [FeeChange(fromMonth: start, amount: 1000)],
      inactivePeriods: [],
      createdAt: DateTime(2025),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('Evening'), findsOneWidget);
  await tap(tester, find.byKey(const Key('batch-picker-card')));
  expect(find.text('Select batch'), findsOneWidget);
  await tap(tester, find.byKey(Key('batch-option-${batch.id}')));
  return controller;
}

Future<void> enter(WidgetTester tester, String label, String value) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('monthly due is zero when collected exceeds expected', (
    tester,
  ) async {
    const month = YearMonth(2025, 4);
    await openCollection(
      tester,
      month,
      seededController: _SurplusController(month),
    );
    expect(
      find.descendant(
        of: find.widgetWithText(StatTile, 'Due Apr'),
        matching: find.text('৳0'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('searching for a missing student shows the empty result', (
    tester,
  ) async {
    await openCollection(tester, const YearMonth(2025, 4));
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(TextField)).label,
      contains('Search students'),
    );
    expect(find.text('No students match'), findsOneWidget);
    expect(find.text('Mina'), findsNothing);
    await tester.enterText(find.byType(TextField), '17');
    await tester.pumpAndSettle();
    expect(find.text('Mina'), findsOneWidget);
  });

  testWidgets(
    'filters by current status and shows monthly totals independent of arrears',
    (tester) async {
      const month = YearMonth(2025, 4);
      final controller = await openCollection(
        tester,
        month,
        startMonth: month.previous(),
      );
      final batch = controller.batches.single;
      final mina = controller.studentsIn(batch.id).single;
      final paid = await controller.addStudent(
        mina.copyWith(id: '', name: 'Sam', rollId: '02'),
      );
      await controller.recordPayment(
        studentId: paid.id,
        tuitionAmount: 2000,
        paidOn: DateTime(2025, 4),
      );
      final partial = await controller.addStudent(
        mina.copyWith(id: '', name: 'Robin', rollId: '03'),
      );
      await controller.recordPayment(
        studentId: partial.id,
        tuitionAmount: 1250,
        paidOn: DateTime(2025, 4),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.widgetWithText(StatTile, 'Collected Apr'),
          matching: find.text('৳1,250'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.widgetWithText(StatTile, 'Due Apr'),
          matching: find.text('৳1,750'),
        ),
        findsOneWidget,
      );
      expect(find.text('Partial 1'), findsOneWidget);
      expect(find.text('Paid 1'), findsOneWidget);
      await tap(tester, find.text('Unpaid 1'));
      expect(find.text('Roll 17 · Due ৳2,000'), findsOneWidget);
      expect(find.text('Sam'), findsNothing);
      expect(find.text('Robin'), findsNothing);
      await tap(tester, find.text('All 3'));
      expect(find.text('Sam'), findsOneWidget);
    },
  );

  testWidgets(
    'switches batches in the sheet and remembers the selection across tabs',
    (tester) async {
      final controller = await openCollection(tester, const YearMonth(2025, 4));
      final second = await controller.addBatch(
        controller.batches.single.copyWith(id: '', name: 'Morning'),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('batch-picker-card')));
      expect(find.text('৳1,000 / month · 0 students'), findsOneWidget);
      await tap(tester, find.byKey(Key('batch-option-${second.id}')));
      await tap(tester, find.text('Batches'));
      await tap(tester, find.text('Collect Fee'));
      expect(find.text('Morning'), findsOneWidget);
      expect(find.text('No students yet'), findsOneWidget);
      expect(find.text('Mina'), findsNothing);
    },
  );

  testWidgets(
    'selecting months sums their remaining fees and saves them on the receipt',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const month = YearMonth(2025, 11);
      final controller = await openCollection(
        tester,
        month,
        startMonth: month.previous(),
        theme: AppTheme.darkTheme,
      );
      final student = controller
          .studentsIn(controller.batches.single.id)
          .single;
      await controller.recordPayment(
        studentId: student.id,
        tuitionAmount: 250,
        paidOn: DateTime(2025, 10),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Mina'));
      expect(find.text('1750'), findsOneWidget);
      final october = find.byKey(const Key('month-2025-10'));
      final december = find.byKey(const Key('month-2025-12'));
      expect(
        find.descendant(of: october, matching: find.text('৳750')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: december, matching: find.text('advance')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('month-2026-01')),
          matching: find.text('Jan 2026'),
        ),
        findsOneWidget,
      );
      await tap(tester, december);
      expect(find.text('1000'), findsOneWidget);
      await tap(tester, october);
      expect(find.text('1750'), findsOneWidget);
      expect(find.text('Oct + Dec fee  ৳1,750'), findsOneWidget);
      await tap(tester, find.text('Save & show receipt'));
      final saved = controller
          .paymentsOf(student.id)
          .singleWhere((payment) => payment.tuitionAmount == 1750);
      expect(saved.forMonths, [month.previous(), month.next()]);
      expect(
        find.text('Covers: Oct 2025 (full), Dec 2025 (full)'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'clearing the last month restores outstanding and saves automatic coverage',
    (tester) async {
      const month = YearMonth(2025, 4);
      final controller = await openCollection(
        tester,
        month,
        startMonth: month.previous(),
      );
      await tap(tester, find.text('Mina'));
      final april = find.byKey(const Key('month-2025-04'));
      await tap(tester, april);
      expect(find.text('1000'), findsOneWidget);
      await tap(tester, april);
      expect(find.text('2000'), findsOneWidget);
      await tap(tester, find.text('Save & show receipt'));
      final payment = controller.allPaymentsNewestFirst.single;
      expect(payment.forMonths, isEmpty);
      expect(payment.tuitionAmount, 2000);
    },
  );

  testWidgets('editing can clear a tick covered by a later automatic payment', (
    tester,
  ) async {
    const jan = YearMonth(2026, 1);
    final controller = await openCollection(
      tester,
      const YearMonth(2026, 3),
      startMonth: jan,
    );
    final student = controller.studentsIn(controller.batches.single.id).single;
    final original = await controller.recordPayment(
      studentId: student.id,
      tuitionAmount: 1000,
      paidOn: DateTime(2026, 1, 5),
      forMonths: [jan.previous(), jan],
    );
    await controller.recordPayment(
      studentId: student.id,
      tuitionAmount: 2000,
      paidOn: DateTime(2026, 1, 10),
    );
    Navigator.of(tester.element(find.text('Mina'))).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            PaymentFormScreen(studentId: student.id, payment: original),
      ),
    );
    await tester.pumpAndSettle();
    final january = find.byKey(const Key('month-2026-01'));
    final check = find.descendant(
      of: january,
      matching: find.byIcon(Icons.check),
    );
    expect(check, findsOneWidget);
    await tap(tester, january);
    expect(check, findsNothing);
    expect(find.text('1000'), findsOneWidget);
    await tap(tester, find.text('Save changes'));
    final saved = controller
        .paymentsOf(student.id)
        .singleWhere((p) => p.id == original.id);
    expect(saved.forMonths, isEmpty);
    expect(saved.tuitionAmount, 1000);
  });

  testWidgets(
    'a manual amount survives additional edits after choosing a month',
    (tester) async {
      const month = YearMonth(2025, 4);
      final controller = await openCollection(tester, month);
      await tap(tester, find.text('Mina'));
      await tap(tester, find.byKey(const Key('month-2025-05')));
      await enter(tester, 'Amount', '450.25');
      await tap(tester, find.text('Add charge'));
      await tap(tester, find.byTooltip('Remove charge'));
      await enter(tester, 'Note', 'First installment');
      await tap(tester, find.text('Save & show receipt'));
      final saved = controller.allPaymentsNewestFirst.single;
      expect(saved.forMonths, [month.next()]);
      expect(saved.tuitionAmount, 450.25);
      expect(find.text('Covers: May 2025 (450.25 of 1000)'), findsOneWidget);
    },
  );

  testWidgets(
    'editing preselects a month paid by this payment and saves changed months',
    (tester) async {
      const month = YearMonth(2025, 4);
      final controller = await openCollection(tester, month);
      final student = controller
          .studentsIn(controller.batches.single.id)
          .single;
      final payment = await controller.recordPayment(
        studentId: student.id,
        tuitionAmount: 1000,
        paidOn: DateTime(2025, 4),
        forMonths: [month],
      );
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('Mina'))).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              PaymentFormScreen(studentId: student.id, payment: payment),
        ),
      );
      await tester.pumpAndSettle();
      final april = find.byKey(const Key('month-2025-04'));
      expect(
        find.descendant(of: april, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      await tap(tester, april);
      await tap(tester, find.byKey(const Key('month-2025-05')));
      await tap(tester, find.text('Save changes'));
      expect(controller.allPaymentsNewestFirst.single.forMonths, [
        month.next(),
      ]);
      expect(find.text('Covers: May 2025 (full)'), findsOneWidget);
    },
  );

  testWidgets('collects the current monthly fee and opens its receipt', (
    tester,
  ) async {
    final month = YearMonth.fromDate(DateTime.now());
    final controller = await openCollection(tester, month);
    expect(find.text('UNPAID'), findsOneWidget);
    await tap(tester, find.text('Mina'));
    expect(find.text('1000'), findsOneWidget);
    await tap(tester, find.text('Save & show receipt'));
    expect(find.text('Coaching Receipt'), findsOneWidget);
    expect(find.textContaining('CF-00001'), findsOneWidget);
    expect(find.textContaining('(full)'), findsOneWidget);
    expect(find.text('Dues as of today: ৳0'), findsOneWidget);
    expect(controller.allPaymentsNewestFirst.single.tuitionAmount, 1000);
    await tap(tester, find.text('Close'));
    expect(find.text('PAID'), findsOneWidget);
  });

  testWidgets(
    'keeps the batch selection and collects arrears for an inactive student',
    (tester) async {
      const month = YearMonth(2025, 4);
      final controller = await openCollection(
        tester,
        month,
        startMonth: month.previous(),
      );
      final student = controller
          .studentsIn(controller.batches.single.id)
          .single;
      await controller.recordPayment(
        studentId: student.id,
        tuitionAmount: 250,
        paidOn: DateTime(month.year, month.month, 1),
      );
      await controller.deactivateStudent(student.id, month);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Batches'));
      await tap(tester, find.text('Collect Fee'));
      expect(find.text('Inactive'), findsOneWidget);
      await tap(tester, find.text('Mina'));
      expect(find.text('750'), findsOneWidget);
      expect(find.byKey(Key('month-${month.previous().key}')), findsOneWidget);
      expect(find.byKey(Key('month-${month.key}')), findsNothing);
      await tap(tester, find.text('Save & show receipt'));
      expect(find.textContaining('CF-00002'), findsOneWidget);
      expect(find.text('Dues as of today: ৳0'), findsOneWidget);
      await tap(tester, find.text('Close'));
      await tap(tester, find.text('Mina'));
      expect(find.text('1000'), findsOneWidget);
      expect(find.text('No months due'), findsOneWidget);
    },
  );

  testWidgets(
    'validates amounts and saves rounded extras without paying tuition',
    (tester) async {
      const month = YearMonth(2025, 4);
      final controller = await openCollection(tester, month);
      await tap(tester, find.text('Mina'));
      for (final value in ['NaN', '-1', '0.001']) {
        await enter(tester, 'Amount', value);
        await tap(tester, find.text('Save & show receipt'));
        expect(find.text('Enter an amount'), findsOneWidget);
      }
      await tap(tester, find.text('Add charge'));
      await tap(tester, find.text('Add charge'));
      await tap(tester, find.byTooltip('Remove charge').first);
      await enter(tester, 'Charge label', 'Books');
      await enter(tester, 'Extra amount', 'Infinity');
      await tap(tester, find.text('Save & show receipt'));
      expect(find.text('Enter an amount'), findsOneWidget);
      expect(controller.allPaymentsNewestFirst, isEmpty);
      await enter(tester, 'Extra amount', '20.456');
      await enter(tester, 'Note', 'Workbook');
      await tap(tester, find.text('Save & show receipt'));
      final saved = controller.allPaymentsNewestFirst.single;
      expect(saved.tuitionAmount, 0);
      expect(saved.extras.single.amount, 20.46);
      expect(find.text('Books'), findsOneWidget);
      expect(find.text('Workbook'), findsOneWidget);
      expect(find.text('৳20.46'), findsNWidgets(2));
      expect(find.text('Dues as of today: ৳1000'), findsOneWidget);
    },
  );

  testWidgets(
    'editing preserves invoice, refreshes coverage and shows the updated balance',
    (tester) async {
      const month = YearMonth(2025, 4);
      final controller = await openCollection(tester, month);
      final student = controller
          .studentsIn(controller.batches.single.id)
          .single;
      final original = await controller.recordPayment(
        studentId: student.id,
        tuitionAmount: 400,
        extras: [const ChargeLine(label: 'Exam', amount: 75)],
        paidOn: DateTime(2025, 4, 2),
        note: 'First installment',
      );
      await tester.pumpAndSettle();
      final navigator = Navigator.of(tester.element(find.text('Mina')));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              PaymentFormScreen(studentId: student.id, payment: original),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('400'), findsOneWidget);
      expect(find.text('75'), findsOneWidget);
      expect(find.text('Exam'), findsOneWidget);
      expect(find.text('First installment'), findsOneWidget);
      final april = find.byKey(const Key('month-2025-04'));
      await tap(tester, april);
      expect(find.text('1000'), findsOneWidget);
      await tap(tester, april);
      expect(find.text('400'), findsOneWidget);
      await enter(tester, 'Amount', '1150.678');
      await tap(tester, find.text('Save changes'));
      expect(find.text('Covers: Apr 2025 (full)'), findsOneWidget);
      expect(find.text('Advance credit: ৳150.68'), findsOneWidget);
      expect(find.text('৳1225.68'), findsOneWidget);
      final edited = controller.allPaymentsNewestFirst.single;
      expect(edited.id, original.id);
      expect(edited.invoiceId, original.invoiceId);
      expect(original.coverageSnapshot, 'Apr 2025 (400 of 1000)');
      expect(edited.coverageSnapshot, 'Apr 2025 (full)');
      expect(edited.paidOn, original.paidOn);
      expect(edited.tuitionAmount, 1150.68);
      await tap(tester, find.text('Close'));
      expect(find.text('PAID'), findsOneWidget);
    },
  );
}
