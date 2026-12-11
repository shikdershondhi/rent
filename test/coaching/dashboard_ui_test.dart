import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rent/app.dart';
import 'package:rent/features/coaching/coaching_controller.dart';
import 'package:rent/features/coaching/models/batch.dart';
import 'package:rent/features/coaching/models/student.dart';
import 'package:rent/features/coaching/models/year_month.dart';
import 'package:rent/features/dashboard/main_dashboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openDashboard(WidgetTester tester) async {
  await tester.pumpWidget(const RentApp());
  await tester.pumpAndSettle();
  await tap(tester, find.widgetWithText(NavigationDestination, 'Coaching'));
  await tap(tester, find.widgetWithText(Tab, 'Dashboard'));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dashboardTabNotifier.value = 0;
  });

  testWidgets('dashboard directs users to Batches when empty', (tester) async {
    await openDashboard(tester);
    expect(find.text('Add a batch in the Batches tab'), findsOneWidget);
  });

  testWidgets('filters monthly balances and opens a paid student’s history',
      (tester) async {
    final month = YearMonth.fromDate(DateTime.now());
    final controller = CoachingController();
    await controller.load();
    final batch = await controller.addBatch(Batch(
      id: '',
      name: 'Morning',
      classGrade: '',
      session: '',
      schedule: '',
      notes: '',
      defaultMonthlyFee: 800,
      createdAt: DateTime(2025),
    ));
    for (final name in ['Sam', 'Robin']) {
      final student = await controller.addStudent(Student(
        id: '',
        batchId: batch.id,
        name: name,
        rollId: '',
        guardianName: '',
        phone: '',
        notes: '',
        startMonth: month,
        feeHistory: [FeeChange(fromMonth: month, amount: 800)],
        inactivePeriods: [],
        createdAt: DateTime(2025),
      ));
      if (name == 'Sam') {
        await controller.recordPayment(
            studentId: student.id,
            tuitionAmount: 800,
            paidOn: DateTime(month.year, month.month));
      }
    }

    await openDashboard(tester);
    final dropdown = find.byType(DropdownButtonFormField<String>);
    expect(dropdown, findsOneWidget);
    await tap(tester, dropdown);
    await tap(tester, find.text('Morning').hitTestable());
    expect(find.text(month.label), findsOneWidget);
    expect(find.text('Paid 1 · Partial 0 · Unpaid 1'), findsOneWidget);
    expect(find.textContaining('Collected ৳800'), findsOneWidget);
    expect(find.textContaining('Expected ৳1600'), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, 'Unpaid'));
    expect(find.text('Sam'), findsNothing);
    expect(find.text('Robin'), findsOneWidget);

    await tap(tester, find.byTooltip('Previous month'));
    expect(find.text('Robin'), findsNothing);
    await tap(tester, find.widgetWithText(ChoiceChip, 'All'));
    expect(find.text('Not billable'), findsNWidgets(2));
    expect(find.text('Paid 0 · Partial 0 · Unpaid 0'), findsOneWidget);
    expect(find.textContaining('Outstanding today: ৳800'), findsOneWidget);
    await tap(tester, find.byTooltip('Next month'));
    await tap(tester, find.text('Batches'));
    await tap(tester, find.widgetWithText(Tab, 'Dashboard'));
    await tap(tester, find.text('Sam'));

    expect(find.text('Outstanding: ৳0'), findsOneWidget);
    expect(find.text('Advance credit: ৳0'), findsOneWidget);
    await tap(tester, find.text('CF-00001'));
    expect(find.text('Coaching Receipt'), findsOneWidget);
    await tap(tester, find.text('Close'));

    await tap(tester, find.byTooltip('Payment actions'));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Cancel'));
    expect(find.text('CF-00001'), findsOneWidget);
    await tap(tester, find.byTooltip('Payment actions'));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.widgetWithText(TextButton, 'Delete'));
    expect(find.text('CF-00001'), findsNothing);
    expect(find.text('Outstanding: ৳800'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Paid 0 · Partial 0 · Unpaid 2'), findsOneWidget);
  });
}
