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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'coaching_history_v1': [
        'Invoice ID: CF-00009\nName: Student A\nClass: Ten\n'
            'Month: January\nYear: 2025\nTotal Fee: 500',
      ],
    });
    dashboardTabNotifier.value = 0;
  });

  testWidgets('history lists new payments then older read-only invoices',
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
    final student = await controller.addStudent(Student(
      id: '',
      batchId: batch.id,
      name: 'Student B',
      rollId: '',
      guardianName: '',
      phone: '',
      notes: '',
      startMonth: month,
      feeHistory: [FeeChange(fromMonth: month, amount: 800)],
      inactivePeriods: [],
      createdAt: DateTime(2025),
    ));
    final payment = await controller.recordPayment(
        studentId: student.id,
        tuitionAmount: 800,
        paidOn: DateTime(month.year, month.month));

    await tester.pumpWidget(const RentApp());
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(NavigationDestination, 'History'));
    await tap(tester, find.widgetWithText(Tab, 'Coaching Fees'));

    expect(find.text(payment.invoiceId), findsOneWidget);
    expect(find.text('Student B'), findsOneWidget);
    expect(find.textContaining('Morning'), findsWidgets);
    expect(find.textContaining('800'), findsWidgets);
    expect(find.text('Older invoices (read-only)'), findsOneWidget);
    expect(find.text('CF-00009'), findsOneWidget);
    expect(find.text('Student A'), findsOneWidget);
  });
}
