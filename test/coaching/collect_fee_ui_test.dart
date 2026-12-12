import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rent/features/coaching/coaching_controller.dart';
import 'package:rent/features/coaching/coaching_screen.dart';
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

Future<CoachingController> openCollection(WidgetTester tester, YearMonth month,
    {YearMonth? startMonth}) async {
  final controller = CoachingController(clock: () => month);
  await controller.load();
  await tester.pumpWidget(ChangeNotifierProvider.value(
    value: controller,
    child: const MaterialApp(home: CoachingScreen()),
  ));
  final batch = await controller.addBatch(Batch(
      id: '',
      name: 'Evening',
      classGrade: '',
      session: '',
      schedule: '',
      notes: '',
      defaultMonthlyFee: 1000,
      createdAt: DateTime(2025)));
  final start = startMonth ?? month;
  await controller.addStudent(Student(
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
      createdAt: DateTime(2025)));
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

  testWidgets('searching for a missing student shows the empty result', (
    tester,
  ) async {
    await openCollection(tester, const YearMonth(2025, 4));
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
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

  testWidgets('collects the current monthly fee and opens its receipt',
      (tester) async {
    final month = YearMonth.fromDate(DateTime.now());
    final controller = await openCollection(tester, month);
    expect(find.text('UNPAID'), findsOneWidget);
    await tap(tester, find.text('Mina'));
    expect(find.text('1000'), findsOneWidget);
    await tap(tester, find.text('Save'));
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
    final controller =
        await openCollection(tester, month, startMonth: month.previous());
    final student = controller.studentsIn(controller.batches.single.id).single;
    await controller.recordPayment(
        studentId: student.id,
        tuitionAmount: 250,
        paidOn: DateTime(month.year, month.month, 1));
    await controller.deactivateStudent(student.id, month);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Batches'));
    await tap(tester, find.text('Collect Fee'));
    expect(find.text('Inactive'), findsOneWidget);
    await tap(tester, find.text('Mina'));
    expect(find.text('750'), findsOneWidget);
    expect(find.text('Months due: ${month.previous().label}'), findsOneWidget);
    await tap(tester, find.text('Save'));
    expect(find.textContaining('CF-00002'), findsOneWidget);
    expect(find.text('Dues as of today: ৳0'), findsOneWidget);
    await tap(tester, find.text('Close'));
    await tap(tester, find.text('Mina'));
    expect(find.text('1000'), findsOneWidget);
  });

  testWidgets(
      'validates amounts and saves rounded extras without paying tuition',
      (tester) async {
    const month = YearMonth(2025, 4);
    final controller = await openCollection(tester, month);
    await tap(tester, find.text('Mina'));
    for (final value in ['NaN', '-1', '0.001']) {
      await enter(tester, 'Amount', value);
      await tap(tester, find.text('Save'));
      expect(find.text('Enter an amount'), findsOneWidget);
    }
    await tap(tester, find.text('Add charge'));
    await tap(tester, find.text('Add charge'));
    await tap(tester, find.byTooltip('Remove charge').first);
    await enter(tester, 'Charge label', 'Books');
    await enter(tester, 'Extra amount', 'Infinity');
    await tap(tester, find.text('Save'));
    expect(find.text('Enter an amount'), findsOneWidget);
    expect(controller.allPaymentsNewestFirst, isEmpty);
    await enter(tester, 'Extra amount', '20.456');
    await enter(tester, 'Note', 'Workbook');
    await tap(tester, find.text('Save'));
    final saved = controller.allPaymentsNewestFirst.single;
    expect(saved.tuitionAmount, 0);
    expect(saved.extras.single.amount, 20.46);
    expect(find.text('Books'), findsOneWidget);
    expect(find.text('Workbook'), findsOneWidget);
    expect(find.text('৳20.46'), findsNWidgets(2));
    expect(find.text('Dues as of today: ৳1000'), findsOneWidget);
  });

  testWidgets(
      'editing preserves invoice, refreshes coverage and shows the updated balance',
      (tester) async {
    const month = YearMonth(2025, 4);
    final controller = await openCollection(tester, month);
    final student = controller.studentsIn(controller.batches.single.id).single;
    final original = await controller.recordPayment(
        studentId: student.id,
        tuitionAmount: 400,
        extras: [const ChargeLine(label: 'Exam', amount: 75)],
        paidOn: DateTime(2025, 4, 2),
        note: 'First installment');
    await tester.pumpAndSettle();
    final navigator = Navigator.of(tester.element(find.text('Mina')));
    navigator.push(MaterialPageRoute<void>(
        builder: (_) =>
            PaymentFormScreen(studentId: student.id, payment: original)));
    await tester.pumpAndSettle();
    expect(find.text('400'), findsOneWidget);
    expect(find.text('75'), findsOneWidget);
    expect(find.text('Exam'), findsOneWidget);
    expect(find.text('First installment'), findsOneWidget);
    await enter(tester, 'Amount', '1150.678');
    await tap(tester, find.text('Save'));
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
  });
}
