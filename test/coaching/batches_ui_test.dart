import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rent/app.dart';
import 'package:rent/features/coaching/coaching_controller.dart';
import 'package:rent/features/coaching/models/batch.dart';
import 'package:rent/features/coaching/models/student.dart';
import 'package:rent/features/coaching/models/year_month.dart';
import 'package:rent/features/coaching/screens/payment_form_screen.dart';
import 'package:rent/features/coaching/screens/student_detail_screen.dart';
import 'package:rent/features/dashboard/main_dashboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

Future<void> enter(WidgetTester tester, String label, String value) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), value);
}

Future<void> openBatches(WidgetTester tester) async {
  await tester.pumpWidget(const RentApp());
  await tester.pumpAndSettle();
  await tap(tester, find.text('Coaching').hitTestable());
  expect(find.text('Batches'), findsOneWidget);
  await tap(tester, find.text('Batches'));
}

Future<void> addBatch(WidgetTester tester, String name, String fee) async {
  await tap(tester, find.text('Add batch'));
  await enter(tester, 'Batch name', name);
  await enter(tester, 'Default monthly fee', fee);
  await tap(tester, find.text('Save'));
}

Future<void> addStudent(WidgetTester tester) async {
  await tap(tester, find.text('Add student'));
  await enter(tester, 'Student name', 'Student A');
  expect(find.text('1000'), findsOneWidget);
  await tap(tester, find.text('Save'));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dashboardTabNotifier.value = 0;
  });

  testWidgets('adds a batch and student and protects the occupied batch', (
    tester,
  ) async {
    await openBatches(tester);
    await addBatch(tester, 'Batch A', '1000');
    await tap(tester, find.text('Batch A'));
    await addStudent(tester);
    expect(find.text('Student A'), findsOneWidget);

    await tap(tester, find.byTooltip('Batch actions'));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.widgetWithText(TextButton, 'Delete'));
    expect(find.text('Remove or move the 1 students first.'), findsOneWidget);
    expect(find.text('Student A'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Batch A'), findsOneWidget);
  });

  testWidgets('validates the batch name and fee before saving', (tester) async {
    await openBatches(tester);
    await tap(tester, find.text('Add batch'));
    await enter(tester, 'Default monthly fee', '-1');
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a batch name.'), findsOneWidget);
    expect(find.text('Enter a non-negative fee.'), findsOneWidget);
    await enter(tester, 'Batch name', 'Batch A');
    await enter(tester, 'Default monthly fee', '0');
    await tap(tester, find.text('Save'));
    expect(find.text('Batch A'), findsOneWidget);
  });

  testWidgets(
    'moves a student and applies a fee change from the chosen month',
    (tester) async {
      await openBatches(tester);
      await addBatch(tester, 'Batch A', '1000');
      await addBatch(tester, 'Batch B', '2500');
      await tap(tester, find.text('Batch A'));
      await addStudent(tester);
      await tap(tester, find.byTooltip('Student actions'));
      await tap(tester, find.text('Edit'));
      final batchField = find.byKey(const Key('student-batch-field'));
      final destination = tester
          .element(batchField)
          .read<CoachingController>()
          .batches
          .singleWhere((batch) => batch.name == 'Batch B');
      await tap(tester, batchField);
      expect(find.text('Select batch'), findsOneWidget);
      await tap(tester, find.byKey(Key('batch-option-${destination.id}')));
      expect(
        find.descendant(of: batchField, matching: find.text('Batch B')),
        findsOneWidget,
      );
      await enter(tester, 'Monthly fee', '1200');
      await tap(tester, find.text('Save'));
      expect(find.text('Apply from which month?'), findsOneWidget);
      final today = YearMonth.fromDate(DateTime.now());
      await tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byTooltip('Next month'),
        ),
      );
      await tap(tester, find.text('Apply'));
      expect(find.text('Student A'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Batch B'));
      expect(find.text('Student A'), findsOneWidget);

      final controller = tester
          .element(find.text('Student A'))
          .read<CoachingController>();
      final student = controller.studentsIn(controller.batches.last.id).single;
      expect(student.feeFor(today), 1000);
      expect(student.feeFor(today.next()), 1200);
    },
  );

  testWidgets('protects a student with payments and supports reactivation', (
    tester,
  ) async {
    await openBatches(tester);
    await addBatch(tester, 'Batch A', '1000');
    await tap(tester, find.text('Batch A'));
    await addStudent(tester);
    final controller = tester
        .element(find.text('Student A'))
        .read<CoachingController>();
    final student = controller.studentsIn(controller.batches.single.id).single;
    await controller.recordPayment(
      studentId: student.id,
      tuitionAmount: 100,
      paidOn: DateTime.now(),
    );
    await tester.pumpAndSettle();

    await tap(tester, find.byTooltip('Student actions'));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.widgetWithText(TextButton, 'Delete'));
    expect(
      find.text('This student has payments. Mark them inactive instead.'),
      findsOneWidget,
    );
    await tap(tester, find.text('Mark inactive'));
    await tap(tester, find.text('Apply'));
    expect(find.text('Inactive'), findsOneWidget);
    await tap(tester, find.byTooltip('Student actions'));
    await tap(tester, find.text('Reactivate'));
    await tap(tester, find.byTooltip('Next month'));
    await tap(tester, find.text('Apply'));
    final updated = controller.studentById(student.id)!;
    final month = YearMonth.fromDate(DateTime.now());
    expect(updated.isActive, isTrue);
    expect(updated.isInactiveIn(month), isTrue);
    expect(updated.isInactiveIn(month.next()), isFalse);
    expect(controller.paymentsOf(student.id), hasLength(1));
  });

  testWidgets('hub shows a banner when coaching data cannot be loaded', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'coaching_db_v1': '{broken'});
    await tester.pumpWidget(const RentApp());
    await tester.pumpAndSettle();
    await tap(tester, find.text('Coaching').hitTestable());
    expect(
      find.text(
        'Coaching data could not be loaded. '
        'Restore a backup to continue.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('rounds an entered fee to two decimals', (tester) async {
    await openBatches(tester);
    await addBatch(tester, 'Batch A', '333.3333');
    final controller = tester
        .element(find.text('Batch A'))
        .read<CoachingController>();
    expect(controller.batches.single.defaultMonthlyFee, 333.33);
  });

  testWidgets('payment menu Edit opens the payment form', (tester) async {
    final controller = CoachingController();
    addTearDown(controller.dispose);
    await controller.load();
    final batch = await controller.addBatch(
      Batch(
        id: '',
        name: 'Batch A',
        classGrade: '',
        session: '',
        schedule: '',
        notes: '',
        defaultMonthlyFee: 1000,
        createdAt: DateTime(2025),
      ),
    );
    final month = YearMonth.fromDate(DateTime.now());
    final student = await controller.addStudent(
      Student(
        id: '',
        batchId: batch.id,
        name: 'Student A',
        rollId: '',
        guardianName: '',
        phone: '',
        notes: '',
        startMonth: month,
        feeHistory: [FeeChange(fromMonth: month, amount: 1000)],
        inactivePeriods: const [],
        createdAt: DateTime(2025),
      ),
    );
    final payment = await controller.recordPayment(
      studentId: student.id,
      tuitionAmount: 100,
      forMonths: [month.next()],
      paidOn: DateTime.now(),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(home: StudentDetailScreen(studentId: student.id)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('For: ${month.next().label}'), findsOneWidget);
    expect(find.text('Covers: ${payment.coverageSnapshot}'), findsOneWidget);
    await tap(tester, find.byTooltip('Payment actions'));
    await tap(tester, find.text('Edit').last);
    expect(find.byType(PaymentFormScreen), findsOneWidget);
  });
}
